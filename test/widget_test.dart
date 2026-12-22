import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/screens/home_screen.dart';
import 'package:tropy/screens/place_sheet.dart';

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
}
