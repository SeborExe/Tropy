import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/collections.dart';
import 'package:tropy/models.dart';

void main() {
  late AppState state;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    state = AppState(await Catalog.load(), await SharedPreferences.getInstance());
  });

  test('każde miasto ma kilka kolekcji', () {
    for (final city in state.catalog.cities) {
      final all = collectionsOf(state.catalog, city.id, state.s);
      expect(all.length, greaterThanOrEqualTo(3), reason: city.id);
      for (final c in all) {
        expect(c.places, isNotEmpty);
      }
    }
  });

  test('krasnale są tylko we Wrocławiu i liczą się w kolekcji, a nie w planie', () {
    final wroclaw = state.catalog.city('wroclaw')!;
    final dwarfs = collectionsOf(state.catalog, 'wroclaw', state.s).first;
    expect(dwarfs.id, dwarfSub);
    expect(dwarfs.places.length, greaterThan(500));
    for (final city in state.catalog.cities) {
      if (city.id == 'wroclaw') continue;
      expect(collectionsOf(state.catalog, city.id, state.s).any((c) => c.id == dwarfSub), isFalse, reason: city.id);
    }

    final trip = state.createTrip(wroclaw);
    final [first, second, ...] = dwarfs.places;
    state
      ..togglePlan(trip, second)
      ..toggleFound(trip, first);
    expect(dwarfs.found(state.visitedIn('wroclaw')), 1);
    expect(state.planOf(trip), [second.id]);

    // Znaleziony w jednej podróży jest znaleziony także w następnej.
    final next = state.createTrip(wroclaw);
    state.setSubs(next, {'museum'});
    expect(dwarfs.found(state.visitedIn('wroclaw')), 1);
    state.toggleFound(next, first);
    expect(dwarfs.found(state.visitedIn('wroclaw')), 0);
    expect(trip.plan, {second.id});
    expect(next.visited, isEmpty);
  });

  test('zdjęcia na wyjazd obejmują polecane miejsca i plan', () {
    final city = state.catalog.city('warsaw')!;
    final trip = state.createTrip(city);
    final before = state.photosFor('warsaw');
    expect(before, isNotEmpty);
    final extra = state.catalog.placesIn('warsaw').firstWhere((p) => !p.curated && p.photo != null);
    state.togglePlan(trip, extra);
    expect(state.photosFor('warsaw'), containsAll([extra.photo!.path, extra.photo!.small, ...before]));
  });
}
