import 'dart:math';

import 'catalog.dart';
import 'models.dart';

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
  void add(Map<String, Place> to, Place? p) {
    if (p == null || trip.visited.contains(p.id) || p.subs.contains(dwarfSub)) return;
    to[p.id] ??= p;
  }

  for (final id in trip.plan.toList()..sort()) {
    add(result, catalog.place(id));
  }
  for (final id in liked) {
    add(result, catalog.place(id));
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
  // Proponowane są zawsze te same: inaczej każde „chcę” dokładałoby nową kartę i talia nie miałaby końca.
  final proposed = <String, Place>{};
  for (var i = 0; proposed.length < extra && categories.any((list) => i < list.length); i++) {
    for (final list in categories) {
      if (i < list.length && proposed.length < extra) add(proposed, list[i]);
    }
  }
  for (final MapEntry(:key, :value) in proposed.entries) {
    result[key] ??= value;
  }
  return result.values.toList();
}

/// Ile odejmuje głos „nie”.
const _no = -1.2;

/// Poparcie miejsca w całej grupie. Ujemne: więcej osób nie chce niż chce.
double score(Iterable<Vote> votes) => votes.fold(0, (sum, v) => sum + (v == Vote.no ? _no : v.weight));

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
