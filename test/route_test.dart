import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/models.dart';
import 'package:tropy/opening_hours.dart';
import 'package:tropy/route_builder.dart';
import 'package:tropy/route_planner.dart';

/// Punkty na linii na wschód od startu, co około 900 m.
RouteCandidate at(String id, double step, {bool food = false, double value = 1, String? hours, int minutes = 30}) =>
    RouteCandidate(
      id: id,
      lat: 35.68,
      lng: 139.70 + step * 0.01,
      minutes: minutes,
      group: food ? 'ramen' : id,
      category: food ? 'food' : id,
      value: value,
      isFood: food,
      hours: OpeningHours.parse(hours),
    );

List<String> plan(
  List<RouteCandidate> pool, {
  int count = 5,
  int? minutes,
  FoodWish food = FoodWish.onTheWay,
  bool fixed = true,
  DateTime? startAt,
}) => RoutePlanner(
  pool,
  RouteRequest(
    lat: 35.68,
    lng: 139.70,
    count: count,
    minutes: minutes,
    food: food,
    fixedChoice: fixed,
    startAt: startAt,
  ),
).plan();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final wednesdayNoon = DateTime(2026, 12, 23, 12);

  group('godziny otwarcia', () {
    bool? open(String text, DateTime at) => OpeningHours.parse(text)?.isOpen(at);

    test('typowe zapisy', () {
      expect(open('24/7', wednesdayNoon), isTrue);
      expect(open('Mo-Fr 09:00-18:00; Sa 10:00-15:00', wednesdayNoon), isTrue);
      expect(open('Mo-Fr 09:00-18:00; Sa 10:00-15:00', DateTime(2026, 12, 26, 16)), isFalse);
      expect(open('10:00-20:00; We off', wednesdayNoon), isFalse);
      expect(open('Mo,Tu,Th 10:00-20:00', wednesdayNoon), isFalse);
      expect(open('11:00-14:00, 17:00-22:00', DateTime(2026, 12, 23, 15)), isFalse);
      expect(open('Tu-Fr 13:00-19:00, Sa 11:00-19:00', DateTime(2026, 12, 26, 12)), isTrue);
      expect(open('Fr-Mo 10:00-12:30', DateTime(2026, 12, 27, 11)), isTrue);
    });

    test('po północy', () {
      expect(open('Tu 18:00-02:00', DateTime(2026, 12, 23, 1)), isTrue);
      expect(open('Tu 18:00-02:00', DateTime(2026, 12, 23, 3)), isFalse);
      expect(open('18:00-26:00', DateTime(2026, 12, 23, 1)), isTrue);
    });

    test('niejasne zapisy to brak wiedzy, a nie „zamknięte”', () {
      expect(OpeningHours.parse('sunrise-sunset'), isNull);
      expect(OpeningHours.parse('Mar-Oct Tu-Su 10:00-18:00'), isNull);
      expect(OpeningHours.parse('"on appointment"'), isNull);
    });
  });

  group('trasa z planu', () {
    test('idzie po kolei, bez zawracania', () {
      expect(plan([at('c', 3), at('a', 1), at('d', 4), at('b', 2)]), ['a', 'b', 'c', 'd']);
    });

    test('z dziesięciu wybiera pięć po drodze', () {
      final pool = [for (var i = 1; i <= 10; i++) at('$i', i.toDouble())]..shuffle(Random(1));
      expect(plan(pool), ['1', '2', '3', '4', '5']);
    });

    test('głodny zaczyna od jedzenia', () {
      final got = plan([at('a', 1), at('b', 2), at('ramen', 3, food: true)], food: FoodWish.first);
      expect(got.first, 'ramen');
      expect(got.length, 3);
    });

    test('dołożony lokal jest jeden i nie wypiera planu', () {
      final pool = [
        at('a', 1),
        at('b', 2),
        at('c', 3),
        for (var i = 0; i < 5; i++) at('lokal$i', 0.1 + i * 0.1, food: true, value: 0.1),
      ];
      final got = plan(pool, count: 4, food: FoodWish.first);
      expect(got.first, startsWith('lokal'));
      expect(got.skip(1), ['a', 'b', 'c']);
    });

    test('mieści się w czasie', () {
      // Każde miejsce to około 16 minut drogi i 30 minut zwiedzania.
      final pool = [for (var i = 1; i <= 8; i++) at('$i', i.toDouble())];
      expect(plan(pool, count: 8, minutes: 120), ['1', '2']);
      expect(plan(pool, count: 8, minutes: 20), isEmpty);
    });
  });

  group('odkrywanie', () {
    test('omija zamknięte', () {
      final pool = [at('zamkniete', 1, value: 9, hours: 'We off; Mo,Tu 10:00-18:00'), at('otwarte', 1.1, value: 5)];
      expect(plan(pool, count: 1, fixed: false, startAt: DateTime(2026, 12, 21, 20)), ['otwarte']);
      expect(plan(pool, count: 1, fixed: false), ['zamkniete']);
    });

    test('nie zamienia trasy w same restauracje', () {
      final pool = [
        for (var i = 0; i < 10; i++) at('r$i', i * 0.1, food: true, value: 9),
        for (var i = 0; i < 10; i++) at('m$i', i * 0.1, value: 5),
      ];
      final got = plan(pool, count: 6, fixed: false);
      expect(got.length, 6);
      expect(got.where((id) => id.startsWith('r')).length, inInclusiveRange(1, 2));
      expect(plan(pool, count: 6, fixed: false, food: FoodWish.skip).any((id) => id.startsWith('r')), isFalse);
      expect(plan(pool, count: 6, fixed: false, food: FoodWish.first).first, startsWith('r'));
    });
  });

  test('między posiłkami jest przerwa', () {
    final pool = [
      for (var i = 0; i < 6; i++) at('r$i', i * 0.1, food: true, value: 9),
      for (var i = 0; i < 8; i++) at('m$i', i * 0.1, value: 3),
    ];
    final got = plan(pool, count: 9, fixed: false);
    final meals = [for (final (i, id) in got.indexed) if (id.startsWith('r')) i];
    expect(meals.length, greaterThan(1));
    for (var i = 1; i < meals.length; i++) {
      expect(meals[i] - meals[i - 1], greaterThanOrEqualTo(5));
    }
  });

  group('na prawdziwych danych', () {
    late Catalog catalog;
    setUpAll(() async => catalog = await Catalog.load());

    Future<(AppState, Trip)> tokyo(Set<String> interests) async {
      SharedPreferences.setMockInitialValues({'lang': 'pl', 'interests': interests.toList()});
      final state = AppState(catalog, await SharedPreferences.getInstance());
      return (state, state.createTrip(catalog.city('tokyo')!));
    }

    test('Odkrywaj w każdym mieście daje pełną, sensowną trasę', () async {
      for (final city in catalog.cities) {
        SharedPreferences.setMockInitialValues({
          'lang': 'pl',
          'interests': ['ramen', 'temple', 'deck', 'museum', 'park'],
        });
        final state = AppState(catalog, await SharedPreferences.getInstance());
        final trip = state.createTrip(city);
        final watch = Stopwatch()..start();
        final route = await RouteBuilder(state, trip).build(
          const RouteOptions(discover: true, count: 5, minutes: 360, food: FoodWish.first, fromMe: false),
          lat: city.lat,
          lng: city.lng,
          random: Random(7),
        );
        watch.stop();
        final steps = RouteBuilder(state, trip).steps(route!);
        final total = steps.fold(0.0, (sum, e) => sum + e.leg.minutes + e.sub.minutes);
        // ignore: avoid_print
        print(
          '${city.id}: ${watch.elapsedMilliseconds} ms, ${total.round()} min: '
          '${steps.map((e) => '${e.place.label} [${e.sub.id}, ${e.leg.minutes.round()}]').join(' > ')}',
        );
        expect(route.stops.toSet().length, route.stops.length);
        expect(steps.length, greaterThanOrEqualTo(4), reason: city.id);
        expect(steps.first.sub.categoryId, 'food', reason: city.id);
        expect(total, lessThanOrEqualTo(360));
        expect(watch.elapsedMilliseconds, lessThan(8000));
      }
    });

    test('same zainteresowania jedzeniowe też dają atrakcje', () async {
      final (state, trip) = await tokyo({'ramen', 'sushi'});
      final city = catalog.city('tokyo')!;
      final route = await RouteBuilder(state, trip).build(
        const RouteOptions(discover: true, count: 6, minutes: null, food: FoodWish.onTheWay, fromMe: false),
        lat: city.lat,
        lng: city.lng,
        random: Random(3),
      );
      final kinds = RouteBuilder(state, trip).steps(route!).map((e) => e.sub.categoryId).toList();
      expect(kinds.where((c) => c == 'food').length, lessThanOrEqualTo(2));
      expect(kinds.where((c) => c != 'food'), isNotEmpty);
    });

    test('inna trasa pokazuje nowe miejsca', () async {
      final (state, trip) = await tokyo({'ramen', 'sushi', 'museum', 'temple'});
      Future<Set<String>> next(Set<String> avoid) async => (await RouteBuilder(state, trip).build(
        const RouteOptions(discover: true, count: 5, minutes: 240, food: FoodWish.first, fromMe: false),
        lat: 35.6595,
        lng: 139.7005,
        avoid: avoid,
      ))!.stops.toSet();
      final first = await next(const {});
      final second = await next(first);
      expect(second.intersection(first).length, lessThanOrEqualTo(1));
    });

    test('trasa zapisuje się z podróżą, a stary zapis dalej działa', () async {
      final (state, trip) = await tokyo({'ramen'});
      state.addToPlan(trip, ['c:t3', 'c:t4', 'c:t5']);
      final route = await RouteBuilder(state, trip).build(
        const RouteOptions(discover: false, count: 3, minutes: null, food: FoodWish.onTheWay, fromMe: true),
        lat: 35.6812,
        lng: 139.7671,
      );
      state.setRoute(trip, route);
      expect(route!.stops.first, 'c:t3');

      final again = AppState(catalog, await SharedPreferences.getInstance());
      expect(again.trips.single.route!.stops, route.stops);
      expect(again.interests, {'ramen'});
      expect(Trip.fromJson(trip.toJson()..remove('route')).route, isNull);
    });

    test('odwiedzone miejsca nie wracają na trasę', () async {
      final (state, trip) = await tokyo({'ramen'});
      state
        ..addToPlan(trip, ['c:t3', 'c:t4'])
        ..toggleVisited(trip, catalog.place('c:t3')!);
      expect(RouteBuilder(state, trip).unvisitedPlan().map((p) => p.id), ['c:t4']);
    });
  });
}
