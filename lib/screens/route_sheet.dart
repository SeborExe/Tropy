import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../route_builder.dart';
import '../route_planner.dart';
import 'start_picker.dart';

/// Pyta o ustawienia trasy. Zwraca null, gdy użytkownik zamknie okienko.
Future<RouteOptions?> showRouteSheet(
  BuildContext context, {
  required AppState state,
  required City city,
  required int planned,
  RouteOptions? last,
  StartPoint? start,
  int? day,
}) => showModalBottomSheet<RouteOptions>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => RouteForm(state: state, city: city, planned: planned, last: last, start: start, day: day),
);

class RouteForm extends StatefulWidget {
  const RouteForm({
    super.key,
    required this.state,
    required this.city,
    required this.planned,
    this.last,
    this.start,
    this.day,
  });

  final AppState state;
  final City city;

  /// Ile nieodwiedzonych miejsc jest w planie.
  final int planned;
  final RouteOptions? last;

  /// Trasa na wybrany dzień: tylko z planu i domyślnie przez wszystkie jego miejsca.
  final int? day;

  /// Start wskazany przytrzymaniem mapy.
  final StartPoint? start;

  @override
  State<RouteForm> createState() => _RouteFormState();
}

class _RouteFormState extends State<RouteForm> {
  static const _hours = <int?>[null, 2, 3, 4, 6, 8];

  late bool _discover = widget.day == null && (widget.planned == 0 || (widget.last?.discover ?? false));
  late int _count = widget.day == null ? widget.last?.wanted ?? 5 : widget.planned;
  // Dzień ma już swój rozmiar, więc trasa obejmuje go w całości.
  late int? _minutes = widget.day == null ? widget.last?.minutes : null;
  late FoodWish _food = widget.last?.food ?? FoodWish.onTheWay;
  late StartPoint? _start = widget.start ?? widget.last?.start;
  late bool _fromMe = widget.start == null && (widget.last?.fromMe ?? true);

  Future<void> _pickStart() async {
    final picked = await Navigator.of(context).push<StartPoint>(
      MaterialPageRoute(builder: (_) => StartPicker(state: widget.state, city: widget.city, initial: _start)),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _start = picked;
      _fromMe = false;
    });
  }

  int get _max => _discover ? 10 : widget.day != null ? widget.planned : min(10, widget.planned);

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
          if (note != null) Text(note, style: text.titleMedium),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.day == null ? s.planRoute : '${s.day(widget.day!)}: ${s.route.toLowerCase()}',
            style: text.headlineSmall,
          ),
          const SizedBox(height: 14),
          if (widget.day == null) SegmentedButton<bool>(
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
              ButtonSegment(value: false, icon: const Icon(Icons.place_outlined), label: Text(s.startChosen)),
            ],
            selected: {_fromMe},
            onSelectionChanged: (v) {
              // Bez wybranego punktu od razu otwieramy mapę do jego ustawienia.
              if (v.first || _start != null) {
                setState(() => _fromMe = v.first);
              } else {
                _pickStart();
              }
            },
          ),
          if (!_fromMe)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place),
              title: Text(_start!.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: TextButton(onPressed: _pickStart, child: Text(s.changePoint)),
              onTap: _pickStart,
            ),
          const SizedBox(height: 22),
          FilledButton.icon(
            icon: const Icon(Icons.route),
            label: Text(s.planRoute),
            onPressed: () => Navigator.of(context).pop(
              RouteOptions(
                discover: _discover,
                count: count,
                wanted: widget.day == null ? _count : widget.last?.wanted ?? 5,
                minutes: _minutes,
                food: _food,
                fromMe: _fromMe,
                start: _start,
                day: widget.day,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
