import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'catalog.dart';
import 'cloud.dart';
import 'models.dart';
import 'offline.dart';
import 'strings.dart';
import 'voting.dart';

/// Język i podróże użytkownika, zapisywane w telefonie.
class AppState extends ChangeNotifier {
  AppState(this.catalog, this._prefs, [Backend? backend, OfflineCities? offline])
    : offline = offline ?? OfflineCities() {
    final saved = _prefs.getString('lang');
    final device = PlatformDispatcher.instance.locale.languageCode;
    lang = saved ?? (device == 'pl' ? 'pl' : 'en');
    interests.addAll(_prefs.getStringList('interests') ?? const []);
    leaving.addAll((jsonDecode(_prefs.getString('leaving') ?? '{}') as Map).cast<String, int>());
    for (final city in catalog.cities) {
      final saved = _prefs.getString('ratings_${city.id}');
      if (saved != null) _addRatings(jsonDecode(saved) as Map<String, dynamic>);
    }
    _loadTrips();
    cloud = Cloud(this, _prefs, backend);
  }

  void _loadTrips() {
    final raw = _prefs.getString('trips');
    if (raw == null) return;
    try {
      for (final row in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        final trip = Trip.fromJson(row);
        if (catalog.city(trip.cityId) != null) trips.add(trip);
      }
      // Podróże ze starszych wersji dostają identyfikator raz na zawsze.
      if (!raw.contains('"uid"')) _save();
    } on Object catch (e) {
      // Nie nadpisujemy uszkodzonego zapisu: kopia zostaje do odzyskania.
      debugPrint('Nie można odczytać podróży: $e');
      _prefs.setString('trips_backup', raw);
    }
  }

  final Catalog catalog;
  final SharedPreferences _prefs;
  final List<Trip> trips = [];

  /// Profil: podkategorie, które użytkownik lubi niezależnie od miasta.
  final Set<String> interests = {};

  late final Cloud cloud;

  /// Miasta zapisane w telefonie.
  final OfflineCities offline;

  /// Podróże usunięte w telefonie, o których serwer jeszcze nie wie (identyfikator i czas).
  final Map<String, int> leaving = {};

  final Map<String, PlaceRating> _ratings = {};

  PlaceRating? rating(String placeId) => _ratings[placeId];

  void _addRatings(Map<String, dynamic> saved) {
    for (final MapEntry(key: id, value: r) in saved.cast<String, List<dynamic>>().entries) {
      _ratings[id] = PlaceRating(
        count: (r[0] as num).toInt(),
        average: (r[1] as num).toDouble(),
        photo: r.length > 3 ? r[2] as String? : null,
        photoBy: r.length > 3 ? r[3] as String? : null,
      );
    }
  }

  void setRatings(String cityId, Map<String, PlaceRating> fresh) {
    for (final p in catalog.placesIn(cityId)) {
      _ratings.remove(p.id);
    }
    _ratings.addAll(fresh);
    _prefs.setString(
      'ratings_$cityId',
      jsonEncode({
        for (final MapEntry(:key, value: r) in fresh.entries)
          key: [r.count, r.average, if (r.photo != null) ...[r.photo, r.photoBy]],
      }),
    );
    notifyListeners();
  }

  void refresh() => notifyListeners();

  /// Zapisuje zmiany, które przyszły z serwera.
  void saveFromCloud() {
    _prefs.setString('leaving', jsonEncode(leaving));
    _save();
  }
  late String lang;

  Strings get s => Strings(lang);

  void toggleLang() {
    lang = lang == 'pl' ? 'en' : 'pl';
    _prefs.setString('lang', lang);
    notifyListeners();
  }

  void setInterests(Set<String> value) {
    interests
      ..clear()
      ..addAll(value);
    _prefs.setStringList('interests', interests.toList());
    notifyListeners();
  }

  /// Jak często podkategoria pojawia się w planach: uczy trasy gustu użytkownika.
  Map<String, int> get affinity {
    final counts = <String, int>{};
    for (final trip in trips) {
      for (final id in trip.plan) {
        for (final sub in catalog.place(id)?.subs ?? const <String>[]) {
          counts[sub] = (counts[sub] ?? 0) + 1;
        }
      }
    }
    return counts;
  }

  Trip createTrip(City city) {
    final now = DateTime.now();
    final trip = Trip(
      id: now.microsecondsSinceEpoch.toString(),
      name: '${city.name(lang)} ${now.day}.${now.month.toString().padLeft(2, '0')}.${now.year}',
      cityId: city.id,
      created: now,
      subs: interests.intersection(catalog.countsIn(city.id).keys.toSet()),
    );
    // Trafia na listę dopiero po wybraniu zainteresowań (patrz [touch]).
    return trip;
  }

  /// Zapisuje podróż po każdej zmianie.
  void touch(Trip trip) {
    if (!trips.contains(trip)) trips.insert(0, trip);
    _save();
  }

  void deleteTrip(Trip trip) {
    trips.remove(trip);
    if (trip.synced) {
      leaving[trip.uid] = DateTime.now().millisecondsSinceEpoch;
      _prefs.setString('leaving', jsonEncode(leaving));
    }
    _save();
  }

  void vote(Trip trip, String placeId, Vote value) {
    if (trip.voteOf(placeId) == value) return;
    trip.vote(placeId, value);
    touch(trip);
  }

  /// Wszyscy głosujący: najpierw ja, potem reszta w kolejności dołączenia.
  List<Voter> votersOf(Trip trip) => [
    Voter(
      id: cloud.account?.id ?? '',
      nick: cloud.account?.nick ?? s.you,
      me: true,
      votes: {for (final MapEntry(:key, :value) in trip.myVotes.entries) key: value.$1},
    ),
    for (final f in trip.friends) Voter(id: f.id, nick: f.nick, votes: f.votes),
  ];

  /// Zmienia zawartość planu, z [dayOf] razem z dniami miejsc.
  void setPlan(Trip trip, Set<String> ids, {Map<String, int?> dayOf = const {}}) {
    for (final id in {...trip.plan, ...ids}) {
      final day = dayOf[id];
      final same = trip.plan.contains(id) == ids.contains(id) && (!dayOf.containsKey(id) || trip.dayOf[id] == day);
      if (same) continue;
      ids.contains(id) ? trip.plan.add(id) : trip.plan.remove(id);
      if (dayOf.containsKey(id)) day == null ? trip.dayOf.remove(id) : trip.dayOf[id] = day;
      trip.stamp(id);
    }
    touch(trip);
  }

  /// Miejsca odwiedzone w mieście, ze wszystkich podróży.
  Set<String> visitedIn(String cityId) => {
    for (final trip in trips)
      if (trip.cityId == cityId) ...trip.visited,
  };

  /// Plan do pokazania. Znalezione krasnale liczą się w kolekcji, a tu tylko by przeszkadzały.
  List<String> planOf(Trip trip) => [
    for (final id in trip.plan)
      if (!trip.visited.contains(id) || !(catalog.place(id)?.subs.contains(dwarfSub) ?? false)) id,
  ];

  /// Zdjęcia, które warto mieć bez internetu: polecane miejsca i plany podróży do tego miasta.
  List<String> photosFor(String cityId) => [
    for (final place in {
      for (final trip in trips)
        if (trip.cityId == cityId)
          for (final id in planOf(trip))
            if (catalog.place(id) case final Place p) p,
      for (final p in catalog.placesIn(cityId))
        if (p.curated) p,
    })
      if (place.photo case final photo?) ...{photo.small, photo.path},
  ];

  void restoreTrip(Trip trip, int index) {
    // Gdy serwer już usunął podróż, wraca jako nowa.
    if (leaving.remove(trip.uid) == null && trip.synced) trip.detach();
    _prefs.setString('leaving', jsonEncode(leaving));
    trips.insert(index.clamp(0, trips.length), trip);
    _save();
  }

  void togglePlan(Trip trip, Place place) {
    if (!trip.plan.remove(place.id)) {
      trip.plan.add(place.id);
    } else {
      trip.visited.remove(place.id);
      trip.dayOf.remove(place.id);
    }
    trip.stamp(place.id);
    touch(trip);
  }

  void toggleVisited(Trip trip, Place place) {
    if (!trip.visited.remove(place.id)) {
      trip.visited.add(place.id);
      trip.plan.add(place.id);
    } else if (place.subs.contains(dwarfSub)) {
      trip.plan.remove(place.id);
    }
    trip.stamp(place.id);
    touch(trip);
  }

  /// Odhacza miejsce w kolekcji. Kolekcja jest wspólna dla podróży do miasta, więc cofnięcie też.
  void toggleFound(Trip trip, Place place) {
    final been = [
      for (final t in trips)
        if (t.cityId == trip.cityId && t.visited.contains(place.id)) t,
    ];
    for (final t in been.isEmpty ? [trip] : been) {
      toggleVisited(t, place);
    }
  }

  void rename(Trip trip, String name) {
    trip
      ..name = name
      ..stampName();
    touch(trip);
  }

  void setSubs(Trip trip, Set<String> subs) {
    trip.subs
      ..clear()
      ..addAll(subs);
    trip.stampName();
    touch(trip);
  }

  void setRoute(Trip trip, TripRoute? route) {
    // Samo pobranie ulic nie jest zmianą trasy.
    final same = route != null && trip.route != null && route.sameWay(trip.route!);
    trip.route = route;
    if (!same) trip.stampRoute();
    touch(trip);
  }

  /// Dodaje do planu, a z [day] także do wskazanego dnia.
  void addToPlan(Trip trip, Iterable<String> ids, {int? day}) {
    for (final id in ids) {
      final added = trip.plan.add(id);
      final moved = day != null && trip.dayOf[id] != day;
      if (moved) trip.dayOf[id] = day;
      if (added || moved) trip.stamp(id);
    }
    touch(trip);
  }

  void setDays(Trip trip, int count, DateTime? first) {
    if (trip.dayCount == count && trip.firstDay == first) return;
    trip
      ..dayCount = count
      ..firstDay = first
      ..stampDays();
    touch(trip);
  }

  /// Przypisuje miejsca do dni. Null zdejmuje dzień.
  void assignDays(Trip trip, Map<String, int?> days) {
    for (final MapEntry(key: id, value: day) in days.entries) {
      if (trip.dayOf[id] == day) continue;
      day == null ? trip.dayOf.remove(id) : trip.dayOf[id] = day;
      trip.stamp(id);
    }
    touch(trip);
  }

  void _save() {
    _prefs.setString('trips', jsonEncode([for (final t in trips) t.toJson()]));
    notifyListeners();
  }
}
