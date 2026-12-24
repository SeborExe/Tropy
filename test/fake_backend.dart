import 'dart:typed_data';

import 'package:tropy/backend.dart';

/// Serwer w pamięci: konta, Google i podróże, bez scalania.
class FakeServer {
  final Map<String, String> nicks = {};
  final Map<String, String> google = {};

  /// Wysłane pliki.
  final Map<String, Uint8List> files = {};

  /// Miejsce -> autor -> ocena w postaci z serwera.
  final Map<String, Map<String, Map<String, dynamic>>> reviews = {};
  final Map<String, Map<String, Map<String, dynamic>>> trips = {};
  /// Podróż -> osoba -> głosy.
  final Map<String, Map<String, Map<String, List<int>>>> votes = {};
  int _next = 0;

  String newUser() => 'u${_next++}';
}

class FakeBackend implements Backend {
  FakeBackend([FakeServer? server]) : server = server ?? FakeServer();

  final FakeServer server;

  /// Konto Google wybierane w okienku. Null oznacza rezygnację.
  String? picks;

  @override
  String? userId;

  @override
  String? get accessToken => userId;

  @override
  bool get signedIn => userId != null;

  @override
  bool get hasGoogle => true;

  @override
  String? get googleEmail => server.google[userId];

  @override
  Future<void> signIn() async => userId = server.newUser();

  @override
  Future<void> signOut() async => userId = null;

  @override
  Future<String> askGoogle() async => picks ?? (throw const CloudError('google_canceled'));

  @override
  Future<void> linkGoogle(String token) async {
    if (server.google.containsValue(token)) throw const CloudError('google_taken');
    server.google[userId!] = token;
  }

  @override
  Future<void> signInGoogle(String token) async {
    for (final MapEntry(:key, :value) in server.google.entries) {
      if (value == token) {
        userId = key;
        return;
      }
    }
    userId = server.newUser();
    server.google[userId!] = token;
  }

  /// Baza sprzed wersji 0.10 nie ma funkcji do głosowania.
  bool knowsVotes = true;

  /// Udaje błąd przy zapisie oceny.
  bool failSave = false;

  @override
  Future<void> uploadPhoto(String path, Uint8List jpg) async => server.files[path] = jpg;

  @override
  Future<void> removePhotos(List<String> paths) async => paths.forEach(server.files.remove);

  @override
  Future<List<String>> myPhotos() async => server.files.keys.where((path) => path.startsWith('$userId/')).toList();

  @override
  String photoUrl(String path) => 'https://example.com/$path';

  @override
  Future<void> deleteAccountOf(String accessToken) async {
    server.nicks.remove(accessToken);
    server.google.remove(accessToken);
    server.trips.remove(accessToken);
  }

  @override
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]) async {
    final me = userId!;
    final mine = server.trips.putIfAbsent(me, () => {});
    Map<String, dynamic> row(String id) => {'id': id, 'doc': mine[id], 'code': null, 'members': [server.nicks[me]]};
    Map<String, dynamic>? profile() =>
        server.nicks[me] == null ? null : {'id': me, 'nick': server.nicks[me], 'banned': false};
    switch (function) {
      case 'me':
        return profile();
      case 'save_profile':
        server.nicks[me] = params['p_nick']! as String;
        return profile();
      case 'delete_account':
        await deleteAccountOf(me);
        return null;
      case 'save_review':
        if (failSave) throw const CloudError('too_fast');
        final place = server.reviews.putIfAbsent(params['p_place']! as String, () => {});
        place[me] = {
          'user': me,
          'nick': server.nicks[me],
          'stars': params['p_stars'],
          'body': params['p_body'],
          'tags': params['p_tags'],
          'photos': params['p_photos'] ?? place[me]?['photos'] ?? <String>[],
          'at': 1000,
        };
        return null;
      case 'delete_review':
        server.reviews[params['p_place']]?.remove(me);
        return null;
      case 'place_reviews':
        return [
          for (final r in (server.reviews[params['p_place']] ?? const {}).values) {...r, 'mine': r['user'] == me},
        ];
      case 'city_stats':
        return <Object>[];
      case 'sync_trip':
        final id = params['p_id']! as String;
        mine[id] = params['p_doc']! as Map<String, dynamic>;
        return row(id);
      case 'vote_trip' when knowsVotes:
        final id = params['p_id']! as String;
        final all = server.votes.putIfAbsent(id, () => {});
        all.putIfAbsent(me, () => {}).addAll(params['p_votes']! as Map<String, List<int>>);
        return {
          ...row(id),
          'voters': [
            for (final MapEntry(:key, :value) in all.entries) {'id': key, 'nick': server.nicks[key], 'votes': value},
          ],
        };
      case 'leave_trip':
        mine.remove(params['p_id']);
        return null;
      case 'my_trips':
        return [for (final id in mine.keys) row(id)];
      default:
        throw CloudError(function == 'vote_trip' ? 'server' : 'nieznane: $function');
    }
  }
}
