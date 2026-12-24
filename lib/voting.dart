import 'dart:math';

import 'catalog.dart';
import 'models.dart';
import 'opening_hours.dart';

/// Osoba głosująca w podróży.
class Voter {
  const Voter({required this.id, required this.nick, required this.votes, this.me = false});

  /// Id konta. Puste u kogoś, kto głosuje sam, bez konta.
  final String id;
  final String nick;
  final Map<String, Vote> votes;
  final bool me;

  Vote of(String placeId) => votes[placeId] ?? Vote.none;
}

/// Miejsca do głosowania, u wszystkich w podróży te same i w tej samej kolejności.
///
/// Najpierw to, co jest już w planie, potem miejsca, które ktoś wybrał, a na koniec [extra]
/// najciekawszych z zainteresowań podróży, na zmianę z różnych kategorii.
List<Place> ballot(Catalog catalog, Trip trip, Iterable<Voter> voters, {int extra = 30}) {
  final liked = {
    for (final voter in voters)
      for (final MapEntry(:key, :value) in voter.votes.entries)
        if (value.weight > 0) key,
  }.toList()..sort();
  final result = <String, Place>{};
  void add(Place? p) {
    if (p == null || trip.visited.contains(p.id) || p.subs.contains(dwarfSub)) return;
    result[p.id] ??= p;
  }

  for (final id in trip.plan.toList()..sort()) {
    add(catalog.place(id));
  }
  for (final id in liked) {
    add(catalog.place(id));
  }
  final byCategory = <String, List<Place>>{};
  for (final p in trip.subs.isEmpty ? catalog.placesIn(trip.cityId) : catalog.matching(trip.cityId, trip.subs)) {
    if (trip.subs.isEmpty && !p.curated) continue;
    byCategory.putIfAbsent(catalog.mainSub(p, trip.subs).categoryId, () => []).add(p);
  }
  double worth(Place p) => (p.curated ? 40 : 0) + min(p.score, 12) + min(p.fame, 40) * 0.8 + (p.photo == null ? 0 : 6);
  for (final list in byCategory.values) {
    list.sort((a, b) => switch (worth(b).compareTo(worth(a))) {
      0 => a.id.compareTo(b.id),
      final order => order,
    });
  }
  final categories = [for (final c in catalog.categories) ?byCategory[c.id]];
  final size = result.length + extra;
  for (var i = 0; result.length < size && categories.any((list) => i < list.length); i++) {
    for (final list in categories) {
      if (i < list.length && result.length < size) add(list[i]);
    }
  }
  return result.values.toList();
}

/// Miejsce, które może trafić do planu z głosów.
class Candidate {
  const Candidate({
    required this.id,
    required this.minutes,
    required this.votes,
    this.isFood = false,
    this.hours,
    this.fixed = false,
  });

  final String id;
  final int minutes;

  /// Głosy kolejnych osób.
  final List<Vote> votes;
  final bool isFood;
  final OpeningHours? hours;

  /// Zostaje w planie niezależnie od głosów.
  final bool fixed;
}

/// Średni dojazd między miejscami, w minutach.
const _hop = 20;

/// Ile odejmuje głos „nie”.
const _no = -1.2;

/// Poparcie miejsca w całej grupie.
double score(Iterable<Vote> votes) => votes.fold(0, (sum, v) => sum + (v == Vote.no ? _no : v.weight));

/// Część zaplanowanego czasu, którą zajmą miejsca o podanych długościach wizyt.
double fullness(Iterable<int> minutes, {required int days, required int dayMinutes}) =>
    minutes.fold(0, (sum, m) => sum + m + _hop) / (days * dayMinutes);

/// Wybiera miejsca, które zmieszczą się w [days] dniach po [dayMinutes] minut.
///
/// Każde kolejne spełnione życzenie tej samej osoby liczy się mniej, więc pierwszeństwo mają
/// miejsca dla tych, którzy dostali dotąd najmniej. Głosy „nie” przesuwają miejsce na koniec,
/// a wykreślają je dopiero wtedy, gdy przeważą: jedno „nie” nie zabierze nikomu jego „koniecznie”.
Set<String> choosePlaces(List<Candidate> candidates, {required int days, required int dayMinutes, DateTime? first}) {
  final voters = candidates.isEmpty ? 0 : candidates.first.votes.length;
  final got = List.filled(voters, 0.0);
  final chosen = <String>{};
  var left = days * dayMinutes;
  var meals = days * 2;

  void take(Candidate c) {
    chosen.add(c.id);
    left -= c.minutes + _hop;
    if (c.isFood) meals--;
    for (final (i, vote) in c.votes.indexed) {
      got[i] += vote.weight;
    }
  }

  bool open(Candidate c) {
    final hours = c.hours;
    if (first == null || hours == null) return true;
    return [
      for (var d = 0; d < days; d++) DateTime(first.year, first.month, first.day + d),
    ].any(hours.isOpenOn);
  }

  candidates.where((c) => c.fixed).forEach(take);
  final pool = [
    for (final c in candidates)
      if (!c.fixed && score(c.votes) > 0 && open(c)) c,
  ];
  while (true) {
    Candidate? best;
    var bestRate = 0.0;
    for (final c in pool) {
      if (chosen.contains(c.id) || c.minutes + _hop > left || (c.isFood && meals <= 0)) continue;
      var gain = 0.0;
      for (final (i, vote) in c.votes.indexed) {
        gain += vote == Vote.no ? _no : vote.weight / (1 + got[i]);
      }
      gain = max(gain, score(c.votes) * 0.01);
      // Długa wizyta musi być warta więcej, ale nie proporcjonalnie do czasu.
      final rate = gain / sqrt((c.minutes + _hop) / 60);
      if (rate > bestRate + 1e-9) {
        best = c;
        bestRate = rate;
      }
    }
    if (best == null) return chosen;
    take(best);
  }
}

/// Ile życzeń każdej osoby jest w [chosen] i ile ich miała.
List<({Voter voter, int got, int all})> satisfaction(List<Voter> voters, Set<String> chosen, {Set<String>? among}) => [
  for (final voter in voters)
    if ([
          for (final MapEntry(:key, :value) in voter.votes.entries)
            if (value.weight > 0 && (among == null || among.contains(key))) key,
        ]
        case final wishes when wishes.isNotEmpty)
      (voter: voter, got: wishes.where(chosen.contains).length, all: wishes.length),
];
