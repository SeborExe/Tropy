import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import 'account.dart';
import 'interests_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'share.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  Future<void> _join(BuildContext context) async {
    if (!await ensureAccount(context, state) || !context.mounted) return;
    final trip = await showJoinDialog(context, state);
    if (trip == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MapScreen(state: state, trip: trip)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final s = state.s;
      final text = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Tropy'),
          actions: [
            IconButton(
              tooltip: s.profile,
              icon: const Icon(Icons.person_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ProfileScreen(state: state)),
              ),
            ),
            TextButton(onPressed: state.toggleLang, child: Text(state.lang == 'pl' ? 'EN' : 'PL')),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            // Kto ma już podróże, najczęściej do nich wraca, więc są pierwsze.
            if (state.trips.isNotEmpty) ...[
              Text(s.myTrips, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              for (final trip in state.trips) _TripTile(key: ValueKey(trip.id), state: state, trip: trip),
              const SizedBox(height: 24),
            ],
            Text(s.where, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(s.intro, style: text.bodyLarge),
            if (state.cloud.enabled)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(Icons.group_add_outlined),
                  label: Text(s.haveCode),
                  onPressed: () => _join(context),
                ),
              )
            else
              const SizedBox(height: 20),
            for (final city in state.catalog.cities) _CityCard(state: state, city: city),
            const SizedBox(height: 28),
            Text(s.credits, style: text.bodySmall),
          ],
        ),
      );
    },
  );
}

class _CityCard extends StatelessWidget {
  const _CityCard({required this.state, required this.city});

  final AppState state;
  final City city;

  @override
  Widget build(BuildContext context) {
    final lang = state.lang;
    return Card(
      color: hexColor(city.color),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InterestsScreen(state: state, trip: state.createTrip(city), isNew: true),
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: 12,
              top: 0,
              child: ExcludeSemantics(
                child: Text(
                  city.native,
                  style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: Color(0x33FFFFFF)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 28, 18, 18),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(city.country(lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(city.name(lang), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(city.tag(lang)),
                      const SizedBox(height: 10),
                      Text(
                        state.s.places(state.catalog.placesIn(city.id).length),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripTile extends StatelessWidget {
  const _TripTile({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  Future<void> _delete(BuildContext context) async {
    if (trip.members.length > 1) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(state.s.leaveShared),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(state.s.cancel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(state.s.leave)),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
    }
    final index = state.trips.indexOf(trip);
    final messenger = ScaffoldMessenger.of(context);
    state.deleteTrip(trip);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(state.s.tripDeleted),
          action: SnackBarAction(label: state.s.undo, onPressed: () => state.restoreTrip(trip, index)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final city = state.catalog.city(trip.cityId)!;
    final all = trip.plan.length;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        leading: CircleAvatar(
          backgroundColor: hexColor(city.color),
          foregroundColor: Colors.white,
          child: Text(city.native.characters.first),
        ),
        title: Text(trip.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(state.s.visitedOf(trip.visited.length, all)),
            if (trip.members.length > 1) Text(state.s.members(trip.members)),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: all == 0 ? 0 : trip.visited.length / all,
              color: hexColor(city.color),
            ),
          ],
        ),
        trailing: IconButton(
          tooltip: state.s.delete,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _delete(context),
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => MapScreen(state: state, trip: trip)),
        ),
      ),
    );
  }
}
