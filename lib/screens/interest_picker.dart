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
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
    final theme = Theme.of(context);
    final subs = category.subs.where(_shown).toList();
    final ids = {for (final sub in subs) sub.id};
    final all = selected.containsAll(ids);
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tint(category.color, theme.brightness),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(categoryIcon(category.id), size: 20, color: accent(category.color, theme.brightness)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  category.name(lang),
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 17),
                ),
              ),
              TextButton(
                onPressed: () => onChanged(all ? selected.difference(ids) : selected.union(ids)),
                child: Text(all ? s.clear : s.selectAll),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              for (final sub in subs)
                FilterChip(
                  label: Text.rich(
                    TextSpan(
                      text: sub.name(lang),
                      children: [
                        if (counts != null)
                          TextSpan(
                            text: '  ${counts![sub.id]}',
                            style: TextStyle(
                              color: selected.contains(sub.id) ? const Color(0xCCFFFFFF) : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  selected: selected.contains(sub.id),
                  selectedColor: color,
                  side: selected.contains(sub.id) ? BorderSide(color: color) : null,
                  checkmarkColor: Colors.white,
                  labelStyle: selected.contains(sub.id) ? const TextStyle(color: Colors.white, fontWeight: FontWeight.w600) : null,
                  onSelected: (on) => onChanged(on ? {...selected, sub.id} : ({...selected}..remove(sub.id))),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
