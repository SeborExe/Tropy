import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models.dart';

/// Kategorie, miasta i miejsca z plików w assets/data.
class Catalog {
  Catalog._(this._bundle, this.categories, this.cities, this._curated, this._counts, this.covers)
    : subs = {
        for (final c in categories)
          for (final s in c.subs) s.id: s,
      },
      _categoryById = {for (final c in categories) c.id: c};

  /// Wczytuje kategorie, miasta i polecane miejsca.
  ///
  /// Z [all] także wszystkie miejsca. W aplikacji wczytuje je dopiero [open], bo to ponad 10 MB.
  static Future<Catalog> load({AssetBundle? bundle, bool all = true}) async {
    final from = bundle ?? rootBundle;
    Future<Object?> read(String file) async => jsonDecode(await from.loadString('assets/$file'));
    Future<List<Map<String, dynamic>>> rows(String file) async =>
        ((await read('data/$file'))! as List).cast<Map<String, dynamic>>();

    final curated = <String, List<Place>>{};
    for (final row in await rows('curated.json')) {
      curated.putIfAbsent(row['city'] as String, () => []).add(Place.fromJson(row, curated: true));
    }
    final covers = ((await read('photos/credits.json'))! as Map).cast<String, Map<dynamic, dynamic>>();
    final catalog = Catalog._(
      from,
      (await rows('taxonomy.json')).map(PlaceCategory.fromJson).toList(),
      (await rows('cities.json')).map(City.fromJson).toList(),
      curated,
      ((await read('data/counts.json'))! as Map).cast<String, int>(),
      {
        for (final MapEntry(:key, :value) in covers.entries)
          key: PhotoInfo(path: value['img'] as String, by: value['by'] as String, license: value['lic'] as String),
      },
    );
    if (all) {
      for (final city in catalog.cities) {
        await catalog.open(city.id);
      }
    }
    return catalog;
  }

  /// Wczytuje miejsca miasta. Kolejne wywołania nic nie kosztują.
  Future<void> open(String cityId) => _opened[cityId] ??= _open(cityId);

  bool isOpen(String cityId) => _places.containsKey(cityId);

  Future<void> _open(String cityId) async {
    try {
      final text = await _bundle.loadString('assets/data/osm/$cityId.json', cache: false);
      // W osobnym wątku, żeby ekran się nie zacinał.
      final osm = await compute(_parse, text);
      // Ręcznie wybrane miejsca są zawsze pierwsze, potem najlepiej opisane.
      final places = _places[cityId] = [...?_curated[cityId], ...osm];
      for (final p in places) {
        _placeById[p.id] = p;
      }
    } on Object {
      _opened.remove(cityId)?.ignore();
      rethrow;
    }
  }

  static List<Place> _parse(String text) => [
    for (final row in (jsonDecode(text) as List).cast<Map<String, dynamic>>()) Place.fromJson(row, curated: false),
  ];

  final AssetBundle _bundle;
  final List<PlaceCategory> categories;
  final List<City> cities;

  /// Autorzy okładek miast.
  final Map<String, PhotoInfo> covers;
  final Map<String, SubCategory> subs;
  final Map<String, PlaceCategory> _categoryById;
  final Map<String, List<Place>> _curated;
  final Map<String, int> _counts;
  final Map<String, Future<void>> _opened = {};
  final Map<String, List<Place>> _places = {};
  final Map<String, Place> _placeById = {};

  /// Liczba miejsc w mieście, znana bez wczytywania ich.
  int countOf(String cityId) => _counts[cityId] ?? 0;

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

  /// Typowy czas wizyty. Ratusz z muzeum zajmuje tyle co muzeum, choć pokazujemy go jako ikonę miasta.
  int visitMinutes(Place place, SubCategory main) {
    const long = {'museum', 'animals', 'theatre', 'themepark'};
    var minutes = main.minutes;
    for (final id in place.subs) {
      if (long.contains(id) && subs[id]!.minutes > minutes) minutes = subs[id]!.minutes;
    }
    return minutes;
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
