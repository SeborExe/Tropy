import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import 'interest_picker.dart';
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
  late Set<String> _selected = {...widget.trip.subs};
  late final Map<String, int> _counts = widget.state.catalog.countsIn(widget.trip.cityId);

  void _done() {
    widget.trip.subs
      ..clear()
      ..addAll(_selected);
    widget.state.touch(widget.trip);
    // Pierwszy wybór zapamiętujemy jako profil. Potem zmienia się go na ekranie profilu.
    if (widget.state.interests.isEmpty) widget.state.setInterests(_selected);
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
      // Podkategorie bez miejsc w tym mieście w ogóle się nie pokazują.
      body: InterestPicker(
        state: widget.state,
        selected: _selected,
        counts: _counts,
        onChanged: (value) => setState(() => _selected = value),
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
}
