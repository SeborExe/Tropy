import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../photo.dart';
import 'account.dart';
import 'interests_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'share.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  bool _opening = false;

  AppState get _state => widget.state;

  /// Dane miasta wczytują się dopiero przy wejściu, żeby aplikacja szybko startowała.
  Future<void> _go(String cityId, Widget Function() screen) async {
    if (_opening) return;
    _opening = true;
    try {
      if (!_state.catalog.isOpen(cityId)) {
        await _state.catalog.open(cityId);
        if (!mounted) return;
      }
      FocusScope.of(context).unfocus();
      // Ekran powstaje raz: [builder] bywa wywoływany ponownie, np. po zmianie motywu,
      // a wtedy zakładałby kolejną podróż.
      final page = screen();
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    } on Object catch (e) {
      debugPrint('Dane miasta: $e');
      if (mounted) say(context, _state.s.dataFailed);
    } finally {
      _opening = false;
    }
  }

  void _openTrip(Trip trip) => _go(trip.cityId, () => MapScreen(state: _state, trip: trip));

  void _newTrip(City city) => _go(city.id, () {
    final trip = _state.createTrip(city);
    return InterestsScreen(state: _state, trip: trip, isNew: true);
  });

  Future<void> _join() async {
    if (!await ensureAccount(context, _state) || !mounted) return;
    final trip = await showJoinDialog(context, _state);
    if (trip != null && mounted) _openTrip(trip);
  }

  Future<void> _delete(Trip trip) async {
    final s = _state.s;
    if (trip.members.length > 1) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(s.leaveShared),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(s.cancel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(s.leave)),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    final index = _state.trips.indexOf(trip);
    _state.deleteTrip(trip);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.tripDeleted),
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: s.undo, onPressed: () => _state.restoreTrip(trip, index)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _state,
    builder: (context, _) {
      final s = _state.s;
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final trips = _state.trips;
      final cities = _state.catalog.cities.where((c) => c.matches(_query)).toList();
      final account = _state.cloud.account;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_on, color: brand, size: 26),
              SizedBox(width: 6),
              Text('Tropy', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.7)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: s.profile,
              icon: CircleAvatar(
                radius: 18,
                backgroundColor: scheme.surfaceContainerHigh,
                foregroundColor: scheme.onSurface,
                child: account == null
                    ? const Icon(Icons.person_outline, size: 21)
                    : Text(
                        account.nick.characters.first.toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ProfileScreen(state: _state)),
              ),
            ),
            const SizedBox(width: 10),
          ],
        ),
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            // Kto ma już podróże, najczęściej do nich wraca, więc są pierwsze.
            if (trips.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                sliver: SliverList.list(
                  children: [
                    Text(s.myTrips, style: text.headlineMedium),
                    const SizedBox(height: 14),
                    _BigTrip(
                      key: ValueKey(trips.first.uid),
                      state: _state,
                      trip: trips.first,
                      onTap: () => _openTrip(trips.first),
                      onDelete: () => _delete(trips.first),
                    ),
                    for (final trip in trips.skip(1))
                      _SmallTrip(
                        key: ValueKey(trip.uid),
                        state: _state,
                        trip: trip,
                        onTap: () => _openTrip(trip),
                        onDelete: () => _delete(trip),
                      ),
                  ],
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, trips.isEmpty ? 8 : 0, 20, 0),
              sliver: SliverList.list(
                children: [
                  Text(s.where, style: text.headlineMedium),
                  if (trips.isEmpty) ...[
                    const SizedBox(height: 6),
                    Text(s.intro, style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: s.searchCity,
                      prefixIcon: const Icon(Icons.search),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  if (_state.cloud.enabled)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                        icon: const Icon(Icons.group_add_outlined, size: 20),
                        label: Text(s.haveCode),
                        onPressed: _join,
                      ),
                    )
                  else
                    const SizedBox(height: 16),
                  if (cities.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(s.noCity, style: text.bodyLarge),
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + MediaQuery.paddingOf(context).bottom),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  mainAxisExtent: 206,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                ),
                itemCount: cities.length,
                itemBuilder: (_, i) => _CityCard(
                  key: ValueKey(cities[i].id),
                  state: _state,
                  city: cities[i],
                  onTap: () => _newTrip(cities[i]),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Zdjęcie z przyciemnionym dołem i reakcją na dotyk.
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.city, required this.onTap, required this.child});

  final City city;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Stack(
      fit: StackFit.expand,
      children: [
        CityPhoto(city.id, color: hexColor(city.color)),
        const PhotoShade(),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: child,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CityCard extends StatelessWidget {
  const _CityCard({super.key, required this.state, required this.city, required this.onTap});

  final AppState state;
  final City city;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _PhotoCard(
    city: city,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            city.name(state.lang),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
          ),
          const SizedBox(height: 2),
          Text(
            city.country(state.lang),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          Text(
            state.s.places(state.catalog.countOf(city.id)),
            style: const TextStyle(fontSize: 13, color: Color(0xDDFFFFFF)),
          ),
        ],
      ),
    ),
  );
}

/// Ostatnia podróż, na całą szerokość.
class _BigTrip extends StatelessWidget {
  const _BigTrip({
    super.key,
    required this.state,
    required this.trip,
    required this.onTap,
    required this.onDelete,
  });

  final AppState state;
  final Trip trip;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final city = state.catalog.city(trip.cityId)!;
    return SizedBox(
      height: 196,
      child: _PhotoCard(
        city: city,
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: 4,
              top: 4,
              child: _TripMenu(state: state, onDelete: onDelete, color: Colors.white),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    trip.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _summary(state, trip),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  if (state.planOf(trip) case final plan when plan.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: plan.where(trip.visited.contains).length / plan.length,
                      color: Colors.white,
                      backgroundColor: const Color(0x59FFFFFF),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallTrip extends StatelessWidget {
  const _SmallTrip({
    super.key,
    required this.state,
    required this.trip,
    required this.onTap,
    required this.onDelete,
  });

  final AppState state;
  final Trip trip;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final city = state.catalog.city(trip.cityId)!;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Row(
            children: [
              SizedBox(width: 76, height: 76, child: CityPhoto(city.id, color: hexColor(city.color))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      _summary(state, trip),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              _TripMenu(state: state, onDelete: onDelete),
            ],
          ),
        ),
      ),
    );
  }
}

String _summary(AppState state, Trip trip) => [
  if (trip.dateOf(1) case final DateTime first when trip.dayCount > 0)
    state.s.dateRange(first, trip.dateOf(trip.dayCount)!),
  if (state.planOf(trip) case final plan when plan.isNotEmpty)
    state.s.visitedOf(plan.where(trip.visited.contains).length, plan.length)
  else if (trip.route case final route? when route.stops.isNotEmpty)
    '${state.s.route}: ${state.s.places(route.stops.length)}'
  else
    state.s.noPlanYet,
  if (trip.members.length > 1) trip.members.join(', '),
].join(' · ');

class _TripMenu extends StatelessWidget {
  const _TripMenu({required this.state, required this.onDelete, this.color});

  final AppState state;
  final VoidCallback onDelete;
  final Color? color;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: state.s.more,
    icon: Icon(Icons.more_vert, color: color),
    // Na zdjęciu przycisk potrzebuje własnego tła.
    style: color == null ? null : IconButton.styleFrom(backgroundColor: const Color(0x59000000)),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(value: onDelete, child: Text(state.s.delete)),
    ],
  );
}
