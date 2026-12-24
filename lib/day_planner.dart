import 'dart:isolate';
import 'dart:math';

import 'opening_hours.dart';
import 'route_planner.dart';

/// Rola miejsca w rozkładzie dnia.
enum StopKind {
  sight,

  /// Obiad albo kolacja: ma swoją porę i limit na dzień.
  meal,

  /// Kawa, deser, targ: o każdej porze, byle nie zaraz po innym jedzeniu.
  snack,

  /// Bary i koncerty: na koniec dnia.
  evening;

  static StopKind of(String subId, String categoryId) => switch (categoryId) {
    _ when subId == 'bakery' || subId == 'street' => snack,
    'cafe' => snack,
    'food' => meal,
    'night' => evening,
    _ => sight,
  };
}

/// Miejsce do rozłożenia na dni.
class DayItem {
  const DayItem({
    required this.id,
    required this.lat,
    required this.lng,
    required this.minutes,
    this.kind = StopKind.sight,
    this.hours,
    this.score = 1,
    this.fans = const {},
    this.day,
  });

  final String id;
  final double lat;
  final double lng;

  /// Ile trwa wizyta.
  final int minutes;
  final StopKind kind;
  final OpeningHours? hours;

  /// Jak bardzo miejsce jest chciane. Przy braku czasu zostają te z wyższym wynikiem.
  final double score;

  /// Kto chce tu iść (numer osoby) i jak bardzo. Każdy ma dostać coś dla siebie.
  final Map<int, int> fans;

  /// Dzień, którego nie wolno zmienić. Null: dobiera go [planDays].
  final int? day;
}

/// Ile zmieścić w jednym dniu.
enum Pace {
  slow(17 * 60, 6),
  normal(19 * 60, 9),
  fast(21 * 60, 12);

  const Pace(this.end, this.stops);

  /// Minuta doby, o której zwiedzanie ma się skończyć. Bary mogą być później.
  final int end;

  /// Najwięcej miejsc w dniu.
  final int stops;
}

class DayRules {
  const DayRules({this.pace = Pace.normal, this.meals = 2, this.first});

  final Pace pace;

  /// Najwięcej obiadów i kolacji w dniu.
  final int meals;

  /// Data pierwszego dnia. Bez niej godziny otwarcia nic nie mówią.
  final DateTime? first;

  DateTime? date(int day) => switch (first) {
    null => null,
    final f => DateTime(f.year, f.month, f.day + day - 1),
  };
}

/// Początek każdego dnia, w minutach od północy.
const dayStart = 10 * 60;

/// Podział na dni. W [days] kolejność jest kolejnością zwiedzania, a [spare] to miejsca,
/// które się nie zmieściły.
class DayPlan {
  const DayPlan(this.days, this.spare);

  final List<List<String>> days;
  final List<String> spare;
}

/// Jeden dzień z godzinami.
class DaySchedule {
  const DaySchedule({required this.stops, required this.end, required this.meters, this.breakBefore, this.breakAt});

  /// Miejsca po kolei z minutą doby, o której się tam jest.
  final List<(String, int)> stops;
  final int end;

  /// Droga między miejscami.
  final double meters;

  /// Przerwa na jedzenie, gdy w planie dnia nie ma obiadu: numer miejsca, przed którym wypada.
  final int? breakBefore;
  final int? breakAt;
}

/// Rozkłada miejsca na [days] dni.
///
/// Dzień zaczyna się o 10 i ma być w jednej okolicy, z obiadem około południa i kolacją
/// wieczorem, a wszystkie dni mają być podobnie długie. Co się nie mieści, trafia do zapasu:
/// najpierw miejsca najmniej chciane i te, które kosztują najwięcej drogi.
DayPlan planDays(List<DayItem> items, int days, [DayRules rules = const DayRules()]) {
  if (days < 1) return DayPlan(const [], [for (final item in items) item.id]);
  final (solution, spare) = _Planner(_sorted(items), days, rules).solve();
  final planner = _sorted(items);
  return DayPlan(
    [
      for (final (d, day) in solution.indexed)
        [for (final (id, _) in scheduleDay([for (final i in day) planner[i]], d + 1, rules).stops) id],
    ],
    [for (final i in spare) planner[i].id],
  );
}

/// To samo w tle, żeby aplikacja się nie zacinała.
Future<DayPlan> planDaysInBackground(List<DayItem> items, int days, DayRules rules) =>
    Isolate.run(() => planDays(items, days, rules));

/// Układa miejsca jednego dnia w kolejności zwiedzania i liczy godziny.
///
/// Wynik zależy tylko od zestawu miejsc, więc we wspólnej podróży wszyscy widzą to samo.
DaySchedule scheduleDay(List<DayItem> items, int day, [DayRules rules = const DayRules()]) {
  if (items.isEmpty) return const DaySchedule(stops: [], end: dayStart, meters: 0);
  final sorted = _sorted(items);
  final planner = _Planner(sorted, 1, rules, offset: day - 1);
  return planner.trace(planner.bestOrder());
}

List<DayItem> _sorted(List<DayItem> items) => [...items]..sort((a, b) => a.id.compareTo(b.id));

/// Czas na wejście, kolejkę i rozejrzenie się przy każdym miejscu.
const _settle = 10;
const _mealBreak = 45;

/// Kara za dzień, w którym ktoś nie ma nic dla siebie.
const _nobody = 60;

/// Pory posiłków i wieczoru, w minutach od północy.
const _lunch = (12 * 60, 14 * 60 + 30);
const _dinner = (17 * 60 + 30, 20 * 60 + 30);
const _evening = 18 * 60 + 30;

/// Układ szuka się metodą „wyjmij część miejsc i włóż je lepiej”. Wady przeliczamy na minuty drogi.
class _Planner {
  _Planner(this.items, this.days, this.rules, {int offset = 0})
    : _legs = [
        for (final a in items) [for (final b in items) Leg.between(a.lat, a.lng, b.lat, b.lng).minutes],
      ],
      _near = [
        for (final a in items)
          [
            for (final b in items)
              identical(a, b) ? 0.0 : max(0.0, 1 - distanceMeters(a.lat, a.lng, b.lat, b.lng) / 600) * 18,
          ],
      ],
      _dates = [for (var d = 0; d < days; d++) rules.date(d + 1 + offset)] {
    _hasMeals = items.any((item) => item.kind == StopKind.meal);
    for (final item in items) {
      for (final MapEntry(:key) in item.fans.entries) {
        _wishes[key] = (_wishes[key] ?? 0) + 1;
      }
    }
  }

  final List<DayItem> items;
  final int days;
  final DayRules rules;
  final List<List<double>> _legs;

  /// Kara za rozdzielenie sąsiadów na różne dni.
  final List<List<double>> _near;
  final List<DateTime?> _dates;
  late final bool _hasMeals;
  final Map<int, int> _wishes = {};

  /// Koszt dnia w podanej kolejności. [visit] dostaje godziny, a -1 oznacza przerwę na jedzenie.
  double _cost(List<int> order, int day, [void Function(int item, double at)? visit]) {
    var t = dayStart.toDouble();
    var cost = 0.0;
    var travel = 0.0;
    var idle = 0.0;
    var overtime = 0.0;
    var meals = 0;
    var previous = -1;
    var ate = false;
    final date = _dates[day];
    var fed = order.any((i) => items[i].kind == StopKind.meal);
    for (final i in order) {
      final item = items[i];
      if (previous >= 0) {
        t += _legs[previous][i];
        travel += _legs[previous][i];
      }
      if (!fed && t >= 13 * 60) {
        visit?.call(-1, t);
        t += _mealBreak;
        fed = ate = true;
      }
      final eating = item.kind == StopKind.meal || item.kind == StopKind.snack;
      var from = t;
      if (item.kind == StopKind.meal) {
        meals++;
        final (open, close) = meals == 1 && t <= _lunch.$2 + 30 ? _lunch : _dinner;
        if (t < open) from = open.toDouble();
        if (t > close) cost += t - close;
      } else if (item.kind == StopKind.evening && t < _evening) {
        from = _evening.toDouble();
      }
      // Dwa razy jedzenie pod rząd to zły pomysł, nawet drzwi w drzwi.
      if (eating && ate) cost += 80;
      idle += from - t;
      t = from;
      if (date != null && item.hours != null) {
        if (!item.hours!.isOpenOn(date)) {
          cost += 500;
        } else if (!item.hours!.isOpen(date.add(Duration(minutes: t.round())))) {
          cost += 60;
        }
      }
      visit?.call(i, t);
      t += item.minutes + _settle;
      if (item.kind != StopKind.evening) overtime = max(overtime, t - _settle - rules.pace.end);
      previous = i;
      ate = eating;
    }
    if (meals == 0 && _hasMeals && order.length > 2) cost += 70;
    if (meals > rules.meals) cost += (meals - rules.meals) * 400;
    if (order.length > rules.pace.stops) cost += (order.length - rules.pace.stops) * 100;
    return cost + travel * 1.5 + idle * 0.5 + overtime * 8;
  }

  DaySchedule trace(List<int> order) {
    final stops = <(String, int)>[];
    int? before;
    int? at;
    var end = dayStart;
    _cost(order, 0, (i, t) {
      if (i < 0) {
        before = stops.length;
        at = t.round();
      } else {
        stops.add((items[i].id, t.round()));
        end = t.round() + items[i].minutes;
      }
    });
    var meters = 0.0;
    for (var i = 1; i < order.length; i++) {
      final (a, b) = (items[order[i - 1]], items[order[i]]);
      meters += Leg.between(a.lat, a.lng, b.lat, b.lng).meters;
    }
    return DaySchedule(stops: stops, end: end, meters: meters, breakBefore: before, breakAt: at);
  }

  double _load(List<int> order) {
    var sum = 0.0;
    for (final (n, i) in order.indexed) {
      sum += items[i].minutes + _settle;
      if (n > 0) sum += _legs[order[n - 1]][i];
    }
    return sum;
  }

  /// Ile minut kłopotu jest warte zmieszczenie miejsca. Dużo: nic nie wypada, dopóki jest czas.
  double _value(int i) => 220 + 60 * items[i].score.clamp(0, 6).toDouble();

  /// Kolejne życzenia tej samej osoby liczą się coraz mniej.
  static double _joy(double got) => 120 * log(1 + got);

  double _uneven(double load, double mean) => pow((load - mean) / 60, 2) * 14;

  /// Liczba miejsc też ma być podobna. W krótkim planie jedno miejsce mniej widać bardziej.
  double _crowd(double mean) => min(30, 60 / max(mean, 1));

  double total(List<List<int>> plan) {
    var cost = 0.0;
    final loads = [for (final order in plan) _load(order)];
    final mean = loads.fold(0.0, (a, b) => a + b) / days;
    final count = plan.fold(0, (sum, order) => sum + order.length) / days;
    final got = <int, double>{};
    final at = List.filled(items.length, -1);
    for (final (d, order) in plan.indexed) {
      cost += _cost(order, d) + _uneven(loads[d], mean) + pow(order.length - count, 2) * _crowd(count);
      final here = <int>{};
      for (final i in order) {
        at[i] = d;
        cost -= _value(i);
        for (final MapEntry(:key, :value) in items[i].fans.entries) {
          got[key] = (got[key] ?? 0) + value;
          here.add(key);
        }
      }
      // Dzień, w którym ktoś nie ma nic dla siebie.
      for (final MapEntry(key: fan, value: all) in _wishes.entries) {
        if (all >= days && !here.contains(fan)) cost += _nobody;
      }
    }
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        if (at[i] >= 0 && at[j] >= 0 && at[i] != at[j]) cost += _near[i][j];
      }
    }
    return cost - got.values.fold(0.0, (sum, g) => sum + _joy(g));
  }

  (double, int) _bestPlace(List<int> order, int item, int day) {
    var best = double.infinity;
    var place = 0;
    final trial = [item, ...order];
    for (var p = 0; ; p++) {
      final cost = _cost(trial, day);
      if (cost < best - 1e-9) {
        best = cost;
        place = p;
      }
      if (p == order.length) return (best, place);
      trial[p] = trial[p + 1];
      trial[p + 1] = item;
    }
  }

  /// Wkłada miejsca z [out], zaczynając od tych, które najwięcej dają. Zwraca te, które się nie mieszczą.
  List<int> _insert(List<List<int>> plan, List<int> out) {
    final left = [...out];
    for (final i in [...left]) {
      final day = items[i].day;
      if (day == null || day > days) continue;
      plan[day - 1].insert(_bestPlace(plan[day - 1], i, day - 1).$2, i);
      left.remove(i);
    }
    final got = <int, double>{};
    for (final i in plan.expand((order) => order)) {
      for (final MapEntry(:key, :value) in items[i].fans.entries) {
        got[key] = (got[key] ?? 0) + value;
      }
    }
    final base = [for (var d = 0; d < days; d++) _cost(plan[d], d)];
    final loads = [for (final order in plan) _load(order)];
    final known = <int, (double, int)>{};
    while (left.isNotEmpty) {
      final mean = loads.fold(0.0, (a, b) => a + b) / days;
      final count = plan.fold(0, (sum, order) => sum + order.length) / days;
      final crowd = _crowd(count);
      var best = 0.0;
      (int, int, int)? move;
      for (final i in left) {
        var worth = _value(i);
        for (final MapEntry(:key, :value) in items[i].fans.entries) {
          worth += _joy((got[key] ?? 0) + value) - _joy(got[key] ?? 0);
        }
        for (var d = 0; d < days; d++) {
          final (cost, place) = known[i * 64 + d] ??= _bestPlace(plan[d], i, d);
          final off = plan[d].length - count;
          var gain = worth - (cost - base[d]);
          gain -= _uneven(loads[d] + items[i].minutes + _settle, mean) - _uneven(loads[d], mean);
          gain -= ((off + 1) * (off + 1) - off * off) * crowd;
          for (final fan in items[i].fans.keys) {
            if (_wishes[fan]! >= days && !plan[d].any((j) => items[j].fans.containsKey(fan))) gain += _nobody;
          }
          for (final (e, order) in plan.indexed) {
            for (final j in order) {
              gain += e == d ? _near[i][j] : -_near[i][j];
            }
          }
          if (gain > best + 1e-9) {
            best = gain;
            move = (i, d, place);
          }
        }
      }
      if (move == null) break;
      final (i, d, place) = move;
      plan[d].insert(place, i);
      base[d] = _cost(plan[d], d);
      loads[d] = _load(plan[d]);
      left.remove(i);
      for (final MapEntry(:key, :value) in items[i].fans.entries) {
        got[key] = (got[key] ?? 0) + value;
      }
      for (final j in left) {
        known.remove(j * 64 + d);
      }
    }
    return left;
  }

  /// Poprawia kolejność w dniu: przesuwa pojedyncze miejsca i odwraca odcinki.
  List<int> _polish(List<int> order, int day) {
    var now = order;
    var cost = _cost(now, day);
    for (var better = true; better;) {
      better = false;
      for (var i = 0; i < now.length; i++) {
        final rest = [...now]..removeAt(i);
        final (c, place) = _bestPlace(rest, now[i], day);
        if (c < cost - 1e-6) {
          now = rest..insert(place, now[i]);
          cost = c;
          better = true;
        }
      }
      for (var i = 0; i < now.length - 1; i++) {
        for (var j = i + 1; j < now.length; j++) {
          final trial = [...now.sublist(0, i), ...now.sublist(i, j + 1).reversed, ...now.sublist(j + 1)];
          final c = _cost(trial, day);
          if (c < cost - 1e-6) {
            now = trial;
            cost = c;
            better = true;
          }
        }
      }
    }
    return now;
  }

  /// Najlepsza kolejność wszystkich miejsc w jednym dniu.
  List<int> bestOrder() {
    List<int>? best;
    var bestCost = double.infinity;
    // Kilka początków, bo pojedynczy łatwo utyka. Przy bardzo pełnych dniach mniej, żeby nie czekać.
    final starts = items.length > 16 ? 2 : items.length;
    for (var start = 0; start < starts; start++) {
      final left = [for (var i = 0; i < items.length; i++) if (i != start) i];
      final order = [start];
      while (left.isNotEmpty) {
        final next = left.reduce((a, b) => _legs[order.last][a] <= _legs[order.last][b] ? a : b);
        order.add(next);
        left.remove(next);
      }
      final trial = _polish(order, 0);
      final cost = _cost(trial, 0);
      if (cost < bestCost - 1e-6) {
        best = trial;
        bestCost = cost;
      }
    }
    return best!;
  }

  (List<List<int>>, List<int>) solve() {
    var best = List.generate(days, (_) => <int>[]);
    var spare = _insert(best, [for (var i = 0; i < items.length; i++) i]);
    var bestCost = total(best);
    final random = Random(1);
    final rounds = items.length > 80 ? 40 : 120;
    for (var round = 0; round < rounds; round++) {
      final plan = [for (final order in best) [...order]];
      final free = [
        for (final order in plan)
          for (final i in order)
            if (items[i].day == null) i,
      ];
      if (free.isEmpty) break;
      final size = max(1, (free.length * (0.15 + random.nextDouble() * 0.35)).floor());
      final Set<int> removed;
      switch (round % 4) {
        case 3:
          removed = {...plan[random.nextInt(days)], if (random.nextBool()) ...plan[random.nextInt(days)]};
        case 2:
          removed = (free..shuffle(random)).take(size).toSet();
        default:
          // Miejsca wokół wylosowanego punktu.
          final pool = [...free, ...spare];
          final near = _legs[pool[random.nextInt(pool.length)]];
          free.sort((a, b) => switch (near[a].compareTo(near[b])) { 0 => a.compareTo(b), final order => order });
          removed = free.take(size).toSet();
      }
      removed.removeWhere((i) => items[i].day != null);
      for (final order in plan) {
        order.removeWhere(removed.contains);
      }
      final left = _insert(plan, [...spare, ...removed]);
      for (var d = 0; d < days; d++) {
        plan[d] = _polish(plan[d], d);
      }
      final cost = total(plan);
      if (cost < bestCost - 1e-6) {
        best = plan;
        bestCost = cost;
        spare = left;
      }
    }
    return (best, spare);
  }
}
