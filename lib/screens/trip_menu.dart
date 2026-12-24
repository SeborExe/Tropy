import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';

/// Zakładka „Podróż”: wszystkie ustawienia z nazwami i krótkim stanem.
class TripMenu extends StatelessWidget {
  const TripMenu({
    super.key,
    required this.state,
    required this.trip,
    required this.onFriends,
    required this.onOffline,
    required this.onInterests,
    required this.onDays,
    required this.onRename,
  });

  final AppState state;
  final Trip trip;
  final VoidCallback onFriends;
  final VoidCallback onOffline;
  final VoidCallback onInterests;
  final VoidCallback onDays;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state.offline,
    builder: (context, _) {
      final s = state.s;
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final offline = state.offline;
      final saved = offline[trip.cityId] != null;
      final city = state.catalog.city(trip.cityId)!;
      final subs = [
        for (final c in state.catalog.categories)
          for (final sub in c.subs)
            if (trip.subs.contains(sub.id)) sub.name(state.lang),
      ];
      final first = trip.firstDay;
      Widget row(IconData icon, String title, String subtitle, VoidCallback onTap, {Color? color, Widget? trailing}) =>
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 8, 14, 8),
            leading: Icon(icon, color: color ?? scheme.primary, size: 26),
            title: Text(title, style: text.titleMedium),
            subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: trailing ?? const Icon(Icons.chevron_right),
            onTap: onTap,
          );
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (state.cloud.enabled) ...[
                  row(
                    Icons.group_outlined,
                    s.friends,
                    trip.members.length > 1 ? trip.members.join(', ') : s.friendsHint,
                    onFriends,
                  ),
                  const Divider(height: 1),
                ],
                row(
                  saved ? Icons.offline_pin : Icons.download_for_offline_outlined,
                  s.offline,
                  offline.busy == trip.cityId
                      ? s.downloading((offline.progress * 100).floor())
                      : saved
                      ? s.offlineSaved(city.name(state.lang))
                      : s.offlineHint(city.name(state.lang), city.megabytes),
                  onOffline,
                  color: saved ? accent(visitedColor, Theme.of(context).brightness) : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                row(
                  Icons.favorite_outline,
                  s.editInterests,
                  subs.isEmpty ? s.noInterests : subs.join(', '),
                  onInterests,
                ),
                const Divider(height: 1),
                row(
                  Icons.calendar_month_outlined,
                  s.tripDays,
                  trip.dayCount == 0
                      ? s.noDaysYet
                      : [s.days(trip.dayCount), if (first != null) s.longDate(first)].join(' · '),
                  onDays,
                ),
                const Divider(height: 1),
                row(Icons.edit_outlined, s.tripName, trip.name, onRename),
              ],
            ),
          ),
        ],
      );
    },
  );
}
