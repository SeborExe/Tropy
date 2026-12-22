import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import 'map_screen.dart';

class InterestsScreen extends StatefulWidget {
  const InterestsScreen({super.key, required this.state, required this.trip, required this.isNew});

  final AppState state;
  final Trip trip;
  final bool isNew;

  @override
  State<InterestsScreen> createState() => _InterestsScreenState();
}

class _InterestsScreenState extends State<InterestsScreen> {
  late final Set<String> _selected = {...widget.trip.subs};
  late final Map<String, int> _counts = widget.state.catalog.countsIn(widget.trip.cityId);

  void _done() {
    widget.trip.subs
      ..clear()
      ..addAll(_selected);
    widget.state.touch(widget.trip);
    final navigator = Navigator.of(context);
    if (widget.isNew) {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => MapScreen(state: widget.state, trip: widget.trip)),
      );
    } else {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final catalog = widget.state.catalog;
    final found = catalog.matching(widget.trip.cityId, _selected).length;
    return Scaffold(
      appBar: AppBar(title: Text(s.interests)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          for (final category in catalog.categories)
            if (category.subs.any((sub) => _counts.containsKey(sub.id))) _category(category),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: found == 0 ? null : _done,
            child: Text(found == 0 ? s.pickSome : s.showOnMap(found)),
          ),
        ),
      ),
    );
  }

  Widget _category(PlaceCategory category) {
    final s = widget.state.s;
    final lang = widget.state.lang;
    final color = hexColor(category.color);
    // Podkategorie bez miejsc w tym mieście w ogóle się nie pokazują.
    final subs = category.subs.where((sub) => _counts.containsKey(sub.id)).toList();
    final all = subs.every((sub) => _selected.contains(sub.id));
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(categoryIcon(category.id), color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category.name(lang),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  final ids = subs.map((sub) => sub.id);
                  if (all) {
                    _selected.removeAll(ids);
                  } else {
                    _selected.addAll(ids);
                  }
                }),
                child: Text(all ? s.clear : s.selectAll),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final sub in subs)
                FilterChip(
                  label: Text('${sub.name(lang)}  ${_counts[sub.id]}'),
                  selected: _selected.contains(sub.id),
                  selectedColor: color,
                  checkmarkColor: Colors.white,
                  labelStyle: _selected.contains(sub.id) ? const TextStyle(color: Colors.white) : null,
                  onSelected: (on) => setState(() => on ? _selected.add(sub.id) : _selected.remove(sub.id)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
