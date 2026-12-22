import 'catalog.dart';
import 'models.dart';

/// Zamienia miejsca na punkty GeoJSON, które rysuje mapa.
Map<String, dynamic> placesGeoJson(Iterable<Place> places, Catalog catalog, Trip trip, String lang) => {
  'type': 'FeatureCollection',
  'features': [
    for (final p in places)
      {
        'type': 'Feature',
        'properties': {
          'pid': p.id,
          'n': p.name(lang),
          'c': catalog.categoryOf(catalog.mainSub(p, trip.subs)).color,
          'v': trip.visited.contains(p.id) ? 1 : 0,
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [p.lng, p.lat],
        },
      },
  ],
};
