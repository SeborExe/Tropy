import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'backend.dart';
import 'models.dart';
import 'review_photo.dart';

/// Etykiety, które można dodać do oceny. Ta sama lista jest w bazie danych.
const reviewTags = ['must', 'calm', 'photo', 'rain', 'kids', 'cheap', 'pricey', 'crowded', 'queue', 'overrated'];

class Account {
  const Account({required this.id, required this.nick, required this.banned});

  factory Account.fromJson(Map<String, dynamic> json) =>
      Account(id: json['id'] as String, nick: json['nick'] as String, banned: json['banned'] == true);

  final String id;
  final String nick;
  final bool banned;

  Map<String, dynamic> toJson() => {'id': id, 'nick': nick, 'banned': banned};
}

class Review {
  const Review({
    required this.userId,
    required this.nick,
    required this.stars,
    required this.body,
    required this.tags,
    required this.at,
    required this.mine,
    required this.hidden,
    this.photos = const [],
  });

  factory Review.fromJson(Map<String, dynamic> json) => Review(
    userId: json['user'] as String,
    nick: json['nick'] as String,
    stars: (json['stars'] as num).toInt(),
    body: json['body'] as String,
    tags: (json['tags'] as List).cast<String>(),
    at: DateTime.fromMillisecondsSinceEpoch((json['at'] as num).toInt()),
    mine: json['mine'] == true,
    hidden: json['hidden'] == true,
    // Baza sprzed wersji 0.7 nie zna zdjęć.
    photos: ((json['photos'] as List?) ?? const []).cast<String>(),
  );

  final String userId;
  final String nick;
  final int stars;
  final String body;
  final List<String> tags;
  final DateTime at;
  final bool mine;
  final bool hidden;

  /// Ścieżki zdjęć w zasobniku, adres daje [Cloud.photoUrl].
  final List<String> photos;
}

/// Konto, oceny i synchronizacja podróży.
///
/// Telefon jest zawsze źródłem prawdy: wszystko działa bez internetu,
/// a zmiany łączą się z serwerem, gdy tylko się da.
class Cloud {
  Cloud(this._state, this._prefs, this._backend) {
    if (_backend == null) return;
    final saved = _prefs.getString('account');
    if (saved != null && _backend.signedIn) {
      account = Account.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      // Wersja 0.4 nie zapisywała właściciela kopii.
      if (_prefs.getString('owner') == null) _prefs.setString('owner', account!.id);
    }
    _state.addListener(_localChange);
  }

  final AppState _state;
  final SharedPreferences _prefs;
  final Backend? _backend;

  Account? account;
  Timer? _timer;
  Future<void> _queue = Future.value();
  final Map<String, DateTime> _statsAt = {};
  /// Baza sprzed wersji 0.10 nie zna głosów: czekają wtedy w telefonie.
  bool _votesWork = true;
  DateTime _notBefore = DateTime.fromMillisecondsSinceEpoch(0);

  /// Czy aplikacja jest w ogóle podłączona do serwera.
  bool get enabled => _backend != null;
  bool get canSync => enabled && account != null;
  bool get hasGoogle => _backend?.hasGoogle ?? false;
  String? get googleEmail => account == null ? null : _backend?.googleEmail;

  Future<Object?> _call(String function, [Map<String, Object?> params = const {}]) {
    final backend = _backend;
    if (backend == null) throw const CloudError('offline');
    return backend.call(function, params);
  }

  void dispose() {
    _timer?.cancel();
    _state.removeListener(_localChange);
  }

  // ---------- konto ----------

  /// Sprawdza po starcie, czy konto nadal istnieje i czy nie zostało zablokowane.
  Future<void> restore() async {
    if (_backend == null || !_backend.signedIn) return;
    try {
      final me = await _call('me');
      _setAccount(me == null ? null : Account.fromJson((me as Map).cast<String, dynamic>()));
    } on CloudError catch (e) {
      debugPrint('Konto: $e');
    }
    await syncAll();
  }

  Future<void> saveNick(String nick) async {
    if (!_backend!.signedIn) await _backend.signIn();
    final me = await _call('save_profile', {'p_nick': nick, 'p_terms': true});
    _setAccount(Account.fromJson((me! as Map).cast<String, dynamic>()));
    unawaited(syncAll());
  }

  /// Logowanie Google: zabezpiecza obecne konto albo wraca na wcześniejsze.
  ///
  /// Gdy to Google ma już inne konto w Tropach, [replace] pyta o przejście na nie.
  /// Po powrocie [account] może być puste: wtedy trzeba jeszcze wybrać pseudonim.
  Future<bool> google({required Future<bool> Function() replace}) async {
    final backend = _backend!;
    final token = await backend.askGoogle();
    if (!backend.signedIn) {
      await backend.signInGoogle(token);
    } else {
      try {
        await backend.linkGoogle(token);
      } on CloudError catch (e) {
        if (e.code != 'google_taken') rethrow;
        final old = (id: backend.userId, token: backend.accessToken);
        if (account != null && !await replace()) return false;
        await _enqueue(() => backend.signInGoogle(token));
        if (old.token != null && old.id != backend.userId) {
          try {
            await backend.deleteAccountOf(old.token!);
          } on CloudError catch (e) {
            debugPrint('Stare konto: $e');
          }
        }
      }
    }
    final me = await _call('me');
    _setAccount(me == null ? null : Account.fromJson((me as Map).cast<String, dynamic>()));
    unawaited(syncAll());
    return true;
  }

  /// Wylogowuje z tego telefonu. Podróże zostają na koncie i wrócą po zalogowaniu.
  Future<void> signOut() => _enqueue(() async {
    for (final uid in _state.leaving.keys.toList()) {
      await _call('leave_trip', {'p_id': uid});
      _state.leaving.remove(uid);
    }
    for (final trip in _state.trips.toList()) {
      await _sync(trip);
    }
    await _backend!.signOut();
    _state.trips.clear();
    _prefs.remove('owner');
    _setAccount(null);
    _state.saveFromCloud();
  });

  Future<void> deleteAccount() async {
    // Baza nie usunie konta, dopóki są jego pliki.
    await _backend!.removePhotos(await _backend.myPhotos());
    await _call('delete_account');
    await _backend.signOut();
    // Podróże zostają w telefonie, ale już jako zwykłe, lokalne.
    for (final trip in _state.trips) {
      trip.detach();
    }
    _state.leaving.clear();
    _prefs.remove('owner');
    _setAccount(null);
    _state.saveFromCloud();
  }

  void _setAccount(Account? value) {
    account = value;
    final owner = _prefs.getString('owner');
    if (value != null && owner != value.id) {
      // Kopie należały do innego konta: na tym zapiszą się jako nowe podróże.
      if (owner != null) {
        for (final trip in _state.trips) {
          if (trip.synced) trip.detach();
        }
        _state.leaving.clear();
      }
      _prefs.setString('owner', value.id);
    }
    if (value == null) {
      _prefs.remove('account');
    } else {
      _prefs.setString('account', jsonEncode(value.toJson()));
    }
    _state.refresh();
  }

  // ---------- oceny ----------

  /// Średnie dla miasta. Ostatnie znane zostają w telefonie na czas bez internetu.
  Future<void> loadRatings(String cityId, {bool force = false}) async {
    if (!enabled) return;
    final last = _statsAt[cityId];
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 10)) return;
    _statsAt[cityId] = DateTime.now();
    try {
      final rows = (await _call('city_stats', {'p_city': cityId}))! as List;
      final fresh = {
        for (final r in rows.cast<Map<dynamic, dynamic>>())
          r['place_id'] as String: PlaceRating(
            count: (r['n'] as num).toInt(),
            average: double.parse('${r['avg']}'),
            photo: r['photo'] as String?,
            photoBy: r['photo_by'] as String?,
          ),
      };
      _state.setRatings(cityId, fresh);
    } on Object catch (e) {
      _statsAt.remove(cityId);
      debugPrint('Oceny: $e');
    }
  }

  Future<List<Review>> reviews(String placeId) async {
    final rows = (await _call('place_reviews', {'p_place': placeId}))! as List;
    return [for (final r in rows) Review.fromJson((r as Map).cast<String, dynamic>())];
  }

  /// Zapisuje ocenę.
  ///
  /// [had] to zdjęcia sprzed zmiany, [keep] te, które zostają, a [add] nowe.
  Future<void> saveReview(
    String placeId,
    String cityId,
    int stars,
    String body,
    List<String> tags, {
    List<String> had = const [],
    List<String> keep = const [],
    List<ReviewPhoto> add = const [],
  }) async {
    final sent = <String>[];
    try {
      for (final photo in add) {
        final path = '${_backend!.userId}/${newUuid()}.jpg';
        sent.add(path);
        await _backend.uploadPhoto(path, photo.full);
        await _backend.uploadPhoto(_small(path), photo.small);
      }
      await _saveReview(placeId, cityId, stars, body, tags, had.isEmpty && add.isEmpty ? null : [...keep, ...sent]);
    } on CloudError {
      await _dropPhotos(sent);
      rethrow;
    }
    await _dropPhotos([for (final path in had) if (!keep.contains(path)) path]);
    await loadRatings(cityId, force: true);
  }

  static String _small(String path) => path.replaceFirst(RegExp(r'\.jpg$'), '_s.jpg');

  /// Zdjęcie podróżnych dla miejsca, które nie ma innego.
  String? placePhoto(Place place, {bool small = false}) {
    final path = place.photo == null && enabled ? _state.rating(place.id)?.photo : null;
    return path == null ? null : photoUrl(path, small: small);
  }

  String photoUrl(String path, {bool small = false}) => _backend!.photoUrl(small ? _small(path) : path);

  /// Sprząta niepotrzebne pliki. Gdy się nie uda, znikną najpóźniej razem z kontem.
  Future<void> _dropPhotos(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _backend!.removePhotos([
        for (final path in paths) ...[path, _small(path)],
      ]);
    } on CloudError catch (e) {
      debugPrint('Zdjęcia: $e');
    }
  }

  Future<void> _saveReview(
    String placeId,
    String cityId,
    int stars,
    String body,
    List<String> tags,
    List<String>? photos,
  ) async {
    await _call('save_review', {
      'p_place': placeId,
      'p_city': cityId,
      'p_stars': stars,
      'p_body': body,
      'p_tags': tags,
      'p_photos': ?photos,
    });
  }

  Future<void> deleteReview(String placeId, String cityId, {List<String> photos = const []}) async {
    await _call('delete_review', {'p_place': placeId});
    await _dropPhotos(photos);
    await loadRatings(cityId, force: true);
  }

  Future<void> report(Review review, String placeId, String reason) =>
      _call('report_review', {'p_author': review.userId, 'p_place': placeId, 'p_reason': reason});

  Future<void> block(String userId, {bool on = true}) => _call('block_user', {'p_user': userId, 'p_on': on});

  Future<List<({String id, String nick})>> blocked() async => [
    for (final r in ((await _call('my_blocks'))! as List).cast<Map<dynamic, dynamic>>())
      (id: r['user'] as String, nick: r['nick'] as String),
  ];

  // ---------- podróże ----------

  bool _waiting(Trip trip) => trip.needsSync || trip.votesDirty && _votesWork;

  void _localChange() {
    if (!canSync) return;
    final waiting = _state.trips.any(_waiting) || _state.leaving.isNotEmpty;
    if (!waiting || (_timer?.isActive ?? false)) return;
    // Usunięcie czeka dłużej, żeby można je było cofnąć.
    final pause = _notBefore.difference(DateTime.now());
    final delay = Duration(seconds: _state.leaving.isEmpty ? 3 : 9);
    _timer = Timer(pause > delay ? pause : delay, () => unawaited(syncAll()));
  }

  /// Po błędzie następna próba dopiero za minutę.
  void _wait() => _notBefore = DateTime.now().add(const Duration(minutes: 1));

  /// Wykonuje operacje na podróżach po kolei, żeby się nie mijały.
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> syncAll() => _enqueue(() async {
    if (!canSync) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final MapEntry(key: uid, value: at) in _state.leaving.entries.toList()) {
        if (now - at < 8000) continue;
        await _call('leave_trip', {'p_id': uid});
        _state.leaving.remove(uid);
        _state.saveFromCloud();
      }
      for (final trip in _state.trips.where(_waiting).toList()) {
        try {
          await _sync(trip);
        } on CloudError catch (e) {
          if (e.code == 'offline') rethrow;
          // Jedna wadliwa podróż nie może zatrzymać pozostałych.
          _wait();
        }
      }
      final remote = ((await _call('my_trips'))! as List).cast<Map<dynamic, dynamic>>();
      for (final row in remote) {
        final uid = row['id'] as String;
        if (_state.leaving.containsKey(uid)) continue;
        _apply(row.cast<String, dynamic>());
      }
      final ids = {for (final r in remote) r['id'] as String};
      // Usunięte na innym telefonie tej samej osoby.
      _state.trips.removeWhere((t) => t.synced && !t.needsSync && !ids.contains(t.uid));
      _state.saveFromCloud();
    } on CloudError catch (e) {
      debugPrint('Synchronizacja: $e');
      _wait();
    }
    // Zmiany zrobione w trakcie wyślą się za chwilę.
    _localChange();
  });

  Future<void> syncTrip(Trip trip) => _enqueue(() async {
    if (!canSync) return;
    try {
      await _sync(trip);
    } on CloudError catch (e) {
      debugPrint('Synchronizacja: $e');
    }
  });

  Future<void> _sync(Trip trip) async {
    final revision = trip.revision;
    try {
      final row = await _call('sync_trip', {'p_id': trip.uid, 'p_doc': trip.toDoc()});
      if (trip.revision == revision) trip.needsSync = false;
      trip.synced = true;
      _apply((row! as Map).cast<String, dynamic>(), into: trip);
      if (trip.votesDirty && _votesWork) await _sendVotes(trip);
      _state.saveFromCloud();
    } on CloudError catch (e) {
      if (e.code == 'not_member') {
        // Podróż opuszczona na innym telefonie.
        _state.trips.remove(trip);
        _state.saveFromCloud();
      } else {
        rethrow;
      }
    }
  }

  Future<void> _sendVotes(Trip trip) async {
    final revision = trip.voteRevision;
    try {
      final row = await _call('vote_trip', {'p_id': trip.uid, 'p_votes': trip.votesDoc()});
      if (trip.voteRevision == revision) trip.votesDirty = false;
      _apply((row! as Map).cast<String, dynamic>(), into: trip);
    } on CloudError catch (e) {
      if (e.code == 'offline' || e.code == 'not_member') rethrow;
      debugPrint('Głosy: $e');
      _votesWork = false;
    }
  }

  Trip? _apply(Map<String, dynamic> row, {Trip? into}) {
    final doc = (row['doc'] as Map).cast<String, dynamic>();
    if (_state.catalog.city(doc['city'] as String? ?? '') == null) return null;
    var trip = into;
    if (trip == null) {
      for (final t in _state.trips) {
        if (t.uid == row['id']) trip = t;
      }
    }
    if (trip == null) {
      trip = Trip.fromDoc(row['id'] as String, doc);
      _state.trips.insert(0, trip);
    } else {
      trip.merge(doc);
    }
    trip
      ..synced = true
      ..code = row['code'] as String?
      ..members = (row['members'] as List? ?? const []).cast<String>();
    if (row['voters'] case final List<dynamic> voters) {
      trip.mergeVotes([for (final v in voters) (v as Map).cast<String, dynamic>()], account?.id);
    }
    return trip;
  }

  Future<void> share(Trip trip, {bool on = true}) => _enqueue(() async {
    await _sync(trip);
    final row = await _call('share_trip', {'p_id': trip.uid, 'p_on': on});
    _apply((row! as Map).cast<String, dynamic>(), into: trip);
    _state.saveFromCloud();
  });

  Future<Trip?> join(String code) => _enqueue(() async {
    final row = await _call('join_trip', {'p_code': code});
    final trip = _apply((row! as Map).cast<String, dynamic>());
    _state.saveFromCloud();
    return trip;
  });
}
