import 'package:material_ui/material_ui.dart';

import '../collections.dart';
import '../look.dart';
import '../strings.dart';

/// Kolekcje miasta w poziomym pasku nad listą miejsc.
class CollectionsStrip extends StatelessWidget {
  const CollectionsStrip({
    super.key,
    required this.collections,
    required this.visited,
    required this.s,
    required this.onOpen,
  });

  final List<PlaceCollection> collections;
  final Set<String> visited;
  final Strings s;
  final ValueChanged<PlaceCollection> onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
          child: Text(s.collections, style: text.titleMedium),
        ),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(92),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: collections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final c = collections[i];
              final found = c.found(visited);
              return SizedBox(
                width: 216,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onOpen(c),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(c.icon, size: 20, color: scheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  c.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            s.foundOf(found, c.places.length),
                            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          CollectionBar(found: found, all: c.places.length),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// Zielony pasek postępu kolekcji.
class CollectionBar extends StatelessWidget {
  const CollectionBar({super.key, required this.found, required this.all});

  final int found;
  final int all;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      value: all == 0 ? 0 : found / all,
      minHeight: 5,
      color: accent(visitedColor, Theme.of(context).brightness),
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
    ),
  );
}

/// Nagłówek otwartej kolekcji.
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    super.key,
    required this.collection,
    required this.visited,
    required this.s,
    required this.onClose,
  });

  final PlaceCollection collection;
  final Set<String> visited;
  final Strings s;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final found = collection.found(visited);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(collection.icon, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(collection.title, style: text.titleLarge)),
              Text(s.foundOf(found, collection.places.length), style: text.titleSmall),
              IconButton(tooltip: s.closeCollection, icon: const Icon(Icons.close), onPressed: onClose),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: CollectionBar(found: found, all: collection.places.length),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(collection.hint, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}
