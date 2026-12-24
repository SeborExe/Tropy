import 'dart:math';

import 'app_state.dart';
import 'day_planner.dart';
import 'models.dart';
import 'opening_hours.dart';
import 'route_planner.dart';
import 'voting.dart';

/// Dlaczego miejsce jest w zapasie, a nie w którymś dniu.
enum SpareReason {
  /// Więcej osób nie chce niż chce.
  votes,

  /// Zamknięte we wszystkie dni podróży.
  closed,

  /// Dni mają już komplet posiłków.
  meals,

  /// Dni są pełne.
  time,

  /// Zmieściłoby się: doszło po ułożeniu planu.
  fresh,
}

/// Łączy plan podróży i głosy z układaniem dni.
class Arranger {
  const Arranger(this.state, this.trip);

  final AppState state;
  final Trip trip;

  DayRules get rules => DayRules(pace: trip.pace, meals: trip.meals, first: trip.firstDay);

  double _support(String id, List<Voter> voters) => score([for (final v in voters) v.of(id)]);

  /// Wszystko, co może trafić do dni: plan i miejsca wybrane w głosowaniu.
  Set<String> pool() {
    final voters = state.votersOf(trip);
    return {
      for (final id in state.planOf(trip))
        // Odwiedzone zostają w swoim dniu, a bez dnia nie są już potrzebne w planie.
        if (!trip.visited.contains(id) || trip.dayFor(id) != null) id,
      for (final v in voters)
        for (final id in v.votes.keys)
          if (!trip.visited.contains(id) && _support(id, voters) > 0 && state.catalog.place(id) != null) id,
    };
  }

  /// Miejsca z planu, których grupa nie chce.
  bool unwanted(String id) => !trip.visited.contains(id) && _support(id, state.votersOf(trip)) < 0;

  /// Dane dla planera. Z [keep] miejsca, które mają już dzień, zostają w nim.
  List<DayItem> items(Iterable<String> ids, {bool keep = false}) {
    final voters = state.votersOf(trip);
    return [
      for (final id in ids)
        if (state.catalog.place(id) case final Place p)
          if (state.catalog.mainSub(p, trip.subs) case final sub)
            DayItem(
              id: id,
              lat: p.lat,
              lng: p.lng,
              minutes: state.catalog.visitMinutes(p, sub),
              kind: StopKind.of(sub.id, sub.categoryId),
              hours: OpeningHours.parse(p.hours),
              // Bez głosów każde miejsce z planu jest tak samo chciane, a remis rozstrzyga sława.
              score: max(1, _support(id, voters)) + (p.curated ? 0.3 : 0) + min(p.fame, 40) / 100,
              fans: voters.length < 2
                  ? const {}
                  : {
                      for (final (i, v) in voters.indexed)
                        if (v.of(id).weight > 0) i: v.of(id).weight,
                    },
              day: keep || trip.visited.contains(id) ? trip.dayFor(id) : null,
            ),
    ];
  }

  /// Rozkład jednego dnia z miejscami [places].
  DaySchedule schedule(int day, Iterable<Place> places, {DayRules? rules}) =>
      scheduleDay(items(places.map((p) => p.id)), day, rules ?? this.rules);

  /// Najbardziej znane miejsce dnia: od niego dzień bierze nazwę okolicy.
  Place? landmark(Iterable<Place> places) {
    double known(Place p) =>
        (p.curated ? 30 : 0) + min(p.fame, 60) + (p.subs.any(const {'landmark', 'palace'}.contains) ? 25 : 0).toDouble();
    return places.isEmpty ? null : places.reduce((a, b) => known(a) >= known(b) ? a : b);
  }

  /// Tłumaczy, czemu [item] nie ma dnia. [days] to rozkłady dni z ich miejscami.
  SpareReason why(DayItem item, List<(DaySchedule, List<DayItem>)> days, DayRules rules) {
    if (unwanted(item.id)) return SpareReason.votes;
    if (item.hours case final OpeningHours hours when rules.first != null) {
      if (![for (var d = 1; d <= days.length; d++) rules.date(d)!].any(hours.isOpenOn)) return SpareReason.closed;
    }
    int meals(List<DayItem> all) => all.where((i) => i.kind == StopKind.meal).length;
    if (item.kind == StopKind.meal && days.every((d) => meals(d.$2) >= rules.meals)) return SpareReason.meals;
    for (final (schedule, all) in days) {
      if (item.kind == StopKind.meal && meals(all) >= rules.meals) continue;
      if (all.length >= rules.pace.stops) continue;
      final detour = all.isEmpty
          ? 0.0
          : all.map((i) => Leg.between(i.lat, i.lng, item.lat, item.lng).minutes).reduce(min) * 2;
      if (schedule.end + item.minutes + detour + 15 <= rules.pace.end) return SpareReason.fresh;
    }
    return SpareReason.time;
  }
}
