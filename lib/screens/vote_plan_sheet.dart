import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../opening_hours.dart';
import '../voting.dart';
import 'days.dart';
import 'vote_screen.dart';

/// Wynik okienka „Ułóż plan z głosów”.
class VotePlan {
  const VotePlan({required this.places, required this.days, required this.first});

  /// Cała nowa zawartość planu, razem z odwiedzonymi.
  final Set<String> places;
  final int days;
  final DateTime? first;
}

Future<VotePlan?> showVotePlanSheet(BuildContext context, {required AppState state, required Trip trip}) =>
    showModalBottomSheet<VotePlan>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => VotePlanForm(state: state, trip: trip),
    );

class VotePlanForm extends StatefulWidget {
  const VotePlanForm({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  @override
  State<VotePlanForm> createState() => _VotePlanFormState();
}

class _VotePlanFormState extends State<VotePlanForm> {
  late int _days = widget.trip.dayCount > 0 ? widget.trip.dayCount : 3;
  late DateTime? _first = widget.trip.firstDay;
  int _hours = 7;
  bool _keep = true;

  List<Voter> get _voters => widget.state.votersOf(widget.trip);

  /// Plan bez miejsc, w których ktoś już był.
  Set<String> get _planned => widget.trip.plan.difference(widget.trip.visited);

  Set<String> _choose(List<Voter> voters) {
    final catalog = widget.state.catalog;
    final trip = widget.trip;
    final ids = {
      for (final v in voters)
        for (final MapEntry(:key, :value) in v.votes.entries)
          if (value.weight > 0 && !trip.visited.contains(key)) key,
      if (_keep) ..._planned,
    }.toList()..sort();
    return choosePlaces(
      [
        for (final id in ids)
          if (catalog.place(id) case final Place p)
            if (catalog.mainSub(p, trip.subs) case final sub)
              Candidate(
                id: id,
                minutes: sub.minutes,
                votes: [for (final v in voters) v.of(id)],
                isFood: sub.categoryId == 'food',
                hours: OpeningHours.parse(p.hours),
                fixed: _keep && trip.plan.contains(id),
              ),
      ],
      days: _days,
      dayMinutes: _hours * 60,
      first: _first,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) {
      final s = widget.state.s;
      final text = Theme.of(context).textTheme;
      final muted = text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      final voters = _voters;
      final chosen = _choose(voters);
      final catalog = widget.state.catalog;
      final full = fullness(
        [
          for (final id in chosen)
            if (catalog.place(id) case final Place p) catalog.mainSub(p, widget.trip.subs).minutes,
        ],
        days: _days,
        dayMinutes: _hours * 60,
      );
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.planFromVotes, style: text.headlineSmall),
            const SizedBox(height: 6),
            Text(s.planFromVotesHint, style: muted),
            const SizedBox(height: 14),
            DayCountField(s: s, count: _days, onChanged: (count) => setState(() => _days = count)),
            const SizedBox(height: 6),
            FirstDayField(s: s, day: _first, onChanged: (day) => setState(() => _first = day)),
            const SizedBox(height: 6),
            Text(s.pace, style: text.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 5, label: Text(s.paceSlow)),
                ButtonSegment(value: 7, label: Text(s.paceNormal)),
                ButtonSegment(value: 10, label: Text(s.paceFast)),
              ],
              selected: {_hours},
              onSelectionChanged: (value) => setState(() => _hours = value.first),
            ),
            const SizedBox(height: 6),
            Text(s.paceHours(_hours), style: muted),
            if (_planned.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.keepPlan),
                value: _keep,
                onChanged: (on) => setState(() => _keep = on),
              ),
            const Divider(height: 28),
            Text(s.fits(chosen.length), style: text.titleMedium),
            if (full < 0.6) ...[const SizedBox(height: 4), Text(s.roomLeft, style: muted)],
            const SizedBox(height: 10),
            for (final (:voter, :got, :all) in satisfaction(voters, chosen.union(widget.trip.visited)))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    VoterDot(voter, index: voters.indexOf(voter), radius: 12),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(voter.me ? s.you : voter.nick, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(width: 80, child: LinearProgressIndicator(value: got / all)),
                    const SizedBox(width: 10),
                    Text(s.wishes(got, all), style: muted),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(s.arrange),
              onPressed: chosen.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(
                      VotePlan(
                        places: chosen.union(widget.trip.plan.intersection(widget.trip.visited)),
                        days: _days,
                        first: _first,
                      ),
                    ),
            ),
          ],
        ),
      );
    },
  );
}
