import 'dart:isolate';
import 'dart:math';

import 'opening_hours.dart';
import 'route_planner.dart';

/// Miejsce do rozłożenia na dni.
class DayItem {
  const DayItem({
    required this.id,
    required this.lat,
    required this.lng,
    required this.minutes,
    this.isFood = false,
    this.hours,
    this.day,
    this.fans = const [],
  });

  final String id;
  final double lat;
  final double lng;

  /// Ile trwa wizyta.
  final int minutes;
  final bool isFood;
  final OpeningHours? hours;

  /// Kto chce tu iść, jako numery osób. Każdy dzień ma mieć coś dla każdego.
  final List<int> fans;

  /// Dzień, którego nie wolno zmienić. Null: dobiera go [splitDays].
  final int? day;
}

/// Rozkłada miejsca na dni od 1 do [days].
///
/// Szuka układu, w którym każdy dzień ma miejsca blisko siebie, podobną ilość zwiedzania
/// i coś do jedzenia, a z datą [first] także żadnego miejsca zamkniętego w swoim dniu.
Map<String, int> splitDays(List<DayItem> items, int days, {DateTime? first}) {
  if (items.isEmpty || days < 1) return const {};
  if (days == 1) return {for (final item in items) item.id: 1};
  final splitter = _Splitter(items, days, first);
  List<int>? best;
  var bestCost = double.infinity;
  // Kilka prób z różnych początków: pojedyncza łatwo utyka w słabym układzie.
  // Przy bardzo długich planach mniej, żeby nie czekać.
  for (var seed = 0; seed < (items.length > 60 ? 2 : 8); seed++) {
    final days = splitter.search(Random(seed));
    final cost = splitter.total(days);
    if (cost < bestCost - 1e-6) {
      best = days;
      bestCost = cost;
    }
  }
  return {for (final (i, item) in items.indexed) item.id: best![i] + 1};
}

/// To samo w tle, żeby lista się nie zacinała.
Future<Map<String, int>> splitDaysInBackground(List<DayItem> items, int days, {DateTime? first}) =>
    Isolate.run(() => splitDays(items, days, first: first));

/// Układa miejsca jednego dnia tak, żeby droga między nimi była krótka.
List<T> orderStops<T>(List<T> stops, (double, double) Function(T) at) {
  final n = stops.length;
  if (n < 3) return stops;
  final points = [for (final s in stops) at(s)];
  final far = List.generate(
    n,
    (i) => List.generate(n, (j) => distanceMeters(points[i].$1, points[i].$2, points[j].$1, points[j].$2)),
  );
  double length(List<int> order) {
    var sum = 0.0;
    for (var i = 1; i < order.length; i++) {
      sum += far[order[i - 1]][order[i]];
    }
    return sum;
  }

  List<int>? best;
  var bestLength = double.infinity;
  for (var start = 0; start < n; start++) {
    // Zawsze do najbliższego, a potem prostowanie skrzyżowań.
    final left = {for (var i = 0; i < n; i++) i}..remove(start);
    var order = [start];
    while (left.isNotEmpty) {
      final next = left.reduce((a, b) => far[order.last][a] <= far[order.last][b] ? a : b);
      order.add(next);
      left.remove(next);
    }
    var current = length(order);
    for (var better = true; better;) {
      better = false;
      for (var i = 0; i < n - 1; i++) {
        for (var j = i + 1; j < n; j++) {
          final trial = [...order.sublist(0, i), ...order.sublist(i, j + 1).reversed, ...order.sublist(j + 1)];
          final l = length(trial);
          if (l < current - 1e-6) {
            order = trial;
            current = l;
            better = true;
          }
        }
      }
    }
    if (current < bestLength - 1e-6) {
      best = order;
      bestLength = current;
    }
  }
  return [for (final i in best!) stops[i]];
}

class _Splitter {
  _Splitter(this.items, this.days, DateTime? first)
    : _legs = [
        for (final a in items) [for (final b in items) Leg.between(a.lat, a.lng, b.lat, b.lng).minutes],
      ],
      _closed = [
        for (final item in items)
          [
            for (var d = 0; d < days; d++)
              first != null && item.hours != null && !item.hours!.isOpenOn(DateTime(first.year, first.month, first.day + d)),
          ],
      ] {
    _load = items.fold(0, (sum, item) => sum + item.minutes) / days;
    _food = items.where((item) => item.isFood).length / days;
    for (final item in items) {
      for (final fan in item.fans) {
        _wishes[fan] = (_wishes[fan] ?? 0) + 1;
      }
    }
  }

  final List<DayItem> items;
  final int days;
  final List<List<double>> _legs;
  final List<List<bool>> _closed;
  late final double _load;
  late final double _food;

  /// Ile miejsc w całym planie jest dla każdej osoby.
  final Map<int, int> _wishes = {};

  /// Koszt dnia w minutach drogi. Resztę wad przeliczamy na minuty.
  double _dayCost(List<int> members, int day) {
    var load = 0.0;
    var food = 0;
    var cost = 0.0;
    for (final i in members) {
      load += items[i].minutes;
      if (items[i].isFood) food++;
      if (_closed[i][day]) cost += 400;
    }
    final uneven = (load - _load) / 60;
    final meals = food - _food;
    return cost + _travel(members) + uneven * uneven * 6 + meals * meals * 12 + _unfair(members);
  }

  /// Dzień, w którym ktoś nie ma nic dla siebie, jest gorszy o tyle, co pół godziny drogi.
  double _unfair(List<int> members) {
    var cost = 0.0;
    for (final MapEntry(key: fan, value: all) in _wishes.entries) {
      var here = 0;
      for (final i in members) {
        if (items[i].fans.contains(fan)) here++;
      }
      final off = here - all / days;
      cost += off * off * 3;
      if (here == 0 && all >= days) cost += 30;
    }
    return cost;
  }

  /// Najkrótsza sieć łącząca miejsca dnia: dobre i szybkie przybliżenie drogi.
  double _travel(List<int> members) {
    if (members.length < 2) return 0;
    final near = {for (final i in members.skip(1)) i: _legs[members.first][i]};
    var sum = 0.0;
    while (near.isNotEmpty) {
      final next = near.entries.reduce((a, b) => a.value <= b.value ? a : b);
      sum += next.value;
      near.remove(next.key);
      near.updateAll((i, leg) => min(leg, _legs[next.key][i]));
    }
    return sum;
  }

  List<List<int>> _members(List<int> assigned) {
    final members = List.generate(days, (_) => <int>[]);
    for (final (i, d) in assigned.indexed) {
      members[d].add(i);
    }
    return members;
  }

  double total(List<int> assigned) {
    final members = _members(assigned);
    return [for (var d = 0; d < days; d++) _dayCost(members[d], d)].fold(0, (a, b) => a + b);
  }

  List<int> search(Random random) {
    final free = [
      for (var i = 0; i < items.length; i++)
        if (items[i].day == null) i,
    ];
    // Początek: każdy dzień dostaje jedno miejsce daleko od pozostałych, reszta idzie do najbliższego.
    final centres = List<int?>.filled(days, null);
    for (final (i, item) in items.indexed) {
      if (item.day case final int d) centres[d - 1] ??= i;
    }
    for (var d = 0; d < days && free.isNotEmpty; d++) {
      if (centres[d] != null) continue;
      final taken = centres.nonNulls.toSet();
      final open = [for (final i in free) if (!taken.contains(i)) i]..shuffle(random);
      if (open.isEmpty) break;
      double gap(int i) => taken.isEmpty ? 0 : taken.map((c) => _legs[c][i]).reduce(min);
      centres[d] = open.reduce((a, b) => gap(a) >= gap(b) ? a : b);
    }
    final assigned = [
      for (final (i, item) in items.indexed)
        item.day != null
            ? item.day! - 1
            : [
                for (var d = 0; d < days; d++)
                  if (centres[d] != null) d,
              ].reduce((a, b) => _legs[centres[a]!][i] <= _legs[centres[b]!][i] ? a : b),
    ];

    final members = _members(assigned);
    final cost = [for (var d = 0; d < days; d++) _dayCost(members[d], d)];
    bool accept(int a, int b, List<int> newA, List<int> newB) {
      final costA = _dayCost(newA, a);
      final costB = _dayCost(newB, b);
      if (costA + costB >= cost[a] + cost[b] - 1e-6) return false;
      members[a] = newA;
      members[b] = newB;
      cost[a] = costA;
      cost[b] = costB;
      return true;
    }

    for (var pass = 0; pass < 40; pass++) {
      var better = false;
      for (final i in free) {
        for (var d = 0; d < days; d++) {
          final from = assigned[i];
          if (d == from) continue;
          if (accept(from, d, [for (final m in members[from]) if (m != i) m], [...members[d], i])) {
            assigned[i] = d;
            better = true;
          }
        }
      }
      for (final i in items.length > 100 ? const <int>[] : free) {
        for (final j in free) {
          final (a, b) = (assigned[i], assigned[j]);
          if (i >= j || a == b) continue;
          final newA = [for (final m in members[a]) if (m != i) m, j];
          final newB = [for (final m in members[b]) if (m != j) m, i];
          if (accept(a, b, newA, newB)) {
            assigned[i] = b;
            assigned[j] = a;
            better = true;
          }
        }
      }
      if (!better) break;
    }
    return assigned;
  }
}
