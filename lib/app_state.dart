import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
import 'models.dart';
import 'strings.dart';

/// Język i podróże użytkownika, zapisywane w telefonie.
class AppState extends ChangeNotifier {
  AppState(this.catalog, this._prefs) {
    final saved = _prefs.getString('lang');
    final device = PlatformDispatcher.instance.locale.languageCode;
    lang = saved ?? (device == 'pl' ? 'pl' : 'en');
    interests.addAll(_prefs.getStringList('interests') ?? const []);
    final raw = _prefs.getString('trips');
    if (raw == null) return;
    try {
      for (final row in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        final trip = Trip.fromJson(row);
        if (catalog.city(trip.cityId) != null) trips.add(trip);
      }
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
    _save();
  }

  void restoreTrip(Trip trip, int index) {
    trips.insert(index.clamp(0, trips.length), trip);
    _save();
  }

  void togglePlan(Trip trip, Place place) {
    if (!trip.plan.remove(place.id)) {
      trip.plan.add(place.id);
    } else {
      trip.visited.remove(place.id);
    }
    touch(trip);
  }

  void toggleVisited(Trip trip, Place place) {
    if (!trip.visited.remove(place.id)) {
      trip.visited.add(place.id);
      trip.plan.add(place.id);
    }
    touch(trip);
  }

  void setRoute(Trip trip, TripRoute? route) {
    trip.route = route;
    touch(trip);
  }

  void addToPlan(Trip trip, Iterable<String> ids) {
    trip.plan.addAll(ids);
    touch(trip);
  }

  void _save() {
    _prefs.setString('trips', jsonEncode([for (final t in trips) t.toJson()]));
    notifyListeners();
  }
}
