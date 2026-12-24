import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../photo.dart';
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
    final trip = widget.trip;
    widget.state.setSubs(trip, _selected);
    // Pierwszy wybór zapamiętujemy jako profil. Potem zmienia się go na ekranie profilu.
    if (widget.state.interests.isEmpty) widget.state.setInterests(_selected);
    final navigator = Navigator.of(context);
    if (widget.isNew) {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => MapScreen(state: widget.state, trip: trip)),
      );
    } else {
      navigator.pop();
    }
  }

  Widget _banner(BuildContext context) {
    final lang = widget.state.lang;
    final city = widget.state.catalog.city(widget.trip.cityId)!;
    final cover = widget.state.catalog.covers[city.id];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 180,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CityPhoto(city.id, color: hexColor(city.color)),
              const PhotoShade(strong: true),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      city.name(lang),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    Text(city.tag(lang), style: const TextStyle(color: Colors.white, fontSize: 15)),
                    if (cover != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.state.s.photoBy(cover.by, cover.license),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
        header: widget.isNew ? _banner(context) : null,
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
