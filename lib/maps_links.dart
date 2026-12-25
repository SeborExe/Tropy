import 'models.dart';
import 'route_builder.dart';

/// Mapy Google przyjmują cel i do dziewięciu punktów pośrednich.
const mapsStops = 10;

/// Dłuższe adresy Mapy Google odrzucają.
const _longest = 2048;

Uri _directions(Map<String, String> query) => Uri.https('www.google.com', '/maps/dir/', {'api': '1', ...query});

/// Punkt startu trasy. Null oznacza bieżącą lokalizację w telefonie.
String? _start(TripRoute route, Place first) =>
    !route.fromMe && first.id == route.stops.first ? '${route.lat},${route.lng}' : null;

/// Prowadzenie do następnego miejsca: z wybranego punktu tylko na początku trasy, potem stąd, gdzie jest użytkownik.
Uri mapsNext(TripRoute route, RouteStep step, City city) => _directions({
  'origin': ?_start(route, step.place),
  'destination': mapsTarget(step.place, city),
  'travelmode': step.leg.walking ? 'walking' : 'transit',
});

/// Jeden odcinek trasy, od poprzedniego przystanku, więc działa też przy planowaniu z domu.
Uri mapsLeg(TripRoute route, List<RouteStep> steps, int index, City city) => _directions({
  'origin': ?(index == 0 ? _start(route, steps.first.place) : mapsTarget(steps[index - 1].place, city)),
  'destination': mapsTarget(steps[index].place, city),
  'travelmode': steps[index].leg.walking ? 'walking' : 'transit',
});

/// Wszystkie pozostałe miejsca naraz, najwyżej [mapsStops].
///
/// Zawsze pieszo: w trybie komunikacji Mapy Google nie obsługują przystanków po drodze.
Uri mapsWhole(TripRoute route, List<RouteStep> left, City city) {
  final places = [for (final step in left.take(mapsStops)) step.place];
  Uri link(String Function(Place) target) => _directions({
    'origin': ?_start(route, places.first),
    if (places.length > 1) 'waypoints': places.take(places.length - 1).map(target).join('|'),
    'destination': target(places.last),
    'travelmode': 'walking',
  });
  final named = link((p) => mapsTarget(p, city));
  return named.toString().length <= _longest ? named : link((p) => '${p.lat},${p.lng}');
}
