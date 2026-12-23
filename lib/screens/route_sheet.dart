import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../route_builder.dart';
import '../route_planner.dart';

/// Pyta o ustawienia trasy. Zwraca null, gdy użytkownik zamknie okienko.
Future<RouteOptions?> showRouteSheet(
  BuildContext context, {
  required AppState state,
  required int planned,
  RouteOptions? last,
}) => showModalBottomSheet<RouteOptions>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => RouteForm(state: state, planned: planned, last: last),
);

class RouteForm extends StatefulWidget {
  const RouteForm({super.key, required this.state, required this.planned, this.last});

  final AppState state;

  /// Ile nieodwiedzonych miejsc jest w planie.
  final int planned;
  final RouteOptions? last;

  @override
  State<RouteForm> createState() => _RouteFormState();
}

class _RouteFormState extends State<RouteForm> {
  static const _hours = <int?>[null, 2, 3, 4, 6, 8];

  late bool _discover = widget.planned == 0 || (widget.last?.discover ?? false);
  late int _count = widget.last?.wanted ?? 5;
  late int? _minutes = widget.last?.minutes;
  late FoodWish _food = widget.last?.food ?? FoodWish.onTheWay;
  late bool _fromMe = widget.last?.fromMe ?? true;

  int get _max => _discover ? 10 : min(10, widget.planned);

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final text = Theme.of(context).textTheme;
    final count = min(_count, _max);
    Widget title(String value, [String? note]) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Row(
        children: [
          Expanded(child: Text(value, style: text.titleSmall)),
          if (note != null) Text(note, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.planRoute, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, enabled: widget.planned > 0, label: Text(s.fromPlan(widget.planned))),
              ButtonSegment(value: true, label: Text(s.discover)),
            ],
            selected: {_discover},
            onSelectionChanged: (v) => setState(() => _discover = v.first),
          ),
          const SizedBox(height: 8),
          Text(
            _discover ? (widget.planned == 0 ? '${s.noPlanLeft} ${s.discoverHint}' : s.discoverHint) : s.fromPlanHint,
            style: text.bodyMedium,
          ),
          title(s.howMany, '$count'),
          if (_max > 1)
            Slider(
              value: count.toDouble(),
              min: 1,
              max: _max.toDouble(),
              divisions: _max - 1,
              label: '$count',
              onChanged: (v) => setState(() => _count = v.round()),
            ),
          title(s.howLong),
          Wrap(
            spacing: 8,
            children: [
              for (final h in _hours)
                ChoiceChip(
                  label: Text(h == null ? s.noLimit : '$h h'),
                  selected: _minutes == (h == null ? null : h * 60),
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _minutes = h == null ? null : h * 60),
                ),
            ],
          ),
          if (_discover) ...[
            title(s.eating),
            SegmentedButton<FoodWish>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: FoodWish.skip, label: Text(s.eatSkip)),
                ButtonSegment(value: FoodWish.onTheWay, label: Text(s.eatOnWay)),
                ButtonSegment(value: FoodWish.first, label: Text(s.eatFirst)),
              ],
              selected: {_food},
              onSelectionChanged: (v) => setState(() => _food = v.first),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.hungry),
                subtitle: Text(s.hungryHint),
                value: _food == FoodWish.first,
                onChanged: (on) => setState(() => _food = on ? FoodWish.first : FoodWish.onTheWay),
              ),
            ),
          title(s.startFrom),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, icon: const Icon(Icons.my_location), label: Text(s.startMe)),
              ButtonSegment(value: false, icon: const Icon(Icons.filter_center_focus), label: Text(s.startMap)),
            ],
            selected: {_fromMe},
            onSelectionChanged: (v) => setState(() => _fromMe = v.first),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            icon: const Icon(Icons.route),
            label: Text(s.planRoute),
            onPressed: () => Navigator.of(context).pop(
              RouteOptions(
                discover: _discover,
                count: count,
                wanted: _count,
                minutes: _minutes,
                food: _food,
                fromMe: _fromMe,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
