import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

/// Kategorie, miasta i miejsca z plików w assets/data.
class Catalog {
  Catalog._(this.categories, this.cities, this._curated)
    : subs = {
        for (final c in categories)
          for (final s in c.subs) s.id: s,
      },
      _categoryById = {for (final c in categories) c.id: c};

  static Future<Catalog> load([AssetBundle? bundle]) async {
    final from = bundle ?? rootBundle;
    Future<List<Map<String, dynamic>>> read(String file) async =>
        (jsonDecode(await from.loadString('assets/data/$file')) as List).cast<Map<String, dynamic>>();

    final curated = <String, List<Place>>{};
    for (final row in await read('curated.json')) {
      curated.putIfAbsent(row['city'] as String, () => []).add(Place.fromJson(row, curated: true));
    }
    final catalog = Catalog._(
      (await read('taxonomy.json')).map(PlaceCategory.fromJson).toList(),
      (await read('cities.json')).map(City.fromJson).toList(),
      curated,
    );
    for (final city in catalog.cities) {
      final osm = (await read('osm/${city.id}.json')).map((r) => Place.fromJson(r, curated: false));
      // Ręcznie wybrane miejsca są zawsze pierwsze, potem najlepiej opisane.
      final all = [...?catalog._curated[city.id], ...osm];
      catalog._places[city.id] = all;
      for (final p in all) {
        catalog._placeById[p.id] = p;
      }
    }
    return catalog;
  }

  final List<PlaceCategory> categories;
  final List<City> cities;
  final Map<String, SubCategory> subs;
  final Map<String, PlaceCategory> _categoryById;
  final Map<String, List<Place>> _curated;
  final Map<String, List<Place>> _places = {};
  final Map<String, Place> _placeById = {};

  List<Place> placesIn(String cityId) => _places[cityId] ?? const [];
  Place? place(String id) => _placeById[id];
  City? city(String id) {
    for (final c in cities) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Podkategoria, pod którą pokazujemy miejsce: najlepiej jedna z zaznaczonych.
  SubCategory mainSub(Place place, [Set<String> preferred = const {}]) {
    final id = place.subs.firstWhere(preferred.contains, orElse: () => place.subs.first);
    return subs[id]!;
  }

  PlaceCategory categoryOf(SubCategory sub) => _categoryById[sub.categoryId]!;

  /// Ile miejsc ma w mieście każda podkategoria.
  Map<String, int> countsIn(String cityId) {
    final counts = <String, int>{};
    for (final p in placesIn(cityId)) {
      for (final s in p.subs) {
        counts[s] = (counts[s] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Szuka w nazwach miejsc i podkategorii, więc „ramen” znajdzie też Ichiran.
  bool matchesQuery(Place place, String query) {
    final q = query.trim().toLowerCase();
    return place.matches(q) ||
        place.subs.any((id) {
          final sub = subs[id]!;
          return sub.pl.toLowerCase().contains(q) || sub.en.toLowerCase().contains(q);
        });
  }

  List<Place> matching(String cityId, Set<String> selected) => [
    for (final p in placesIn(cityId))
      if (p.subs.any(selected.contains)) p,
  ];
}
