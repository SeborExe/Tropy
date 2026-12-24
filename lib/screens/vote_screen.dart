import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../photo.dart';
import '../voting.dart';
import 'account.dart';
import 'place_sheet.dart';
import 'place_thumb.dart';
import 'share.dart';
import 'vote_plan_sheet.dart';

IconData voteIcon(Vote vote) => switch (vote) {
  Vote.none => Icons.how_to_vote_outlined,
  Vote.no => Icons.close,
  Vote.want => Icons.favorite,
  Vote.must => Icons.star_rounded,
};

Color voteColor(Vote vote, ColorScheme scheme) => switch (vote) {
  Vote.none || Vote.no => scheme.onSurfaceVariant,
  Vote.want => scheme.primary,
  Vote.must => gold,
};

/// Kółko z inicjałem osoby. Na jednym telefonie każdy ma stały kolor.
class VoterDot extends StatelessWidget {
  const VoterDot(this.voter, {super.key, required this.index, this.radius = 10});

  final Voter voter;
  final int index;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    // Pierwsze kolory dni są zajęte przez czerwień przycisków, więc zaczynamy od drugiego.
    backgroundColor: hexColor(dayColor(index + 2)),
    foregroundColor: Colors.white,
    child: Text(
      voter.nick.characters.first.toUpperCase(),
      style: TextStyle(fontSize: radius * 1.05, fontWeight: FontWeight.w800, height: 1),
    ),
  );
}

/// Kto jak zagłosował na miejsce: gwiazdka i serce z inicjałami osób.
class VoteMarks extends StatelessWidget {
  const VoteMarks({super.key, required this.voters, required this.placeId, this.withNo = true});

  final List<Voter> voters;
  final String placeId;
  final bool withNo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        for (final vote in [Vote.must, Vote.want, if (withNo) Vote.no])
          if ([for (final (i, v) in voters.indexed) if (v.of(placeId) == vote) (i, v)] case final who when who.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(voteIcon(vote), size: 16, color: voteColor(vote, scheme)),
                for (final (i, v) in who) Padding(padding: const EdgeInsets.only(left: 3), child: VoterDot(v, index: i)),
              ],
            ),
      ],
    );
  }
}

/// Głosowanie na miejsca i wyniki całej grupy. Zwraca [VotePlan], gdy ktoś chce ułożyć plan.
class VoteScreen extends StatefulWidget {
  const VoteScreen({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen> {
  int _extra = 30;
  bool _results = false;

  /// Miejsce na wierzchu. Trzymamy je, żeby głos znajomego nie podmienił karty przed oczami.
  String? _current;
  final List<String> _history = [];

  AppState get _state => widget.state;
  Trip get _trip => widget.trip;

  @override
  void initState() {
    super.initState();
    unawaited(_state.cloud.syncTrip(_trip));
  }

  void _vote(Place place, Vote vote) {
    setState(() {
      _history.add(place.id);
      _current = null;
    });
    _state.vote(_trip, place.id, vote);
  }

  void _undo() {
    final last = _history.removeLast();
    setState(() => _current = last);
    _state.vote(_trip, last, Vote.none);
  }

  Future<void> _invite() async {
    if (!await ensureAccount(context, _state) || !mounted) return;
    await showShareSheet(context, state: _state, trip: _trip);
  }

  Future<void> _plan() async {
    final plan = await showVotePlanSheet(context, state: _state, trip: _trip);
    if (plan != null && mounted) Navigator.of(context).pop(plan);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _state,
    builder: (context, _) {
      final s = _state.s;
      final voters = _state.votersOf(_trip);
      final deck = ballot(_state.catalog, _trip, voters, extra: _extra);
      final open = [for (final p in deck) if (_trip.voteOf(p.id) == Vote.none) p];
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Text(s.voting),
          actions: [
            if (!_results)
              IconButton(
                tooltip: s.undoVote,
                icon: const Icon(Icons.undo),
                onPressed: _history.isEmpty ? null : _undo,
              ),
            IconButton(tooltip: s.inviteFriends, icon: const Icon(Icons.group_add_outlined), onPressed: _invite),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: SegmentedButton<bool>(
                  expandedInsets: EdgeInsets.zero,
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(s.voteCards)),
                    ButtonSegment(value: true, label: Text(s.voteResults)),
                  ],
                  selected: {_results},
                  onSelectionChanged: (value) => setState(() => _results = value.first),
                ),
              ),
              Expanded(child: _results ? _resultList(voters) : _cards(deck, open)),
            ],
          ),
        ),
      );
    },
  );

  // ---------- karty ----------

  Widget _cards(List<Place> deck, List<Place> open) {
    final s = _state.s;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    if (open.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              Icon(deck.isEmpty ? Icons.search_off : Icons.done_all, size: 56, color: scheme.primary),
              const SizedBox(height: 16),
              if (deck.isEmpty)
                Text(s.nothingToVote, textAlign: TextAlign.center, style: text.bodyLarge)
              else ...[
                Text(s.votedAll, style: text.headlineSmall),
                const SizedBox(height: 8),
                Text(s.votedAllHint, textAlign: TextAlign.center, style: text.bodyLarge),
                const SizedBox(height: 24),
                FilledButton(onPressed: () => setState(() => _results = true), child: Text(s.voteResults)),
                const SizedBox(height: 8),
                TextButton(onPressed: () => setState(() => _extra += 20), child: Text(s.moreToVote)),
              ],
            ],
          ),
        ),
      );
    }
    var top = open.first;
    for (final p in open) {
      if (p.id == _current) top = p;
    }
    _current = top.id;
    final next = open.where((p) => p.id != top.id).firstOrNull;
    final done = deck.length - open.length;
    Widget button(Vote vote, String label, {bool big = false}) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: label,
            iconSize: big ? 34 : 28,
            padding: EdgeInsets.all(big ? 16 : 14),
            icon: Icon(voteIcon(vote), color: voteColor(vote, scheme)),
            onPressed: () => _vote(top, vote),
          ),
          const SizedBox(height: 4),
          Text(label, style: text.labelLarge),
        ],
      ),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(child: LinearProgressIndicator(value: done / deck.length)),
              const SizedBox(width: 12),
              Text(s.votedSoFar(done, deck.length)),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Następna karta czeka pod spodem, więc jej zdjęcie zdąży się wczytać.
                if (next != null)
                  ExcludeSemantics(
                    child: IgnorePointer(
                      child: _VoteCard(key: ValueKey('spód ${next.id}'), state: _state, trip: _trip, place: next),
                    ),
                  ),
                Dismissible(
                  key: ValueKey(top.id),
                  resizeDuration: null,
                  background: _swipe(Vote.want, Alignment.centerLeft),
                  secondaryBackground: _swipe(Vote.no, Alignment.centerRight),
                  onDismissed: (direction) =>
                      _vote(top, direction == DismissDirection.startToEnd ? Vote.want : Vote.no),
                  child: _VoteCard(state: _state, trip: _trip, place: top),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              button(Vote.no, s.voteNo),
              button(Vote.must, s.voteMust),
              button(Vote.want, s.voteWant, big: true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _swipe(Vote vote, Alignment side) => Align(
    alignment: side,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: CircleAvatar(
        radius: 30,
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: Icon(voteIcon(vote), size: 34, color: voteColor(vote, Theme.of(context).colorScheme)),
      ),
    ),
  );

  // ---------- wyniki ----------

  Widget _resultList(List<Voter> voters) {
    final s = _state.s;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final places = [
      for (final id in {for (final v in voters) ...v.votes.keys})
        if (voters.any((v) => v.of(id).weight > 0))
          if (_state.catalog.place(id) case final Place p) (p, score([for (final v in voters) v.of(id)])),
    ]..sort((a, b) => switch (b.$2.compareTo(a.$2)) {
        0 => a.$1.id.compareTo(b.$1.id),
        final order => order,
      });
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              if (voters.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      for (final (i, v) in voters.indexed)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VoterDot(v, index: i, radius: 13),
                            const SizedBox(width: 8),
                            Text(v.me ? s.you : v.nick, style: text.titleSmall),
                            const SizedBox(width: 6),
                            Text(
                              switch (v.votes.values.where((vote) => vote != Vote.none).length) {
                                0 => s.notVoted,
                                final n => s.votesCount(n),
                              },
                              style: muted,
                            ),
                          ],
                        ),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
                      leading: Icon(Icons.group_add_outlined, color: scheme.primary),
                      title: Text(s.voteAlone, style: text.titleMedium),
                      subtitle: Text(s.voteAloneHint),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _invite,
                    ),
                  ),
                ),
              if (places.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(s.noVotes, textAlign: TextAlign.center, style: text.bodyLarge),
                ),
              for (final (place, _) in places) _result(place, voters),
            ],
          ),
        ),
        if (places.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: Text(s.planFromVotes),
                onPressed: _plan,
              ),
            ),
          ),
      ],
    );
  }

  Widget _result(Place place, List<Voter> voters) {
    final s = _state.s;
    final sub = _state.catalog.mainSub(place, _trip.subs);
    final mine = _trip.voteOf(place.id);
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey(place.id),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      leading: PlaceThumb(
        place: place,
        category: _state.catalog.categoryOf(sub),
        travellerPhoto: _state.cloud.placePhoto(place, small: true),
        size: 52,
      ),
      title: Text(
        place.name(_state.lang),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: VoteMarks(voters: voters, placeId: place.id),
      ),
      trailing: PopupMenuButton<Vote>(
        tooltip: s.myVote,
        initialValue: mine,
        icon: Icon(voteIcon(mine), color: voteColor(mine, scheme)),
        onSelected: (vote) => _state.vote(_trip, place.id, vote),
        itemBuilder: (_) => [
          for (final (vote, label) in [
            (Vote.must, s.voteMust),
            (Vote.want, s.voteWant),
            (Vote.no, s.voteNo),
            (Vote.none, s.voteNone),
          ])
            PopupMenuItem(
              value: vote,
              child: Row(
                children: [
                  Icon(voteIcon(vote), color: voteColor(vote, scheme)),
                  const SizedBox(width: 12),
                  Text(label),
                ],
              ),
            ),
        ],
      ),
      onTap: () => showPlaceSheet(context, state: _state, trip: _trip, place: place),
    );
  }
}

/// Karta miejsca: zdjęcie na całą wysokość, a na nim nazwa i opis.
class _VoteCard extends StatelessWidget {
  const _VoteCard({super.key, required this.state, required this.trip, required this.place});

  final AppState state;
  final Trip trip;
  final Place place;

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final sub = state.catalog.mainSub(place, trip.subs);
    final category = state.catalog.categoryOf(sub);
    final photo = place.photo;
    final url = photo?.path ?? state.cloud.placePhoto(place);
    final rating = state.rating(place.id);
    final credit = photo != null
        ? s.photoBy(photo.by, photo.license)
        : url != null
        ? s.photoByUser(rating?.photoBy ?? '')
        : null;
    final base = hexColor(category.color);
    final plain = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(base, Colors.black, 0.15)!, Color.lerp(base, Colors.black, 0.6)!],
        ),
      ),
      child: Align(
        alignment: const Alignment(0, -0.35),
        child: Icon(placeIcon(place, category.id), size: 96, color: const Color(0x66FFFFFF)),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url == null) plain else Photo(PhotoImage(url), fallback: plain),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.35, 0.65, 1],
                colors: [Color(0x00000000), Color(0x99000000), Color(0xE6000000)],
              ),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: IconButton(
              tooltip: s.placeDetails,
              style: IconButton.styleFrom(backgroundColor: const Color(0x73000000), foregroundColor: Colors.white),
              icon: const Icon(Icons.info_outline),
              onPressed: () => showPlaceSheet(context, state: state, trip: trip, place: place),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 16),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(sub.name(state.lang), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      if (rating != null) RatingLabel(s.decimal(rating.average), rating.count),
                      if (trip.plan.contains(place.id))
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.bookmark, size: 16, color: Colors.white),
                            const SizedBox(width: 3),
                            Text(s.inPlan, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    place.name(state.lang),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.15),
                  ),
                  if (place.desc(state.lang) case final String desc) ...[
                    const SizedBox(height: 6),
                    Text(
                      desc,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15.5, height: 1.35),
                    ),
                  ],
                  if (credit != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      credit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Karta w zakładce Plan, która prowadzi do głosowania.
class VoteInvite extends StatelessWidget {
  const VoteInvite({super.key, required this.state, required this.trip, required this.onTap});

  final AppState state;
  final Trip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final text = Theme.of(context).textTheme;
    final voters = state.votersOf(trip);
    final alone = max(voters.length, trip.members.length) < 2;
    final voted = voters.any((v) => v.votes.values.any((vote) => vote != Vote.none));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
          leading: Icon(Icons.how_to_vote_outlined, color: Theme.of(context).colorScheme.primary),
          title: Text(alone ? s.voteCardAlone : s.voteCard, style: text.titleMedium),
          subtitle: !voted
              ? Text(alone ? s.voteCardAloneHint : s.voteCardHint)
              : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      for (final (i, v) in voters.indexed)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VoterDot(v, index: i),
                            const SizedBox(width: 5),
                            Text(s.votesCount(v.votes.values.where((vote) => vote != Vote.none).length)),
                          ],
                        ),
                    ],
                  ),
                ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}
