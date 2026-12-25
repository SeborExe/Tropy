import 'dart:math';

import 'opening_hours.dart';

/// Co zrobić z jedzeniem na trasie.
enum FoodWish { skip, onTheWay, first }

/// Odcinek między dwoma punktami. Czas jest szacunkiem z odległości w linii prostej.
class Leg {
  const Leg({required this.meters, required this.minutes, required this.walking});

  factory Leg.between(double lat1, double lng1, double lat2, double lng2) {
    // Ulice są średnio o jakieś 30% dłuższe niż linia prosta.
    final meters = distanceMeters(lat1, lng1, lat2, lng2) * 1.3;
    return Leg.walkable(meters, meters / 75);
  }

  /// Długie dojścia zamienia na szacowany przejazd komunikacją.
  factory Leg.walkable(double meters, double walk) {
    final transit = 12 + meters / 1000 * 2.6;
    final walking = walk <= 30 || walk <= transit;
    return Leg(meters: meters, minutes: walking ? walk : transit, walking: walking);
  }

  final double meters;
  final double minutes;
  final bool walking;
}

/// Dalej od centrum miasta niż tyle metrów trasa nie może się zaczynać.
const cityRadius = 45000.0;

double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
  const rad = pi / 180;
  final h =
      pow(sin((lat2 - lat1) * rad / 2), 2) +
      cos(lat1 * rad) * cos(lat2 * rad) * pow(sin((lng2 - lng1) * rad / 2), 2);
  return 12742000 * asin(sqrt(h));
}

class RouteCandidate {
  const RouteCandidate({
    required this.id,
    required this.lat,
    required this.lng,
    required this.minutes,
    required this.group,
    required this.category,
    this.value = 1,
    this.isFood = false,
    this.hours,
  });

  final String id;
  final double lat;
  final double lng;

  /// Ile trwa wizyta.
  final int minutes;

  /// Podkategoria i kategoria: kolejne podobne miejsca są mniej warte.
  final String group;
  final String category;
  final double value;
  final bool isFood;
  final OpeningHours? hours;
}

class RouteRequest {
  const RouteRequest({
    required this.lat,
    required this.lng,
    required this.count,
    this.minutes,
    this.food = FoodWish.onTheWay,
    this.fixedChoice = false,
    this.startAt,
  });

  final double lat;
  final double lng;
  final int count;

  /// Limit czasu razem z dojściami i zwiedzaniem.
  final int? minutes;
  final FoodWish food;

  /// true: miejsca wybrał użytkownik (plan), liczy się tylko krótka droga.
  /// false: liczy się też to, jak ciekawe i różne są miejsca.
  final bool fixedChoice;

  /// Godzina startu. Gdy jej brak, godziny otwarcia nie są sprawdzane.
  final DateTime? startAt;
}

/// Wybiera miejsca i układa je w kolejności. Trasa kończy się na ostatnim miejscu.
///
/// To przybliżenie: buduje kilka tras, dokładając za każdym razem najbardziej opłacalne
/// miejsce, potem poprawia je zamianami i zwraca najlepszą.
class RoutePlanner {
  RoutePlanner(List<RouteCandidate> pool, this.request) : _pool = _shortlist(pool, request) {
    final n = _pool.length;
    _legs = List.generate(n + 1, (i) {
      final (lat, lng) = i == n ? (request.lat, request.lng) : (_pool[i].lat, _pool[i].lng);
      return List.generate(n, (j) => Leg.between(lat, lng, _pool[j].lat, _pool[j].lng).minutes);
    });
    final other = _pool.where((c) => !c.isFood).length;
    // W trybie planu miejsca o wartości poniżej 1 to dołożone lokale: wystarczy jeden.
    _maxFood = !request.fixedChoice
        ? max((request.count / 3).ceil(), request.count - other)
        : _pool.any((c) => c.value < 1)
        ? 1
        : n;
  }

  /// Tyle minut musi minąć między posiłkami, gdy miejsca dobiera aplikacja.
  static const _mealGap = 150;

  static const _shortlistSize = 170;

  final RouteRequest request;
  final List<RouteCandidate> _pool;
  late final List<List<double>> _legs;
  late final int _maxFood;

  double get _travelCost => request.fixedChoice ? 1 : 0.2;

  /// Najciekawsze miejsca w rozsądnej odległości, żeby liczenie trwało ułamek sekundy.
  static List<RouteCandidate> _shortlist(List<RouteCandidate> pool, RouteRequest r) {
    var usable = pool;
    if (!r.fixedChoice && r.food == FoodWish.skip) usable = [for (final c in pool) if (!c.isFood) c];
    if (usable.length <= _shortlistSize) return usable;
    final rank = {
      for (final c in usable) c.id: c.value - 0.08 * Leg.between(r.lat, r.lng, c.lat, c.lng).minutes,
    };
    List<RouteCandidate> best(Iterable<RouteCandidate> from, int n) =>
        (from.toList()..sort((a, b) => rank[b.id]!.compareTo(rank[a.id]!))).take(n).toList();
    // Osobna pula na jedzenie, żeby restauracje nie wyparły reszty i odwrotnie.
    return [
      ...best(usable.where((c) => !c.isFood), _shortlistSize - 60),
      ...best(usable.where((c) => c.isFood), 60),
    ];
  }

  /// Wartość trasy albo null, gdy łamie któryś warunek.
  double? _score(List<int> order) {
    var from = _pool.length;
    var travel = 0.0;
    var clock = 0.0;
    var value = 0.0;
    var food = 0;
    double? lastMeal;
    final groups = <String, int>{};
    final categories = <String, int>{};
    if (request.food == FoodWish.first && !_pool[order.first].isFood) return null;
    for (final i in order) {
      final c = _pool[i];
      final leg = _legs[from][i];
      travel += leg;
      clock += leg;
      final start = request.startAt;
      if (!request.fixedChoice && start != null && c.hours != null) {
        // Musi być otwarte przy wejściu i jeszcze chwilę potem.
        final arrival = start.add(Duration(minutes: clock.round()));
        if (!c.hours!.isOpen(arrival) || !c.hours!.isOpen(arrival.add(Duration(minutes: min(c.minutes, 30))))) {
          return null;
        }
      }
      if (c.isFood && !request.fixedChoice) {
        if (lastMeal != null && clock - lastMeal < _mealGap) return null;
        lastMeal = clock + c.minutes;
      }
      clock += c.minutes;
      if (c.isFood && ++food > _maxFood) return null;
      if (request.fixedChoice) {
        value += c.value * 1000;
      } else {
        final g = groups[c.group] ?? 0;
        final k = categories[c.category] ?? 0;
        value += c.value * pow(0.6, g) * pow(0.85, k);
        if (c.isFood && food == 1) value += 4;
        groups[c.group] = g + 1;
        categories[c.category] = k + 1;
      }
      from = i;
    }
    final limit = request.minutes;
    if (limit != null && clock > limit) return null;
    return value - _travelCost * travel;
  }

  List<String> plan() {
    if (_pool.isEmpty || request.count < 1) return const [];
    // Punkty wyjścia: najlepsze trasy złożone z jednego miejsca.
    final seeds = <(int, double)>[
      for (var i = 0; i < _pool.length; i++)
        if (_score([i]) case final double s) (i, s),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (seeds.isEmpty) return const [];
    List<int>? best;
    var bestScore = double.negativeInfinity;
    for (final (seed, _) in seeds.take(request.fixedChoice ? 24 : 5)) {
      final order = _improve(_grow([seed]));
      final score = _score(order)!;
      if (score > bestScore) {
        best = order;
        bestScore = score;
      }
    }
    return [for (final i in best!) _pool[i].id];
  }

  /// Dokłada miejsca, dopóki jest czas i trasa na tym zyskuje.
  List<int> _grow(List<int> start) {
    var order = start;
    var score = _score(order)!;
    while (order.length < request.count) {
      List<int>? next;
      var nextScore = double.negativeInfinity;
      for (var i = 0; i < _pool.length; i++) {
        if (order.contains(i)) continue;
        for (var at = 0; at <= order.length; at++) {
          final trial = [...order]..insert(at, i);
          final s = _score(trial);
          if (s != null && s > nextScore) {
            next = trial;
            nextScore = s;
          }
        }
      }
      // Dalekie, mało ciekawe miejsce nie jest warte drogi tylko po to, żeby dobić do liczby.
      if (next == null || nextScore < score - 1.5) break;
      order = next;
      score = nextScore;
    }
    return order;
  }

  /// Poprawia kolejność (odwracanie i przenoszenie) i podmienia miejsca na lepsze.
  List<int> _improve(List<int> start) {
    var order = start;
    var score = _score(order)!;
    bool accept(List<int> trial) {
      final s = _score(trial);
      if (s == null || s <= score + 1e-9) return false;
      order = trial;
      score = s;
      return true;
    }

    for (var pass = 0; pass < 6; pass++) {
      var better = false;
      for (var i = 0; i < order.length - 1; i++) {
        for (var j = i + 1; j < order.length; j++) {
          better |= accept([
            ...order.sublist(0, i),
            ...order.sublist(i, j + 1).reversed,
            ...order.sublist(j + 1),
          ]);
        }
      }
      for (var i = 0; i < order.length; i++) {
        for (var j = 0; j < order.length; j++) {
          if (i == j) continue;
          final trial = [...order];
          trial.insert(j, trial.removeAt(i));
          better |= accept(trial);
        }
      }
      for (var at = 0; at < order.length; at++) {
        for (var i = 0; i < _pool.length; i++) {
          if (!order.contains(i)) better |= accept([...order]..[at] = i);
        }
      }
      if (!better) break;
    }
    return order;
  }
}
