import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../maps_links.dart';
import '../models.dart';
import '../route_builder.dart';

/// Co wiadomo o drodze ulicami.
enum StreetStatus { loading, ready, failed }

/// Zakładka „Trasa”: podsumowanie i przystanki po kolei.
class RouteView extends StatelessWidget {
  const RouteView({
    super.key,
    required this.state,
    required this.trip,
    required this.busy,
    required this.streets,
    required this.onRetryStreets,
    required this.onCredit,
    required this.onPlan,
    required this.onAnother,
    required this.onOpen,
    required this.onMaps,
    this.me,
    required this.onAddAll,
  });

  final AppState state;
  final Trip trip;
  final bool busy;
  final StreetStatus streets;
  final VoidCallback onRetryStreets;
  final VoidCallback onCredit;
  final VoidCallback onPlan;
  final VoidCallback? onAnother;
  final ValueChanged<Place> onOpen;

  /// Otwiera przygotowany adres Map Google.
  final ValueChanged<Uri> onMaps;

  /// Bieżąca lokalizacja, jeśli jest znana.
  final ({double lat, double lng})? me;
  final VoidCallback onAddAll;

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final text = Theme.of(context).textTheme;
    final route = trip.route;
    if (busy) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (route == null || route.stops.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.routeEmpty, style: text.bodyLarge),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onPlan, icon: const Icon(Icons.route), label: Text(s.planRoute)),
          ],
        ),
      );
    }
    // Trasa ułożona z miejsc jednego dnia dostaje jego nazwę.
    final days = {for (final id in route.stops) trip.dayFor(id)};
    final day = days.length == 1 ? days.first : null;
    final date = day == null ? null : trip.dateOf(day);
    final now = DateTime.now();
    // Czas w telefonie zgadza się z czasem w mieście tylko wtedy, gdy użytkownik tam jest,
    // a obecna godzina nic nie mówi o trasie na inny dzień.
    final today = date == null || (date.year == now.year && date.month == now.month && date.day == now.day);
    final steps = RouteBuilder(state, trip).steps(route, now: route.fromMe && today ? now : null);
    final left = [
      for (final step in steps)
        if (!trip.visited.contains(step.place.id)) step,
    ];
    final last = steps.where((step) => trip.visited.contains(step.place.id)).lastOrNull?.place;
    final minutes = steps.fold(0.0, (sum, step) => sum + step.leg.minutes + step.minutes);
    final meters = steps.fold(0.0, (sum, step) => sum + step.leg.meters);
    final city = state.catalog.city(trip.cityId)!;
    final missing = route.discovered && !trip.plan.containsAll(route.stops);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (day != null)
                Text(
                  [s.day(day), if (date != null) s.shortDate(date)].join(' · '),
                  style: text.titleLarge,
                ),
              Text(
                '${s.places(steps.length)} · ${s.visit((minutes / 5).round() * 5)} · ${s.distance(meters)}',
                style: text.titleMedium,
              ),
              Text('${s.startFrom}: ${route.fromMe ? s.startMe : route.startName ?? s.startChosen}', style: text.bodySmall),
              const SizedBox(height: 10),
              if (left.isEmpty)
                Text(s.routeDone, style: text.titleMedium)
              else ...[
                if (left.length > 1) ...[
                  FilledButton.icon(
                    onPressed: () => onMaps(mapsWhole(route, left, city, me: me, last: last)),
                    icon: const Icon(Icons.map_outlined),
                    label: Text(s.wholeRoute(mapsStops, all: left.length <= mapsStops)),
                  ),
                  if (left.any((step) => !step.leg.walking))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(s.wholeRouteHint, style: text.bodySmall),
                    ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: () => onMaps(mapsNext(route, left.first, city)),
                  icon: const Icon(Icons.navigation_outlined),
                  label: Text(
                    s.nextStop(left.first.place.name(state.lang)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              Wrap(
                children: [
                  TextButton.icon(onPressed: onPlan, icon: const Icon(Icons.tune), label: Text(s.change)),
                  if (route.discovered)
                    TextButton.icon(
                      onPressed: onAnother,
                      icon: const Icon(Icons.casino_outlined),
                      label: Text(s.another),
                    ),
                  if (missing)
                    TextButton.icon(
                      onPressed: onAddAll,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: Text(s.addAll),
                    ),
                ],
              ),
            ],
          ),
        ),
        for (var i = 0; i < steps.length; i++) _stop(context, route, steps, i),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(switch (streets) {
                StreetStatus.loading => s.streetsLoading,
                StreetStatus.ready => s.streetsReady,
                StreetStatus.failed => s.streetsFailed,
              }, style: text.bodySmall),
              if (streets == StreetStatus.failed)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(onPressed: onRetryStreets, child: Text(s.retry)),
                ),
              if (streets == StreetStatus.ready)
                InkWell(
                  onTap: onCredit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      s.routingCredit,
                      style: text.bodySmall?.copyWith(decoration: TextDecoration.underline),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stop(BuildContext context, TripRoute route, List<RouteStep> steps, int i) {
    final step = steps[i];
    final s = state.s;
    final scheme = Theme.of(context).colorScheme;
    final visited = trip.visited.contains(step.place.id);
    final time = s.duration(step.leg.minutes.ceil());
    final distance = s.distance(step.leg.meters);
    return Column(
      children: [
        InkWell(
          onTap: () => onMaps(mapsLeg(route, steps, i, state.catalog.city(trip.cityId)!)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(35, 0, 20, 0),
            child: Row(
              children: [
                // Pionowa kreska łączy kolejne przystanki.
                Container(width: 2, height: 44, color: scheme.outlineVariant),
                const SizedBox(width: 22),
                Icon(
                  step.leg.walking ? Icons.directions_walk : Icons.directions_transit,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step.leg.walking ? s.walk(time, distance) : s.transit(time, distance),
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                ),
                Icon(Icons.open_in_new, size: 18, color: scheme.onSurfaceVariant, semanticLabel: s.openLeg),
              ],
            ),
          ),
        ),
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
          leading: CircleAvatar(
            backgroundColor: hexColor(visited ? visitedColor : state.catalog.categoryOf(step.sub).color),
            foregroundColor: Colors.white,
            child: visited
                ? const Icon(Icons.check, size: 20)
                : Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          title: Text(
            step.place.name(state.lang),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            [
              step.sub.name(state.lang),
              s.visit(step.minutes),
              if (step.maybeClosed) s.maybeClosed,
            ].join(' · '),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: visited ? s.visited : s.beenHere,
                icon: Icon(visited ? Icons.check_circle : Icons.check_circle_outline),
                onPressed: () => state.toggleVisited(trip, step.place),
              ),
              IconButton(
                tooltip: s.remove,
                icon: const Icon(Icons.close),
                onPressed: () => state.setRoute(trip, route.without(step.place.id)),
              ),
            ],
          ),
          onTap: () => onOpen(step.place),
        ),
      ],
    );
  }
}
