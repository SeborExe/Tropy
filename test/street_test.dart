import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/geojson.dart';
import 'package:tropy/models.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/street_router.dart';

/// Linia na wschód: punkt co około 90 m, przystanek w punkcie 4 i na końcu.
Map<String, dynamic> osrm() => {
  'code': 'Ok',
  'routes': [
    {
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          for (var i = 0; i <= 10; i++) [139.70 + i * 0.001, 35.68],
        ],
      },
      'legs': [
        {'distance': 361.2, 'duration': 270},
        {'distance': 541.8, 'duration': 420.5},
      ],
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('odpowiedź OSRM dzieli się na odcinki', () {
    final legs = parseOsrm(osrm(), 2);
    expect(legs.map((l) => l.points.length), [5, 7]);
    expect(legs[0].points.last, [139.704, 35.68]);
    expect(legs[1].points.first, [139.704, 35.68]);
    expect(legs[0].minutes, 4.5);
    expect(legs[1].meters, 541.8);
    expect(() => parseOsrm(osrm(), 3), throwsFormatException);
  });

  test('odpowiedź wyszukiwarki adresów', () {
    final found = parsePhoton({
      'type': 'FeatureCollection',
      'features': [
        {
          'geometry': {
            'coordinates': [139.6917, 35.6896],
          },
          'properties': {'name': 'Park Hyatt', 'street': 'Nishi-Shinjuku', 'housenumber': '3', 'city': 'Shinjuku'},
        },
        {
          'geometry': {
            'coordinates': [139, 35],
          },
          'properties': <String, dynamic>{},
        },
      ],
    });
    expect(found.single.name, 'Park Hyatt, Nishi-Shinjuku 3, Shinjuku');
    expect((found.single.lat, found.single.lng), (35.6896, 139.6917));
  });

  test('ulice zapisują się z trasą, a po usunięciu przystanku znikają', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await Catalog.load();
    final state = AppState(catalog, await SharedPreferences.getInstance());
    final trip = state.createTrip(catalog.city('tokyo')!)..subs.add('ramen');
    const plain = TripRoute(
      stops: ['c:t3', 'c:t4'],
      lat: 35.68,
      lng: 139.70,
      fromMe: false,
      discovered: false,
      startName: 'Hotel',
    );
    state.setRoute(trip, plain.withStreets(parseOsrm(osrm(), 2)));

    final saved = AppState(catalog, await SharedPreferences.getInstance()).trips.single;
    final route = saved.route!;
    expect(route.startName, 'Hotel');
    final builder = RouteBuilder(state, saved);
    final steps = builder.steps(route);
    expect(steps.first.leg.minutes, 4.5);

    List<String> kinds(TripRoute r) => [
      for (final f in routeGeoJson(r, builder.steps(r), catalog, saved, 'pl')['features'] as List)
        ((f as Map)['properties'] as Map)['t'] as String,
    ];
    expect(kinds(route), ['line', 'line', 'start', 'stop', 'stop']);
    expect(route.without('c:t3').streets, isNull);
    expect(route.without('c:t3').startName, 'Hotel');
    expect(kinds(plain).take(2), ['hop', 'hop']);
  });
}
