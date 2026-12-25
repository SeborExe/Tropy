import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/maps_links.dart';
import 'package:tropy/models.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/screens/route_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState state;
  late Trip trip;
  late City city;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    state = AppState(await Catalog.load(), await SharedPreferences.getInstance());
    city = state.catalog.city('tokyo')!;
    trip = state.createTrip(city);
  });

  TripRoute routeOf(Iterable<Place> places, {bool fromMe = false}) {
    final route = TripRoute(
      stops: [for (final p in places) p.id],
      lat: 35.674,
      lng: 139.755,
      fromMe: fromMe,
      discovered: true,
    );
    state.setRoute(trip, route);
    return route;
  }

  List<RouteStep> stepsOf(TripRoute route) => RouteBuilder(state, trip).steps(route);

  test('cała trasa ma start, wszystkie miejsca po kolei i tryb, który obsługuje przystanki', () {
    final places = state.catalog.placesIn('tokyo').where((p) => p.curated).take(5).toList();
    final route = routeOf(places);
    final query = mapsWhole(route, stepsOf(route), city).queryParameters;
    expect(query['origin'], '35.674,139.755');
    expect(query['waypoints']!.split('|'), [for (final p in places.take(4)) '${p.lat},${p.lng}']);
    expect(query['destination'], '${places.last.lat},${places.last.lng}');
    expect(query['travelmode'], 'walking');
  });

  test('start jest podany zawsze, bo bez niego Mapy Google gubią przystanki', () {
    final places = state.catalog.placesIn('tokyo').take(4).toList();
    const here = (lat: 35.66, lng: 139.70);
    const home = (lat: 52.23, lng: 21.01);
    final mine = routeOf(places, fromMe: true);
    String? origin(TripRoute route, {int skip = 0, ({double lat, double lng})? me, Place? last}) => mapsWhole(
      route,
      stepsOf(route).skip(skip).toList(),
      city,
      me: me,
      last: last,
    ).queryParameters['origin'];
    expect(origin(mine, me: here), '35.66,139.7');
    expect(origin(mine), '35.674,139.755', reason: 'miejsce, w którym trasa powstała');
    final chosen = routeOf(places);
    expect(origin(chosen, me: here), '35.674,139.755', reason: 'wybrany punkt jest ważniejszy');
    expect(origin(chosen, skip: 1, me: here, last: places[0]), '35.66,139.7');
    expect(origin(chosen, skip: 1, me: home, last: places[0]), '${places[0].lat},${places[0].lng}');
  });

  test('długa trasa mieści się w limitach Map Google w każdym mieście', () {
    for (final c in state.catalog.cities) {
      final t = state.createTrip(c);
      // Najdłuższe nazwy dają najdłuższy adres.
      final places = state.catalog.placesIn(c.id).toList()
        ..sort((a, b) => mapsTarget(b, c).length.compareTo(mapsTarget(a, c).length));
      final route = TripRoute(
        stops: [for (final p in places.take(12)) p.id],
        lat: c.lat,
        lng: c.lng,
        fromMe: false,
        discovered: true,
      );
      final link = mapsWhole(route, RouteBuilder(state, t).steps(route), c);
      expect(link.toString().length, lessThanOrEqualTo(2048), reason: c.id);
      expect(link.queryParameters['waypoints']!.split('|'), hasLength(9), reason: c.id);
    }
  });

  test('odcinek zaczyna się w poprzednim miejscu', () {
    final places = state.catalog.placesIn('tokyo').where((p) => p.curated).take(3).toList();
    final route = routeOf(places);
    final steps = stepsOf(route);
    expect(mapsLeg(route, steps, 0, city).queryParameters['origin'], '35.674,139.755');
    final second = mapsLeg(route, steps, 1, city).queryParameters;
    expect(second['origin'], mapsTarget(places[0], city));
    expect(second['destination'], mapsTarget(places[1], city));
    expect(second['travelmode'], steps[1].leg.walking ? 'walking' : 'transit');
  });

  testWidgets('główny przycisk otwiera całą trasę, drugi następne miejsce, a odcinek sam siebie', (tester) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    routeOf(state.catalog.placesIn('tokyo').where((p) => p.curated).take(5));
    final opened = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RouteView(
              state: state,
              trip: trip,
              busy: false,
              streets: StreetStatus.ready,
              onRetryStreets: () {},
              onCredit: () {},
              onPlan: () {},
              onAnother: () {},
              onOpen: (_) {},
              onMaps: (link) => opened.add(link.queryParameters),
              onAddAll: () {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Cała trasa w Mapach Google'));
    await tester.tap(find.textContaining('Tylko do:'));
    await tester.tap(find.byIcon(Icons.open_in_new).at(2));
    expect([for (final q in opened) q['waypoints']?.split('|').length], [4, null, null]);
    expect(opened[0]['origin'], isNotNull);
    expect(opened[2]['origin'], isNotNull);
    expect(tester.takeException(), isNull);
  });
}
