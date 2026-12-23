import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';

/// Kategorie z podkategoriami do zaznaczania: w podróży i w profilu.
class InterestPicker extends StatelessWidget {
  const InterestPicker({super.key, required this.state, required this.selected, required this.onChanged, this.counts, this.header});

  final AppState state;
  final Set<String> selected;

  /// Dostaje nowy zestaw po każdej zmianie.
  final ValueChanged<Set<String>> onChanged;

  /// Liczba miejsc w mieście. Bez niej widać wszystkie podkategorie.
  final Map<String, int>? counts;
  final Widget? header;

  bool _shown(SubCategory sub) => counts?.containsKey(sub.id) ?? true;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    children: [
      ?header,
      for (final category in state.catalog.categories)
        if (category.subs.any(_shown)) _category(context, category),
    ],
  );

  Widget _category(BuildContext context, PlaceCategory category) {
    final s = state.s;
    final lang = state.lang;
    final color = hexColor(category.color);
    final subs = category.subs.where(_shown).toList();
    final ids = {for (final sub in subs) sub.id};
    final all = selected.containsAll(ids);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(categoryIcon(category.id), color: accent(category.color, Theme.of(context).brightness)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category.name(lang),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () => onChanged(all ? selected.difference(ids) : selected.union(ids)),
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
                  label: Text(counts == null ? sub.name(lang) : '${sub.name(lang)}  ${counts![sub.id]}'),
                  selected: selected.contains(sub.id),
                  selectedColor: color,
                  checkmarkColor: Colors.white,
                  labelStyle: selected.contains(sub.id) ? const TextStyle(color: Colors.white) : null,
                  onSelected: (on) => onChanged(on ? {...selected, sub.id} : ({...selected}..remove(sub.id))),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
