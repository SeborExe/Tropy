import 'dart:isolate';
import 'dart:math';

import 'app_state.dart';
import 'arranger.dart';
import 'models.dart';
import 'opening_hours.dart';
import 'route_planner.dart';

/// Ustawienia wybrane w okienku „Wyznacz trasę”.
class RouteOptions {
  const RouteOptions({
    required this.discover,
    required this.count,
    required this.minutes,
    required this.food,
    required this.fromMe,
    this.start,
    this.day,
    int? wanted,
  }) : wanted = wanted ?? count;

  final bool discover;
  final int count;

  /// Liczba ustawiona na suwaku. W trybie planu [count] bywa mniejszy, bo w planie jest mniej miejsc.
  final int wanted;
  final int? minutes;
  final FoodWish food;
  final bool fromMe;

  /// Trasa tylko z miejsc tego dnia. Null: z całego planu.
  final int? day;

  /// Wybrany punkt, gdy trasa nie zaczyna się od użytkownika.
  final StartPoint? start;
}

/// Przystanek razem z dojściem, gotowy do pokazania na liście.
class RouteStep {
  const RouteStep({
    required this.place,
    required this.sub,
    required this.minutes,
    required this.leg,
    required this.maybeClosed,
  });

  final Place place;
  final SubCategory sub;

  /// Ile trwa wizyta.
  final int minutes;
  final Leg leg;
  final bool maybeClosed;
}

/// Zamienia miejsca z aplikacji na dane dla [RoutePlanner].
class RouteBuilder {
  const RouteBuilder(this.state, this.trip);

  final AppState state;
  final Trip trip;

  bool _isFood(SubCategory sub) => sub.categoryId == 'food';

  RouteCandidate _candidate(Place p, Set<String> liked, double value) {
    final sub = state.catalog.mainSub(p, liked);
    return RouteCandidate(
      id: p.id,
      lat: p.lat,
      lng: p.lng,
      minutes: state.catalog.visitMinutes(p, sub),
      group: sub.id,
      category: sub.categoryId,
      value: value,
      isFood: _isFood(sub),
      hours: OpeningHours.parse(p.hours),
    );
  }

  /// Jak bardzo miejsce jest warte odwiedzenia, bez liczenia drogi.
  double _value(Place p, Map<String, int> affinity, Random random) {
    var v = 1.0;
    v += p.curated ? 3.5 : min(p.score, 12) / 6;
    // Rozpoznawalność: o znanych miejscach pisze Wikipedia w wielu językach.
    v += min(log(1 + p.fame) / ln2, 7) * 0.6;
    if (p.subs.any(state.interests.contains)) v += 1;
    // Oceny innych: od -2 za słabe do +5 za świetne i wielokrotnie ocenione.
    final rating = state.rating(p.id);
    if (rating != null) v += ((rating.fair - 3.7) * 4).clamp(-2.0, 5.0);
    final habit = p.subs.map((s) => affinity[s] ?? 0).fold(0, max);
    v += min(habit, 5) * 0.3;
    // Odrobina losu: „Inna propozycja” ma dawać inną trasę.
    return v + random.nextDouble() * 1.5;
  }

  Future<TripRoute?> build(
    RouteOptions options, {
    required double lat,
    required double lng,
    DateTime? startAt,
    Random? random,
    Set<String> avoid = const {},
  }) async {
    final pool = options.discover ? _discoverPool(options, random ?? Random(), avoid) : _planPool(options);
    final request = RouteRequest(
      lat: lat,
      lng: lng,
      count: options.count,
      minutes: options.minutes,
      food: options.food,
      fixedChoice: !options.discover,
      startAt: startAt,
    );
    final stops = _daySchedule(options, pool) ?? await _run(pool, request);
    if (stops.isEmpty) return null;
    return TripRoute(
      stops: stops,
      lat: lat,
      lng: lng,
      fromMe: options.fromMe,
      discovered: options.discover,
      startName: options.start?.name,
    );
  }

  /// Trasa na cały dzień idzie w kolejności z planu, żeby godziny w obu miejscach się zgadzały.
  List<String>? _daySchedule(RouteOptions options, List<RouteCandidate> pool) {
    final day = options.day;
    if (day == null || options.minutes != null || options.food == FoodWish.first || options.count < pool.length) {
      return null;
    }
    final all = [for (final id in state.planOf(trip)) if (trip.dayFor(id) == day) ?state.catalog.place(id)];
    return [
      for (final (id, _) in Arranger(state, trip).schedule(day, all).stops)
        if (!trip.visited.contains(id)) id,
    ];
  }

  /// Liczy w tle, żeby mapa się nie zacinała.
  static Future<List<String>> _run(List<RouteCandidate> pool, RouteRequest request) =>
      Isolate.run(() => RoutePlanner(pool, request).plan());

  /// Nieodwiedzone miejsca z planu, z [day] tylko z tego dnia.
  List<Place> unvisitedPlan([int? day]) => [
    for (final id in trip.plan)
      if (!trip.visited.contains(id) && (day == null || trip.dayFor(id) == day))
        if (state.catalog.place(id) case final Place p) p,
  ];

  List<RouteCandidate> _planPool(RouteOptions options) {
    final pool = [for (final p in unvisitedPlan(options.day)) _candidate(p, trip.subs, 1)];
    if (options.food != FoodWish.first || pool.any((c) => c.isFood)) return pool;
    // Głodny, a w planie nie ma jedzenia: do wyboru dochodzą polecane i dobrze opisane lokale.
    return [
      ...pool,
      for (final p in state.catalog.placesIn(trip.cityId))
        if ((p.curated || p.score >= 8) && !trip.visited.contains(p.id) && !trip.plan.contains(p.id))
          if (_candidate(p, state.interests, 0.1) case final c when c.isFood) c,
    ];
  }

  /// [avoid]: miejsca z poprzednich propozycji, które mają ustąpić nowym.
  List<RouteCandidate> _discoverPool(RouteOptions options, Random random, Set<String> avoid) {
    final liked = {...state.interests, ...trip.subs};
    final affinity = state.affinity;
    final pool = <RouteCandidate>[];
    final extra = <RouteCandidate>[];
    var hasFood = false;
    var other = 0;
    for (final p in state.catalog.placesIn(trip.cityId)) {
      if (trip.visited.contains(p.id)) continue;
      final value = _value(p, affinity, random) * (avoid.contains(p.id) ? 0.2 : 1);
      if (p.subs.any(liked.contains)) {
        final c = _candidate(p, liked, value);
        pool.add(c);
        if (c.isFood) {
          hasFood = true;
        } else {
          other++;
        }
      } else if (p.curated || p.score >= 8) {
        extra.add(_candidate(p, const {}, value / 2));
      }
    }
    // Gdy z zainteresowań brakuje jedzenia albo atrakcji, uzupełniamy znanymi miejscami.
    final needFood = options.food != FoodWish.skip && !hasFood;
    final needSights = other < options.count * 3;
    pool.addAll(
      extra.where(
        (c) => c.isFood ? needFood : needSights && const {'famous', 'views', 'nature', 'culture'}.contains(c.category),
      ),
    );
    return pool;
  }

  /// Przystanki z dojściami. [now] włącza ostrzeżenia o godzinach otwarcia.
  List<RouteStep> steps(TripRoute route, {DateTime? now}) {
    var lat = route.lat;
    var lng = route.lng;
    var clock = 0.0;
    final steps = <RouteStep>[];
    final streets = route.streets;
    for (final id in route.stops) {
      final place = state.catalog.place(id);
      if (place == null) continue;
      final sub = state.catalog.mainSub(place, {...trip.subs, ...state.interests});
      final minutes = state.catalog.visitMinutes(place, sub);
      final street = streets != null && steps.length < streets.length ? streets[steps.length] : null;
      final leg = street == null
          ? Leg.between(lat, lng, place.lat, place.lng)
          : Leg.walkable(street.meters, street.minutes);
      final visited = trip.visited.contains(id);
      clock += leg.minutes;
      final hours = now == null || visited ? null : OpeningHours.parse(place.hours);
      steps.add(
        RouteStep(
          place: place,
          sub: sub,
          minutes: minutes,
          leg: leg,
          maybeClosed: hours != null && !hours.isOpen(now!.add(Duration(minutes: clock.round()))),
        ),
      );
      // Godziny liczymy od miejsca, w którym użytkownik teraz jest.
      clock = visited ? 0 : clock + minutes;
      lat = place.lat;
      lng = place.lng;
    }
    return steps;
  }
}

/// Cel dla Map Google: współrzędne, a gdy są przybliżone, nazwa z miastem.
String mapsTarget(Place place, City city) =>
    place.verified ? '${place.lat},${place.lng}' : '${place.local ?? place.label}, ${city.en}';
