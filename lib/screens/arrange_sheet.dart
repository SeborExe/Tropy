import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../arranger.dart';
import '../day_planner.dart';
import '../models.dart';
import '../voting.dart';
import 'days.dart';
import 'vote_screen.dart';

/// Wynik okienka „Ułóż plan”.
class ArrangeResult {
  const ArrangeResult({required this.count, required this.first, required this.pace, required this.meals, this.dayOf});

  /// Zero oznacza usunięcie podziału na dni.
  final int count;
  final DateTime? first;
  final Pace pace;
  final int meals;

  /// Miejsca z ich dniami. Null: tylko ustaw dni, bez układania.
  final Map<String, int?>? dayOf;
}

Future<ArrangeResult?> showArrangeSheet(
  BuildContext context, {
  required AppState state,
  required Trip trip,
  bool keep = false,
}) => showModalBottomSheet<ArrangeResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => ArrangeForm(state: state, trip: trip, keep: keep),
);

/// Ustawienia planu i podgląd dni, zanim cokolwiek się zmieni.
class ArrangeForm extends StatefulWidget {
  const ArrangeForm({super.key, required this.state, required this.trip, this.keep = false});

  final AppState state;
  final Trip trip;
  final bool keep;

  @override
  State<ArrangeForm> createState() => _ArrangeFormState();
}

class _ArrangeFormState extends State<ArrangeForm> {
  late int _count = widget.trip.dayCount > 0 ? widget.trip.dayCount : 3;
  late DateTime? _first = widget.trip.firstDay;
  late Pace _pace = widget.trip.pace;
  late int _meals = widget.trip.meals;
  late bool _keep = widget.keep;

  DayPlan? _plan;
  List<DayItem> _items = const [];
  bool _busy = false;
  int _attempt = 0;
  Timer? _wait;

  Trip get _trip => widget.trip;
  late final Arranger _arranger = Arranger(widget.state, _trip);
  late final Set<String> _pool = _arranger.pool();

  DayRules get _rules => DayRules(pace: _pace, meals: _meals, first: _first);

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _change(VoidCallback change) {
    setState(change);
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 200), _refresh);
  }

  /// Układa plan do podglądu. Przy szybkich zmianach liczy się tylko ostatnia.
  Future<void> _refresh() async {
    final attempt = ++_attempt;
    setState(() => _busy = true);
    final items = [
      for (final item in _arranger.items(_pool, keep: _keep))
        if (!_arranger.unwanted(item.id)) item,
    ];
    DayPlan? plan;
    try {
      plan = await planDaysInBackground(items, _count, _rules);
    } on Object catch (e) {
      debugPrint('Plan: $e');
    }
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _busy = false;
      _items = items;
      _plan = plan ?? _plan;
    });
  }

  void _close({int? count, Map<String, int?>? dayOf}) => Navigator.of(
    context,
  ).pop(ArrangeResult(count: count ?? _count, first: _first, pace: _pace, meals: _meals, dayOf: dayOf));

  void _use(DayPlan plan) => _close(
    dayOf: {
      for (final id in _pool) id: null,
      for (final (d, day) in plan.days.indexed)
        for (final id in day) id: d + 1,
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final assigned = _pool.any((id) => _trip.dayFor(id) != null && !_trip.visited.contains(id));
    final plan = _plan;
    final manyMeals = _items.where((i) => i.kind == StopKind.meal).length > _count * 2;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.makePlan, style: text.headlineSmall),
          const SizedBox(height: 12),
          DayCountField(s: s, count: _count, onChanged: (count) => _change(() => _count = count)),
          const SizedBox(height: 6),
          FirstDayField(s: s, day: _first, onChanged: (day) => _change(() => _first = day)),
          const SizedBox(height: 6),
          Text(s.pace, style: text.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<Pace>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: Pace.slow, label: Text(s.paceSlow)),
              ButtonSegment(value: Pace.normal, label: Text(s.paceNormal)),
              ButtonSegment(value: Pace.fast, label: Text(s.paceFast)),
            ],
            selected: {_pace},
            onSelectionChanged: (value) => _change(() => _pace = value.first),
          ),
          const SizedBox(height: 6),
          Text(s.paceUntil(s.clock(_pace.end), _pace.stops), style: muted),
          if (manyMeals || _meals != 2) ...[
            const SizedBox(height: 14),
            Text(s.mealsPerDay, style: text.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              segments: [for (final n in const [1, 2, 3, 4]) ButtonSegment(value: n, label: Text('$n'))],
              selected: {_meals},
              onSelectionChanged: (value) => _change(() => _meals = value.first),
            ),
          ],
          if (assigned)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.keepDays),
              value: _keep,
              onChanged: (on) => _change(() => _keep = on),
            ),
          const SizedBox(height: 14),
          if (plan == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            AnimatedOpacity(
              opacity: _busy ? 0.45 : 1,
              duration: const Duration(milliseconds: 150),
              child: _preview(plan),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: Text(s.usePlan),
            onPressed: plan == null || _busy || _items.isEmpty ? null : () => _use(plan),
          ),
          const SizedBox(height: 4),
          if (_trip.dayCount > 0)
            TextButton(onPressed: () => _close(count: 0), child: Text(s.removeDays))
          else
            TextButton(onPressed: _close, child: Text(s.arrangeMyself)),
        ],
      ),
    );
  }

  Widget _preview(DayPlan plan) {
    final state = widget.state;
    final s = state.s;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final byId = {for (final item in _items) item.id: item};
    final days = [
      for (final (d, ids) in plan.days.indexed)
        if ([for (final id in ids) ?byId[id]] case final items) (scheduleDay(items, d + 1, _rules), items),
    ];
    final placed = plan.days.fold(0, (sum, day) => sum + day.length);
    final reasons = <SpareReason, int>{};
    for (final id in _pool) {
      final reason = _arranger.unwanted(id)
          ? SpareReason.votes
          : plan.spare.contains(id)
          ? _arranger.why(byId[id]!, days, _rules)
          : null;
      // Planer sprawdził już wszystkie dni, więc „zmieściłoby się” byłoby tu nieprawdą.
      if (reason != null) reasons.update(reason == SpareReason.fresh ? SpareReason.time : reason, (n) => n + 1, ifAbsent: () => 1);
    }
    final voters = state.votersOf(_trip);
    final chosen = {for (final day in plan.days) ...day};
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.fitsOf(placed, _pool.length), style: text.titleMedium),
            const SizedBox(height: 10),
            for (final (d, (schedule, items)) in days.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    DayBadge(d + 1, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _arranger.landmark([for (final i in items) ?state.catalog.place(i.id)])?.name(state.lang) ??
                                s.emptyDay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall,
                          ),
                          if (items.isNotEmpty)
                            Text(
                              '${s.places(items.length)} · ${s.clock(schedule.stops.first.$2)}–${s.clock(schedule.end)}',
                              style: muted,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (reasons.isNotEmpty) ...[
              const Divider(height: 16),
              Text(s.spareCount(reasons.values.fold(0, (a, b) => a + b)), style: text.titleSmall),
              const SizedBox(height: 4),
              for (final MapEntry(:key, :value) in reasons.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text('• ${s.places(value)}: ${s.spareReason(key.name, _meals)}', style: muted),
                ),
              const SizedBox(height: 6),
            ],
            if (voters.length > 1) ...[
              const Divider(height: 16),
              for (final (:voter, :got, :all) in satisfaction(voters, chosen.union(_trip.visited)))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      VoterDot(voter, index: voters.indexOf(voter), radius: 12),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(voter.me ? s.you : voter.nick, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Text(s.wishes(got, all), style: muted),
                    ],
                  ),
                ),
            ],
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 10),
              shape: const Border(),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(s.howPlanned, style: text.titleSmall),
              children: [
                for (final line in s.howPlannedLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('• $line', style: muted),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
