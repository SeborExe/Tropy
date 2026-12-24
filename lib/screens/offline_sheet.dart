import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';

Future<void> showOfflineSheet(BuildContext context, {required AppState state, required City city}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => OfflineSheet(state: state, city: city),
    );

/// Przycisk na pasku mapy: czy miasto jest w telefonie, a w trakcie pobierania postęp.
class OfflineButton extends StatelessWidget {
  const OfflineButton({super.key, required this.state, required this.city});

  final AppState state;
  final City city;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state.offline,
    builder: (context, _) => IconButton(
      tooltip: state.s.offline,
      icon: state.offline.busy == city.id
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5, value: state.offline.progress),
            )
          : state.offline[city.id] != null
          ? Icon(Icons.offline_pin, color: accent(visitedColor, Theme.of(context).brightness))
          : const Icon(Icons.download_for_offline_outlined),
      onPressed: () => showOfflineSheet(context, state: state, city: city),
    ),
  );
}

/// Pobieranie miasta na wyjazd bez internetu.
class OfflineSheet extends StatelessWidget {
  const OfflineSheet({super.key, required this.state, required this.city});

  final AppState state;
  final City city;

  void _save() => unawaited(state.offline.save(city, state.photosFor(city.id)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state.offline,
    builder: (context, _) {
      final s = state.s;
      final offline = state.offline;
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
      final saved = offline[city.id];
      final working = offline.busy == city.id;
      final green = accent(visitedColor, Theme.of(context).brightness);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.offline, style: text.headlineSmall),
            const SizedBox(height: 6),
            Text(s.offlineHow(city.name(state.lang)), style: text.bodyLarge),
            const SizedBox(height: 16),
            for (final line in s.offlineWorks.split('\n'))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle, size: 20, color: green),
                    const SizedBox(width: 12),
                    Expanded(child: Text(line, style: text.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(s.offlineNeeds, style: muted),
            const SizedBox(height: 20),
            if (working) ...[
              Text(s.downloading((offline.progress * 100).floor()), style: text.titleMedium),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: offline.progress, minHeight: 6),
              const SizedBox(height: 10),
              Text(s.downloadKeepOpen, style: muted),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: offline.cancel, child: Text(s.cancel)),
            ] else ...[
              if (offline.failed == city.id) ...[
                Text(s.downloadFailed, style: text.bodyMedium?.copyWith(color: scheme.error)),
                const SizedBox(height: 12),
              ],
              if (saved == null)
                FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: Text(s.downloadSize(city.megabytes)),
                  // Naraz pobiera się jedno miasto.
                  onPressed: offline.busy == null ? _save : null,
                )
              else ...[
                Text(s.savedOn(saved.at, (saved.bytes / 1000000).ceil()), style: text.titleMedium),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: Text(s.refreshCity),
                  onPressed: offline.busy == null ? _save : null,
                ),
                const SizedBox(height: 4),
                TextButton(onPressed: () => offline.remove(city.id), child: Text(s.removeCity)),
              ],
            ],
          ],
        ),
      );
    },
  );
}
