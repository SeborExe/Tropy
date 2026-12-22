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
  late String lang;

  Strings get s => Strings(lang);

  void toggleLang() {
    lang = lang == 'pl' ? 'en' : 'pl';
    _prefs.setString('lang', lang);
    notifyListeners();
  }

  Trip createTrip(City city) {
    final now = DateTime.now();
    final trip = Trip(
      id: now.microsecondsSinceEpoch.toString(),
      name: '${city.name(lang)} ${now.day}.${now.month.toString().padLeft(2, '0')}.${now.year}',
      cityId: city.id,
      created: now,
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

  void _save() {
    _prefs.setString('trips', jsonEncode([for (final t in trips) t.toJson()]));
    notifyListeners();
  }
}
