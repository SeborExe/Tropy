import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/arranger.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/day_planner.dart';
import 'package:tropy/geojson.dart';
import 'package:tropy/models.dart';
import 'package:tropy/opening_hours.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/route_planner.dart';
import 'package:tropy/screens/arrange_sheet.dart';
import 'package:tropy/strings.dart';

DayItem item(
  String id,
  double lat,
  double lng, {
  int minutes = 60,
  StopKind kind = StopKind.sight,
  String? hours,
  int? day,
}) => DayItem(id: id, lat: lat, lng: lng, minutes: minutes, kind: kind, hours: OpeningHours.parse(hours), day: day);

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
      final plan = planDays(areas, 3);
      expect(plan.spare, isEmpty);
      expect({for (final day in plan.days) (day.map((id) => id[0]).toSet().join(), day.length)}, {
        ('0', 4),
        ('1', 4),
        ('2', 4),
      });
    });

    test('z datą omija dni zamknięcia', () {
      // 3 maja 2027 to poniedziałek.
      final items = [
        ...areas,
        item('muzeum', 52.2005, 21.0005, hours: 'Tu-Su 10:00-18:00'),
        item('galeria', 52.2505, 21.0005, hours: 'We-Su 10:00-18:00'),
        item('niedziela', 52.2505, 21.0005, hours: 'Su 10:00-18:00'),
      ];
      final plan = planDays(items, 3, DayRules(first: DateTime(2027, 5, 3)));
      expect(plan.days[0], isNot(contains('muzeum')));
      expect(plan.days[2], contains('galeria'));
      expect(plan.spare, ['niedziela']);
    });

    test('trzydzieści kilka miejsc, w tym dużo ramenów: dni są równe, a nic nie znika', () {
      // Zgłoszenie z wersji 0.10: 5 miejsc, potem 1, potem dwa rameny pod rząd.
      final random = Random(3);
      double near(double center) => center + (random.nextDouble() - 0.5) * 0.06;
      final items = [
        for (var i = 0; i < 20; i++) item('ramen$i', near(35.69), near(139.75), minutes: 45, kind: StopKind.meal),
        for (var i = 0; i < 14; i++) item('świątynia$i', near(35.69), near(139.75)),
        item('daleko', 35.60, 139.60),
      ];
      final kinds = {for (final i in items) i.id: i.kind};
      final plan = planDays(items, 3);
      expect({for (final day in plan.days) ...day, ...plan.spare}, {for (final i in items) i.id});
      final sizes = [for (final day in plan.days) day.length]..sort();
      expect(sizes.first, greaterThanOrEqualTo(5));
      expect(sizes.last - sizes.first, lessThanOrEqualTo(3));
      for (final (d, day) in plan.days.indexed) {
        final schedule = scheduleDay([for (final i in items) if (day.contains(i.id)) i], d + 1);
        expect([for (final (id, _) in schedule.stops) id], day, reason: 'kolejność ta sama co w planie');
        final meals = [for (final (n, id) in day.indexed) if (kinds[id] == StopKind.meal) n];
        expect(meals, hasLength(2), reason: '$day');
        expect(meals[1] - meals[0], greaterThan(1), reason: 'dwa posiłki pod rząd: $day');
        for (final (id, at) in schedule.stops) {
          if (kinds[id] == StopKind.meal) expect(at, greaterThanOrEqualTo(11 * 60 + 30));
        }
        expect(schedule.end, lessThanOrEqualTo(Pace.normal.end + 30));
      }
    });

    test('przypisane na stałe zostają, a jedzenie się rozkłada', () {
      final items = [
        item('stałe', 52.25, 21.0, day: 1),
        for (var i = 0; i < 3; i++) item('obiad$i', 52.2 + i * 0.0005, 21, kind: StopKind.meal),
        for (var i = 0; i < 8; i++) item('m$i', 52.2 + i * 0.0005, 21.001),
      ];
      final plan = planDays(items, 3);
      expect(plan.days[0], contains('stałe'));
      for (final day in plan.days) {
        expect(day.where((id) => id.startsWith('obiad')), hasLength(1), reason: '$day');
      }
    });

    test('przy braku czasu zostają miejsca z głosami, a każdy dostaje coś dla siebie', () {
      DayItem wish(String id, int who, {double score = 1}) =>
          DayItem(id: id, lat: 52.2, lng: 21, minutes: 90, score: score, fans: {who: 1});
      final plan = planDays([
        for (var i = 0; i < 12; i++) wish('a$i', 0),
        for (var i = 0; i < 3; i++) wish('b$i', 1),
        wish('koniecznie', 0, score: 3),
      ], 1);
      expect(plan.days.single, contains('koniecznie'));
      expect(plan.days.single.where((id) => id.startsWith('b')).length, greaterThanOrEqualTo(2));
      expect(plan.spare, isNotEmpty);
    });

    test('w każdym dniu jest coś dla każdego', () {
      // Najprostszy podział po położeniu dałby każdej osobie osobny dzień.
      final plan = planDays([
        for (var i = 0; i < 4; i++)
          DayItem(id: 'a$i', lat: 40.41 + i * 0.001, lng: -3.70, minutes: 60, fans: const {0: 1}),
        for (var i = 0; i < 4; i++)
          DayItem(id: 'b$i', lat: 40.415 + i * 0.001, lng: -3.70, minutes: 60, fans: const {1: 1}),
      ], 2);
      for (final day in plan.days) {
        expect({for (final id in day) id[0]}, {'a', 'b'}, reason: '$day');
      }
    });

    test('dzień bez obiadu ma przerwę na jedzenie, a wolniejsze tempo mniej miejsc', () {
      final items = [for (var i = 0; i < 12; i++) item('m$i', 52.2 + i * 0.001, 21)];
      final schedule = scheduleDay(items.take(5).toList(), 1);
      expect(schedule.breakAt, inInclusiveRange(12 * 60, 15 * 60));
      expect(schedule.breakBefore, inInclusiveRange(1, 4));
      final slow = planDays(items, 1, const DayRules(pace: Pace.slow)).days.single.length;
      final fast = planDays(items, 1, const DayRules(pace: Pace.fast)).days.single.length;
      expect(slow, lessThanOrEqualTo(Pace.slow.stops));
      expect(fast, greaterThan(slow));
    });

    test('skrajne przypadki', () {
      expect(planDays(const [], 3).days, [isEmpty, isEmpty, isEmpty]);
      expect(planDays([item('a', 52, 21)], 1).days, [['a']]);
      expect(planDays([item('a', 52, 21), item('b', 52, 21)], 5).spare, isEmpty);
      expect(planDays([item('a', 52, 21, day: 2), item('b', 52, 21, day: 2)], 2).days[1], unorderedEquals(['a', 'b']));
      expect(scheduleDay(const [], 1).stops, isEmpty);
    });

    test('prawdziwe miasta: szybko i równo', () async {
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
                kind: StopKind.of(sub.id, sub.categoryId),
                hours: OpeningHours.parse(p.hours),
              ),
        ];
        final clock = Stopwatch()..start();
        final plan = planDays(items, 3, DayRules(first: DateTime(2027, 5, 4)));
        final time = clock.elapsedMilliseconds;
        // ignore: avoid_print
        print('${city.id}: ${items.length} miejsc, $time ms, w zapasie ${plan.spare.length}');
        for (final (d, day) in plan.days.indexed) {
          final schedule = scheduleDay([for (final i in items) if (day.contains(i.id)) i], d + 1);
          // ignore: avoid_print
          print('  ${d + 1}: ${[for (final (id, at) in schedule.stops) '${const Strings('pl').clock(at)} ${catalog.place(id)!.name('pl')}'].join(' > ')}');
        }
        final sizes = [for (final day in plan.days) day.length]..sort();
        expect(time, lessThan(5000), reason: city.id);
        expect(sizes.first, greaterThanOrEqualTo(3), reason: '${city.id} $sizes');
        expect(sizes.last - sizes.first, lessThanOrEqualTo(4), reason: '${city.id} $sizes');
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

    test('powody, dla których miejsce jest w zapasie', () {
      final t = state.createTrip(state.catalog.city('warsaw')!);
      final all = state.catalog.placesIn('warsaw');
      bool isMeal(Place p) {
        final sub = state.catalog.mainSub(p, const {});
        return StopKind.of(sub.id, sub.categoryId) == StopKind.meal;
      }

      final meals = all.where(isMeal).take(3).toList();
      final sights = all.where((p) => p.curated && !isMeal(p)).take(2).toList();
      state
        ..addToPlan(t, [for (final p in [...meals, ...sights]) p.id])
        ..setDays(t, 1, null)
        ..assignDays(t, {meals[0].id: 1, meals[1].id: 1})
        ..vote(t, sights[1].id, Vote.no);
      final arranger = Arranger(state, t);
      final items = {for (final i in arranger.items(t.plan)) i.id: i};
      final day = [meals[0], meals[1]];
      String why(Place p) => arranger
          .why(items[p.id]!, [(arranger.schedule(1, day), [for (final p in day) items[p.id]!])], arranger.rules)
          .name;
      expect((why(meals[2]), why(sights[1])), ('meals', 'votes'));
      expect(arranger.pool(), containsAll(t.plan));
      expect(arranger.landmark(sights), isNotNull);
    });

    test('ratusz z muzeum trwa tyle co muzeum', () {
      final hall = state.catalog.placesIn('wroclaw').firstWhere((p) => p.name('pl') == 'Stary Ratusz');
      final main = state.catalog.mainSub(hall, {'landmark'});
      expect(main.id, 'landmark');
      expect(state.catalog.visitMinutes(hall, main), state.catalog.subs['museum']!.minutes);
    });

    test('trasa na cały dzień idzie w kolejności godzin z planu', () async {
      final city = state.catalog.city('wroclaw')!;
      final t = state.createTrip(city);
      final places = state.catalog.placesIn('wroclaw').where((p) => p.curated).take(12).toList();
      state
        ..addToPlan(t, places.map((p) => p.id))
        ..setDays(t, 1, null)
        ..assignDays(t, {for (final p in places) p.id: 1});
      final route = await RouteBuilder(state, t).build(
        const RouteOptions(discover: false, count: 12, minutes: null, food: FoodWish.onTheWay, fromMe: false, day: 1),
        lat: city.lat,
        lng: city.lng,
      );
      expect(route!.stops, [for (final (id, _) in Arranger(state, t).schedule(1, places).stops) id]);
    });

    test('tempo i posiłki zapisują się w telefonie, ale nie na serwerze', () {
      final t = trip()
        ..pace = Pace.fast
        ..meals = 3;
      final saved = Trip.fromJson(wire(t.toJson()));
      expect((saved.pace, saved.meals), (Pace.fast, 3));
      expect(t.toDoc().keys, isNot(contains('pace')));
    });

    testWidgets('okienko „Ułóż plan”: dni, kalendarz, tempo, podgląd', (tester) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final t = state.createTrip(state.catalog.city('wroclaw')!);
      final places = state.catalog.placesIn('wroclaw').where((p) => p.curated).take(30).toList();
      state.addToPlan(t, places.map((p) => p.id));
      // Podgląd liczy się w osobnym wątku, więc czekamy naprawdę.
      Future<void> settle() async {
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump(const Duration(milliseconds: 100));
          final use = find.widgetWithText(FilledButton, 'Użyj tego planu');
          if (i > 3 && use.evaluate().isNotEmpty && tester.widget<FilledButton>(use).onPressed != null) return;
        }
        fail('podgląd się nie policzył');
      }

      ArrangeResult? result;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pl'),
          supportedLocales: const [Locale('pl'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showArrangeSheet(context, state: state, trip: t),
              child: const Text('start'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('start'));
      await settle();
      await tester.tap(find.byTooltip('Dzień mniej'));
      await settle();
      await tester.tap(find.text('Bez daty'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Anuluj'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle();
      await tester.tap(find.text('Spokojne'));
      await settle();
      expect(find.textContaining('W dniach zmieści się'), findsOneWidget);
      expect(find.textContaining('dni są już pełne'), findsOneWidget);
      await tester.tap(find.text('Użyj tego planu'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect((result!.count, result!.first, result!.pace), (2, DateTime(now.year, now.month, now.day), Pace.slow));
      expect(result!.dayOf!.keys, containsAll(places.map((p) => p.id)), reason: 'żadne miejsce nie znika');
      expect(result!.dayOf!.values.toSet(), {1, 2, null});
      expect(tester.takeException(), isNull);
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
