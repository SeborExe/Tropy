import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/day_planner.dart';
import 'package:tropy/geojson.dart';
import 'package:tropy/models.dart';
import 'package:tropy/opening_hours.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/route_planner.dart';
import 'package:tropy/screens/days.dart';
import 'package:tropy/strings.dart';

DayItem item(String id, double lat, double lng, {int minutes = 60, bool food = false, String? hours, int? day}) =>
    DayItem(id: id, lat: lat, lng: lng, minutes: minutes, isFood: food, hours: OpeningHours.parse(hours), day: day);

Map<String, dynamic> wire(Map<String, dynamic> doc) => jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;

Trip trip() => Trip(
  id: '1',
  name: 'Tokio',
  cityId: 'tokyo',
  created: DateTime.fromMillisecondsSinceEpoch(1000),
  plan: {'n1', 'n2', 'n3'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('układanie dni', () {
    // Trzy okolice oddalone o kilka kilometrów.
    final areas = [
      for (final (a, (lat, lng)) in const [(52.20, 21.00), (52.25, 21.00), (52.22, 21.09)].indexed)
        for (var i = 0; i < 4; i++) item('$a$i', lat + i * 0.001, lng + i * 0.001),
    ];

    test('każda okolica dostaje swój dzień', () {
      final days = splitDays(areas, 3);
      expect(days, hasLength(12));
      for (var a = 0; a < 3; a++) {
        expect({for (var i = 0; i < 4; i++) days['$a$i']}, hasLength(1), reason: 'okolica $a');
      }
      expect(days.values.toSet(), {1, 2, 3});
    });

    test('z datą omija dni zamknięcia', () {
      // 3 maja 2027 to poniedziałek.
      final items = [
        ...areas,
        item('muzeum', 52.2005, 21.0005, hours: 'Tu-Su 10:00-18:00'),
        item('galeria', 52.2505, 21.0005, hours: 'We-Su 10:00-18:00'),
      ];
      final days = splitDays(items, 3, first: DateTime(2027, 5, 3));
      expect(days['muzeum'], isNot(1));
      expect(days['galeria'], 3);
    });

    test('przypisane na stałe zostają, a jedzenie się rozkłada', () {
      final items = [
        item('stałe', 52.25, 21.0, day: 1),
        for (var i = 0; i < 3; i++) item('bar$i', 52.2 + i * 0.0005, 21, food: true),
        for (var i = 0; i < 5; i++) item('m$i', 52.2 + i * 0.0005, 21.001),
      ];
      final days = splitDays(items, 3);
      expect(days['stałe'], 1);
      expect({days['bar0'], days['bar1'], days['bar2']}, {1, 2, 3});
    });

    test('skrajne przypadki', () {
      expect(splitDays(const [], 3), isEmpty);
      expect(splitDays([item('a', 52, 21)], 1), {'a': 1});
      expect(splitDays([item('a', 52, 21), item('b', 52, 21)], 5).values.toSet(), hasLength(2));
      expect(splitDays([item('a', 52, 21, day: 2), item('b', 52, 21, day: 2)], 2), {'a': 2, 'b': 2});
    });

    test('kolejność w dniu nie zawraca', () {
      final places = [for (final lng in [21.03, 21.0, 21.02, 21.01]) (52.2, lng)];
      final order = orderStops(places, (p) => p).map((p) => p.$2).toList();
      expect(order.first < order.last ? order : order.reversed.toList(), [21.0, 21.01, 21.02, 21.03]);
    });

    test('prawdziwe miasta: szybko i w okolicach', () async {
      final catalog = await Catalog.load();
      for (final city in catalog.cities) {
        final places = catalog.placesIn(city.id).where((p) => p.curated).toList();
        final items = [
          for (final p in places)
            if (catalog.mainSub(p, const {}) case final sub)
              DayItem(
                id: p.id,
                lat: p.lat,
                lng: p.lng,
                minutes: sub.minutes,
                isFood: sub.categoryId == 'food',
                hours: OpeningHours.parse(p.hours),
              ),
        ];
        final clock = Stopwatch()..start();
        final days = splitDays(items, 4, first: DateTime(2027, 5, 3));
        final time = clock.elapsedMilliseconds;
        final load = [
          for (var d = 1; d <= 4; d++)
            items.where((i) => days[i.id] == d).fold(0, (sum, i) => sum + i.minutes),
        ];
        // ignore: avoid_print
        print('${city.id}: ${items.length} miejsc, $time ms, minuty: $load');
        for (var d = 1; d <= 4; d++) {
          // ignore: avoid_print
          print('  $d: ${orderStops([for (final p in places) if (days[p.id] == d) p], (p) => (p.lat, p.lng)).map((p) => p.name('pl')).join(' > ')}');
        }
        expect(time, lessThan(4000), reason: city.id);
        expect(load.reduce((a, b) => a < b ? a : b), greaterThan(0), reason: city.id);
      }
    });
  });

  group('synchronizacja dni', () {
    test('dni i przypisania przechodzą między telefonami', () {
      final a = trip()
        ..dayCount = 3
        ..firstDay = DateTime(2027, 5, 1)
        ..stampDays()
        ..dayOf['n1'] = 2
        ..stamp('n1');
      final b = Trip.fromDoc(a.uid, wire(a.toDoc()));
      expect((b.dayCount, b.dateOf(3), b.dayFor('n1'), b.dayFor('n2')), (3, DateTime(2027, 5, 3), 2, null));
      b
        ..dayOf['n1'] = 1
        ..stamp('n1');
      a.merge(wire(b.toDoc()));
      expect(a.dayFor('n1'), 1);
      // Zapis w telefonie też nic nie gubi.
      final saved = Trip.fromJson(wire(a.toJson()));
      expect((saved.dayFor('n1'), saved.firstDay, saved.daysTime), (1, DateTime(2027, 5, 1), a.daysTime));
    });

    test('baza sprzed wersji 0.8 nie kasuje dni w telefonie', () {
      final a = trip()
        ..dayCount = 2
        ..stampDays()
        ..dayOf['n1'] = 2
        ..stamp('n1');
      final old = wire(a.toDoc())
        ..remove('days')
        ..remove('dt');
      (old['marks'] as Map)['n1'] = [1, a.times['n1']];
      a.merge(old);
      expect((a.dayCount, a.dayFor('n1')), (2, 2));
    });

    test('mniej dni: miejsca z usuniętych dni zostają bez dnia', () {
      final a = trip()
        ..dayCount = 3
        ..dayOf['n1'] = 3;
      expect(a.dayFor('n1'), 3);
      a.dayCount = 2;
      expect(a.dayFor('n1'), isNull);
      expect(trip().toDoc().containsKey('days'), isFalse);
    });
  });

  group('w aplikacji', () {
    late AppState state;
    setUp(() async {
      SharedPreferences.setMockInitialValues({'lang': 'pl'});
      state = AppState(await Catalog.load(), await SharedPreferences.getInstance());
    });

    test('trasa na dzień bierze tylko jego miejsca, a mapa pokazuje numer', () async {
      final city = state.catalog.city('warsaw')!;
      final t = state.createTrip(city);
      final places = state.catalog.placesIn('warsaw').take(4).toList();
      state
        ..addToPlan(t, places.map((p) => p.id))
        ..setDays(t, 2, null)
        ..assignDays(t, {places[0].id: 1, places[1].id: 2, places[2].id: 2});
      final route = await RouteBuilder(state, t).build(
        const RouteOptions(discover: false, count: 10, minutes: null, food: FoodWish.onTheWay, fromMe: false, day: 2),
        lat: city.lat,
        lng: city.lng,
      );
      expect(route!.stops.toSet(), {places[1].id, places[2].id});
      final geo = placesGeoJson(places, state.catalog, t, 'pl', byDay: true);
      expect([for (final f in geo['features'] as List) ((f as Map)['properties'] as Map)['d']], ['1', '2', '2', '']);
      state.togglePlan(t, places[0]);
      state.togglePlan(t, places[0]);
      expect(t.dayFor(places[0].id), isNull, reason: 'po ponownym dodaniu bez dnia');
    });

    testWidgets('okienko dni: liczba, polski kalendarz, układanie', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final t = state.createTrip(state.catalog.city('warsaw')!);
      DaysChoice? result;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pl'),
          supportedLocales: const [Locale('pl'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showDaysSheet(context, state: state, trip: t),
              child: const Text('start'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('start'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Dzień więcej'));
      await tester.pump();
      expect(find.text('4'), findsOneWidget);
      await tester.tap(find.text('Bez daty'));
      await tester.pumpAndSettle();
      expect(find.text('Anuluj'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ułóż za mnie'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect((result!.count, result!.first, result!.arrange), (4, DateTime(now.year, now.month, now.day), Arrange.all));
    });
  });

  test('daty po polsku i angielsku', () {
    const pl = Strings('pl');
    final d = DateTime(2027, 5, 1);
    expect(pl.shortDate(d), 'sob. 1 maja');
    expect(pl.longDate(d), 'sobota, 1 maja 2027');
    expect(const Strings('en').shortDate(d), 'Sat 1 May');
    expect(pl.dateRange(d, DateTime(2027, 5, 4)), '1–4 maja');
    expect(pl.dateRange(DateTime(2027, 4, 30), d), '30 kwietnia – 1 maja');
  });
}
