import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/screens/home_screen.dart';
import 'package:tropy/screens/interests_screen.dart';
import 'package:tropy/models.dart';
import 'package:tropy/route_planner.dart';
import 'package:tropy/screens/place_sheet.dart';
import 'package:tropy/screens/route_sheet.dart';
import 'package:tropy/route_builder.dart';

void main() {
  late AppState state;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    state = AppState(await Catalog.load(), await SharedPreferences.getInstance());
  });

  testWidgets('wybór miasta i zainteresowań', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen(state: state)));
    expect(find.text('Dokąd jedziesz?'), findsOneWidget);

    await tester.tap(find.text('Tokio'));
    await tester.pumpAndSettle();
    expect(find.text('Zaznacz coś, co lubisz'), findsOneWidget);

    await tester.tap(find.textContaining('Ramen').first);
    await tester.pump();
    expect(find.textContaining('Pokaż na mapie'), findsOneWidget);
  });

  testWidgets('przebudowanie aplikacji nie zakłada drugiej podróży', (tester) async {
    Widget app(ThemeData theme) => MaterialApp(theme: theme, home: HomeScreen(state: state));
    await tester.pumpWidget(app(ThemeData.light()));
    await tester.tap(find.text('Tokio'));
    await tester.pumpAndSettle();
    Trip shown() => tester.widget<InterestsScreen>(find.byType(InterestsScreen)).trip;
    final before = shown();

    await tester.pumpWidget(app(ThemeData.dark()));
    await tester.pumpAndSettle();
    expect(shown(), same(before));
  });

  testWidgets('dodanie miejsca do planu', (tester) async {
    final city = state.catalog.cities.first;
    final trip = state.createTrip(city);
    final place = state.catalog.placesIn(city.id).first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: state,
            builder: (_, _) => PlaceDetails(state: state, trip: trip, place: place),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Dodaj do planu'));
    await tester.pump();
    expect(trip.plan, {place.id});
    expect(find.text('W planie'), findsOneWidget);
  });

  testWidgets('okienko trasy zwraca wybrane ustawienia', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    RouteOptions? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showRouteSheet(
              context,
              state: state,
              city: state.catalog.cities.first,
              planned: 0,
              start: const StartPoint(lat: 35.68, lng: 139.76, name: 'Mój hotel'),
            ),
            child: const Text('start'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('4 h'));
    await tester.tap(find.text('4 h'));
    await tester.tap(find.text('Najpierw'));
    await tester.pump();
    final button = find.widgetWithIcon(FilledButton, Icons.route);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(result!.discover, isTrue);
    expect(result!.count, 5);
    expect(result!.minutes, 240);
    expect(result!.food, FoodWish.first);
    expect(result!.fromMe, isFalse);
    expect(result!.start!.name, 'Mój hotel');
  });
}
