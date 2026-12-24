import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'models.dart';
import 'strings.dart';

/// Zestaw miejsc do odhaczania w mieście, np. wszystkie krasnale albo najlepsze widoki.
class PlaceCollection {
  const PlaceCollection({
    required this.id,
    required this.icon,
    required this.title,
    required this.hint,
    required this.places,
  });

  final String id;
  final IconData icon;
  final String title;
  final String hint;
  final List<Place> places;

  int found(Set<String> visited) => places.where((p) => visited.contains(p.id)).length;
}

/// Kolekcje miasta. Każda pojawia się sama, gdy miasto ma na nią dość miejsc.
List<PlaceCollection> collectionsOf(Catalog catalog, String cityId, Strings s) {
  final all = catalog.placesIn(cityId);
  final picks = [for (final p in all) if (p.curated) p];
  List<Place> having(List<Place> from, Set<String> subs) => [
    for (final p in from)
      if (p.subs.any(subs.contains)) p,
  ];
  Set<String> subsOf(String categoryId) => {
    for (final sub in catalog.subs.values)
      if (sub.categoryId == categoryId) sub.id,
  };
  return [
    for (final (id, icon, title, hint, places, least) in [
      (dwarfSub, Icons.emoji_people, s.dwarfHunt, s.dwarfHint, having(all, {dwarfSub}), 20),
      ('icons', Icons.location_city, s.cityIcons, s.cityIconsHint, having(picks, subsOf('famous')), 3),
      ('tastes', Icons.restaurant, s.cityTastes, s.cityTastesHint, having(picks, {...subsOf('food'), ...subsOf('cafe')}), 3),
      ('views', Icons.landscape, s.cityViews, s.cityViewsHint, having(picks, subsOf('views')), 3),
      ('museums', Icons.museum, s.cityMuseums, s.cityMuseumsHint, having(picks, {'museum', 'gallery'}), 3),
      ('pokemon', Icons.catching_pokemon, s.pokemonHunt, s.pokemonHint, having(all, {'pokemon'}), 5),
    ])
      if (places.length >= least)
        PlaceCollection(id: id, icon: icon, title: title, hint: hint, places: places),
  ];
}
