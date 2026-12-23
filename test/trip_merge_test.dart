import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/backend.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/models.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/route_planner.dart';

Trip trip() => Trip(
  id: '1',
  name: 'Tokio',
  cityId: 'tokyo',
  created: DateTime.fromMillisecondsSinceEpoch(1000),
  plan: {'n1', 'n2'},
  visited: {'n2'},
);

/// Przepuszcza dokument przez JSON, tak jak sieć.
Map<String, dynamic> wire(Map<String, dynamic> doc) => jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;

class OfflineBackend implements Backend {
  @override
  bool get signedIn => false;
  @override
  Future<void> signIn() => throw const CloudError('offline');
  @override
  Future<void> signOut() async {}
  @override
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]) => throw const CloudError('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('zmiany z dwóch telefonów się łączą', () {
    final a = trip();
    final b = Trip.fromDoc(a.uid, wire(a.toDoc()));
    expect(b.plan, {'n1', 'n2'});
    expect(b.visited, {'n2'});
    expect(b.needsSync, isFalse);

    // A usuwa n1, B w tym czasie dodaje n3 i zmienia nazwę.
    a.plan.remove('n1');
    a.stamp('n1');
    b.plan.add('n3');
    b
      ..stamp('n3')
      ..name = 'Japonia'
      ..stampName();

    a.merge(wire(b.toDoc()));
    b.merge(wire(a.toDoc()));
    for (final t in [a, b]) {
      expect(t.plan, {'n2', 'n3'});
      expect(t.visited, {'n2'});
      expect(t.name, 'Japonia');
    }
  });

  test('starsza wersja z serwera nie cofa nowszych zmian', () {
    final a = trip();
    final old = wire(a.toDoc());
    a.visited.add('n1');
    a.stamp('n1');
    a.merge(old);
    expect(a.visited, {'n1', 'n2'});
  });

  test('ulice zostają, gdy trasa się nie zmieniła, i nie idą na serwer', () {
    const plain = TripRoute(stops: ['n1', 'n2'], lat: 35.6, lng: 139.7, fromMe: true, discovered: false);
    const legs = [StreetLeg(meters: 1, minutes: 1, points: []), StreetLeg(meters: 2, minutes: 1, points: [])];
    final a = trip()
      ..route = plain.withStreets(legs)
      ..stampRoute();
    final doc = wire(a.toDoc());
    expect((doc['route'] as Map).containsKey('streets'), isFalse);
    a.merge({...doc, 'rt': a.routeTime + 5});
    expect(a.route!.streets, hasLength(2));
    a.merge({...doc, 'rt': a.routeTime + 5, 'route': plain.without('n1').toJson()});
    expect(a.route!.stops, ['n2']);
    expect(a.route!.streets, isNull);
  });

  test('zapis z wersji 0.3 wczytuje się i dostaje stały identyfikator', () async {
    SharedPreferences.setMockInitialValues({
      'trips': jsonEncode([
        {
          'id': '7',
          'name': 'Stara',
          'city': 'tokyo',
          'created': 5000,
          'subs': ['ramen'],
          'plan': ['c:t3', 'c:t4'],
          'visited': ['c:t4'],
        },
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final catalog = await Catalog.load();
    final first = AppState(catalog, prefs).trips.single;
    expect(first.times, {'c:t3': 5000, 'c:t4': 5000});
    expect(first.uid, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(AppState(catalog, prefs).trips.single.uid, first.uid);
  });

  test('bez internetu wszystko dalej działa', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await Catalog.load();
    final state = AppState(catalog, await SharedPreferences.getInstance(), OfflineBackend());
    final city = catalog.city('tokyo')!;
    final t = state.createTrip(city);
    state.togglePlan(t, catalog.placesIn('tokyo').first);
    await state.cloud.loadRatings('tokyo');
    await state.cloud.syncAll();
    expect(state.trips.single.plan, hasLength(1));
    expect(() => state.cloud.saveNick('Ania'), throwsA(isA<CloudError>()));
    state.cloud.dispose();
  });

  test('dobre oceny zmieniają trasę', () async {
    SharedPreferences.setMockInitialValues({'interests': ['temple', 'shrine']});
    final catalog = await Catalog.load();
    final state = AppState(catalog, await SharedPreferences.getInstance());
    final city = catalog.city('tokyo')!;
    final t = state.createTrip(city);
    final near = [
      for (final p in catalog.placesIn('tokyo'))
        if (!p.curated && (p.subs.contains('temple') || p.subs.contains('shrine')))
          (p, distanceMeters(p.lat, p.lng, city.lat, city.lng)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    // Dwa pobliskie, słabo opisane miejsca: jedno uwielbiane, drugie odradzane.
    final loved = near[8].$1;
    final hated = near[0].$1;
    state.setRatings('tokyo', {
      loved.id: const PlaceRating(count: 200, average: 5),
      hated.id: const PlaceRating(count: 200, average: 1),
    });
    final route = await RouteBuilder(state, t).build(
      const RouteOptions(discover: true, count: 6, minutes: null, food: FoodWish.skip, fromMe: false),
      lat: city.lat,
      lng: city.lng,
    );
    expect(route!.stops, contains(loved.id));
    expect(route.stops, isNot(contains(hated.id)));
  });
}
