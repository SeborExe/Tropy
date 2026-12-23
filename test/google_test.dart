import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/screens/profile_screen.dart';

import 'fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppState> phone(FakeBackend backend) async {
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    final state = AppState(await Catalog.load(), await SharedPreferences.getInstance(), backend);
    addTearDown(state.cloud.dispose);
    return state;
  }

  Future<bool> yes() async => true;
  Future<bool> no() async => false;

  test('Google zabezpiecza konto, a na nowym telefonie przywraca pseudonim i podróże', () async {
    final server = FakeServer();
    final first = FakeBackend(server)..picks = 'a@g';
    final a = await phone(first);
    final trip = a.createTrip(a.catalog.city('tokyo')!);
    a.togglePlan(trip, a.catalog.placesIn('tokyo').first);
    await a.cloud.saveNick('Seba');
    final id = a.cloud.account!.id;
    expect(await a.cloud.google(replace: no), isTrue);
    await a.cloud.syncAll();
    expect((a.cloud.account!.id, a.cloud.googleEmail, a.trips.single.uid), (id, 'a@g', trip.uid));

    final b = await phone(FakeBackend(server)..picks = 'a@g');
    expect(await b.cloud.google(replace: no), isTrue);
    await b.cloud.syncAll();
    expect(b.cloud.account!.nick, 'Seba');
    expect(b.trips.single.plan, trip.plan);
  });

  test('przejście na istniejące konto zabiera podróże i usuwa stare konto', () async {
    final server = FakeServer();
    final old = await phone(FakeBackend(server)..picks = 'a@g');
    old.touch(old.createTrip(old.catalog.city('paris')!));
    await old.cloud.google(replace: no);
    expect(old.cloud.account, isNull); // trzeba jeszcze wybrać pseudonim
    await old.cloud.saveNick('Seba');
    await old.cloud.syncAll();

    final backend = FakeBackend(server)..picks = 'a@g';
    final state = await phone(backend);
    final trip = state.createTrip(state.catalog.city('tokyo')!);
    state.touch(trip);
    await state.cloud.saveNick('Tymczasowy');
    await state.cloud.syncAll();
    final temporary = backend.userId!;

    expect(await state.cloud.google(replace: no), isFalse);
    expect((state.cloud.account!.nick, backend.userId), ('Tymczasowy', temporary));

    expect(await state.cloud.google(replace: yes), isTrue);
    await state.cloud.syncAll();
    expect(state.cloud.account!.nick, 'Seba');
    expect({for (final t in state.trips) t.cityId}, {'tokyo', 'paris'});
    expect(server.trips[backend.userId], hasLength(2));
    expect(server.nicks.containsKey(temporary), isFalse);
  });

  test('wylogowanie zostawia podróże na koncie, nie w telefonie', () async {
    final state = await phone(FakeBackend()..picks = 'a@g');
    state.touch(state.createTrip(state.catalog.city('tokyo')!));
    await state.cloud.saveNick('Seba');
    await state.cloud.google(replace: no);
    await state.cloud.signOut();
    expect(state.trips, isEmpty);
    expect(state.cloud.account, isNull);
    await state.cloud.google(replace: no);
    await state.cloud.syncAll();
    expect(state.trips, hasLength(1));
    expect(state.cloud.account!.nick, 'Seba');
  });

  testWidgets('nowe konto z Google prosi o pseudonim i zasady', (tester) async {
    late AppState state;
    final backend = FakeBackend();
    await tester.runAsync(() async => state = await phone(backend));
    await tester.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(listenable: state, builder: (_, _) => ProfileScreen(state: state)),
      ),
    );
    await tester.tap(find.text('Załóż konto lub zaloguj się'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kontynuuj z Google'));
    await tester.pumpAndSettle();
    expect(find.text('Nie zalogowano przez Google.'), findsOneWidget);

    backend.picks = 'seba@example.com';
    await tester.tap(find.text('Kontynuuj z Google'));
    await tester.pumpAndSettle();
    expect(find.text('Wybierz pseudonim'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Seba');
    await tester.ensureVisible(find.text('Akceptuję zasady'));
    await tester.tap(find.text('Akceptuję zasady'));
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Załóż konto'));
    await tester.tap(find.widgetWithText(FilledButton, 'Załóż konto'));
    await tester.pumpAndSettle();
    expect(find.text('Połączone z Google: seba@example.com'), findsOneWidget);
    expect(find.text('Wyloguj'), findsOneWidget);
    state.cloud.dispose();
  });
}
