import 'catalog.dart';
import 'look.dart';
import 'models.dart';
import 'route_builder.dart';

/// Zamienia miejsca na punkty GeoJSON, które rysuje mapa. Z [byDay] mają kolor i numer dnia,
/// a te z [found] są zielone jako znalezione.
Map<String, dynamic> placesGeoJson(
  Iterable<Place> places,
  Catalog catalog,
  Trip trip,
  String lang, {
  bool byDay = false,
  Set<String> found = const {},
}) => {
  'type': 'FeatureCollection',
  'features': [
    for (final p in places)
      {
        'type': 'Feature',
        'properties': {
          'pid': p.id,
          'n': p.name(lang),
          'c': switch (byDay ? trip.dayFor(p.id) : null) {
            final int day => dayColor(day),
            _ when found.contains(p.id) => visitedColor,
            _ => catalog.categoryOf(catalog.mainSub(p, trip.subs)).color,
          },
          'd': byDay ? '${trip.dayFor(p.id) ?? ''}' : '',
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

/// Dojścia, punkt startu i ponumerowane przystanki.
///
/// Wszystkie odcinki idą ulicami, a te szybsze komunikacją (typ „hop”) są cieńsze.
/// Dopóki nie ma danych o ulicach, odcinki są proste i cienkie.
Map<String, dynamic> routeGeoJson(TripRoute route, List<RouteStep> steps, Catalog catalog, Trip trip, String lang) {
  Map<String, dynamic> feature(String type, Object coordinates, Map<String, dynamic> properties) => {
    'type': 'Feature',
    'properties': properties,
    'geometry': {'type': type, 'coordinates': coordinates},
  };
  final streets = route.streets;
  final whole = streets != null && streets.length == steps.length;
  var at = [route.lng, route.lat];
  final lines = <Map<String, dynamic>>[];
  for (final (i, step) in steps.indexed) {
    final to = [step.place.lng, step.place.lat];
    if (whole && streets[i].points.length > 1) {
      // Droga zaczyna się i kończy na ulicy, więc dociągamy ją do samych miejsc.
      lines.add(feature('LineString', [at, ...streets[i].points, to], {'t': step.leg.walking ? 'line' : 'hop'}));
    } else {
      lines.add(feature('LineString', [at, to], {'t': 'hop'}));
    }
    at = to;
  }
  return {
    'type': 'FeatureCollection',
    'features': [
      ...lines,
      feature('Point', [route.lng, route.lat], {'t': 'start'}),
      for (final (i, step) in steps.indexed)
        feature('Point', [step.place.lng, step.place.lat], {
          't': 'stop',
          'pid': step.place.id,
          'n': step.place.name(lang),
          'i': '${i + 1}',
          'c': catalog.categoryOf(catalog.mainSub(step.place, trip.subs)).color,
          'v': trip.visited.contains(step.place.id) ? 1 : 0,
        }),
    ],
  };
}
