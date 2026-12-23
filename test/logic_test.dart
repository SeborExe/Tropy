import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/geojson.dart';
import 'package:tropy/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dane są spójne', () async {
    final catalog = await Catalog.load();
    expect(catalog.cities, isNotEmpty);
    for (final city in catalog.cities) {
      final places = catalog.placesIn(city.id);
      expect(places, isNotEmpty, reason: city.id);
      expect(catalog.countOf(city.id), places.length, reason: 'counts.json: ${city.id}');
      expect(catalog.covers, contains(city.id));
      expect(places.map((p) => p.id).toSet().length, places.length, reason: 'powtórzone id: ${city.id}');
      for (final p in places) {
        expect(p.subs, isNotEmpty, reason: p.id);
        expect(p.subs.every(catalog.subs.containsKey), isTrue, reason: '${p.id}: ${p.subs}');
        expect((p.lat - city.lat).abs() < 0.5 && (p.lng - city.lng).abs() < 0.5, isTrue, reason: p.id);
      }
    }
  });

  test('plan i odwiedzone przetrwają ponowne uruchomienie', () async {
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    final prefs = await SharedPreferences.getInstance();
    final catalog = await Catalog.load();
    final state = AppState(catalog, prefs);
    final city = catalog.cities.first;
    final trip = state.createTrip(city)..subs.add('ramen');
    expect(state.trips, isEmpty);
    final place = catalog.matching(city.id, trip.subs).first;
    state.toggleVisited(trip, place);

    final again = AppState(catalog, prefs).trips.single;
    expect(again.plan, {place.id});
    expect(again.visited, {place.id});
    expect(again.subs, {'ramen'});

    // Usunięcie z planu zdejmuje też znacznik odwiedzenia.
    state.togglePlan(trip, place);
    expect(trip.plan, isEmpty);
    expect(trip.visited, isEmpty);
  });

  test('uszkodzony zapis nie blokuje aplikacji i zostaje w kopii', () async {
    SharedPreferences.setMockInitialValues({'trips': '{zepsute'});
    final prefs = await SharedPreferences.getInstance();
    expect(AppState(await Catalog.load(), prefs).trips, isEmpty);
    expect(prefs.getString('trips_backup'), '{zepsute');
  });

  test('punkty mapy mają kolor kategorii i kolejność długość, szerokość', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await Catalog.load();
    final state = AppState(catalog, await SharedPreferences.getInstance());
    final trip = state.createTrip(catalog.city('tokyo')!)..subs.add('ramen');
    final place = catalog.matching('tokyo', trip.subs).first;
    final feature = (placesGeoJson([place], catalog, trip, 'pl')['features'] as List).single as Map;
    expect((feature['geometry'] as Map)['coordinates'], [place.lng, place.lat]);
    expect((feature['properties'] as Map)['c'], startsWith('#'));
  });

  test('wyszukiwanie obejmuje nazwę podkategorii', () async {
    final catalog = await Catalog.load();
    final ichiran = catalog.placesIn('tokyo').firstWhere((p) => p.label.startsWith('Ichiran'));
    expect(catalog.matchesQuery(ichiran, ' Ramen'), isTrue);
    expect(catalog.matchesQuery(ichiran, '一蘭'), isTrue);
    expect(catalog.matchesQuery(ichiran, 'sushi'), isFalse);
  });

  test('godziny otwarcia po polsku i angielsku', () {
    expect(const Strings('pl').hours('Tu,We,Fr-Su 11:00-19:00; Mo,PH off'), 'Wt, Śr, Pt–Nd 11:00–19:00\nPn, święta zamknięte');
    expect(const Strings('en').hours('Mo-Fr 09:00-17:00 || Sa off'), 'Mo–Fr 09:00–17:00\nSa closed');
    expect(const Strings('pl').hours('24/7'), 'Całą dobę');
  });

  test('polska odmiana', () {
    const s = Strings('pl');
    expect([1, 2, 5, 12, 22, 25, 112].map(s.places), [
      '1 miejsce',
      '2 miejsca',
      '5 miejsc',
      '12 miejsc',
      '22 miejsca',
      '25 miejsc',
      '112 miejsc',
    ]);
    expect(s.distance(1540), '1,5 km');
    expect(s.distance(420), '400 m');
  });
}
