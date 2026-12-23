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
          'p': trip.plan.contains(p.id) ? 1 : 0,
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [p.lng, p.lat],
        },
      },
  ],
};

/// Linia trasy, punkt startu i ponumerowane przystanki.
Map<String, dynamic> routeGeoJson(TripRoute route, Catalog catalog, Trip trip, String lang) {
  final stops = [
    for (final id in route.stops)
      if (catalog.place(id) case final Place p) p,
  ];
  Map<String, dynamic> point(double lng, double lat, Map<String, dynamic> properties) => {
    'type': 'Feature',
    'properties': properties,
    'geometry': {
      'type': 'Point',
      'coordinates': [lng, lat],
    },
  };
  return {
    'type': 'FeatureCollection',
    'features': [
      {
        'type': 'Feature',
        'properties': {'t': 'line'},
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [route.lng, route.lat],
            for (final p in stops) [p.lng, p.lat],
          ],
        },
      },
      point(route.lng, route.lat, {'t': 'start'}),
      for (final (i, p) in stops.indexed)
        point(p.lng, p.lat, {
          't': 'stop',
          'pid': p.id,
          'n': p.name(lang),
          'i': '${i + 1}',
          'c': catalog.categoryOf(catalog.mainSub(p, trip.subs)).color,
          'v': trip.visited.contains(p.id) ? 1 : 0,
        }),
    ],
  };
}
