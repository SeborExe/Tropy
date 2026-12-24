import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/arranger.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/models.dart';
import 'package:tropy/screens/vote_screen.dart';
import 'package:tropy/voting.dart';

import 'fake_backend.dart';

const _anna = '00000000-0000-0000-0000-00000000000a';

void main() {
  late AppState state;
  late Trip trip;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    state = AppState(await Catalog.load(), await SharedPreferences.getInstance());
    trip = state.createTrip(state.catalog.city('madrid')!);
    state.setSubs(trip, {'museum', 'spanish', 'deck'});
  });

  group('talia', () {
    test('jest taka sama u wszystkich i na przemian z różnych kategorii', () {
      final other = Trip.fromDoc(trip.uid, jsonDecode(jsonEncode(trip.toDoc())) as Map<String, dynamic>);
      final deck = ballot(state.catalog, trip, state.votersOf(trip));
      expect(deck, hasLength(30));
      expect([for (final p in ballot(state.catalog, other, const [])) p.id], [for (final p in deck) p.id]);
      expect({for (final p in deck.take(3)) state.catalog.mainSub(p, trip.subs).categoryId}, hasLength(3));
      expect(deck.take(9).every((p) => p.curated), isTrue);
    });

    test('zaczyna się od planu i wyborów znajomych, bez odwiedzonych', () {
      final places = state.catalog.placesIn('madrid');
      final [planned, liked, refused, seen] = [for (final p in places) if (!p.curated) p].sublist(200, 204);
      state
        ..togglePlan(trip, planned)
        ..toggleVisited(trip, seen);
      trip.friends = [
        FriendVotes(id: _anna, nick: 'Anna', votes: {liked.id: Vote.must, refused.id: Vote.no, seen.id: Vote.must}),
      ];
      final deck = [for (final p in ballot(state.catalog, trip, state.votersOf(trip))) p.id];
      expect(deck.take(2), [planned.id, liked.id]);
      expect(deck, isNot(contains(seen.id)));
      expect(deck, hasLength(32));
    });

    test('głosowanie nie wydłuża talii', () {
      final deck = [for (final p in ballot(state.catalog, trip, state.votersOf(trip))) p.id];
      for (final id in deck) {
        state.vote(trip, id, Vote.want);
      }
      expect([for (final p in ballot(state.catalog, trip, state.votersOf(trip))) p.id], unorderedEquals(deck));
    });

    test('krasnale nie trafiają do głosowania', () {
      final wroclaw = state.createTrip(state.catalog.city('wroclaw')!);
      state.setSubs(wroclaw, {dwarfSub, 'museum'});
      final deck = ballot(state.catalog, wroclaw, const []);
      expect(deck, isNotEmpty);
      expect(deck.any((p) => p.subs.contains(dwarfSub)), isFalse);
    });
  });

  test('głosy trafiają do puli planu: chciane tak, niechciane nie, nic z planu nie ginie', () {
    final [planned, liked, disputed, refused, ...] = state.catalog.placesIn('madrid');
    state.addToPlan(trip, [planned.id, refused.id]);
    trip.friends = [
      FriendVotes(id: _anna, nick: 'Anna', votes: {liked.id: Vote.want, disputed.id: Vote.no, refused.id: Vote.no}),
    ];
    // Jedno „nie” nie zabiera nikomu jego „koniecznie”.
    state.vote(trip, disputed.id, Vote.must);
    final arranger = Arranger(state, trip);
    expect(arranger.pool(), {planned.id, liked.id, disputed.id, refused.id});
    expect([for (final p in [planned, liked, disputed, refused]) arranger.unwanted(p.id)], [false, false, false, true]);
    final fans = {for (final i in arranger.items(arranger.pool())) i.id: i.fans};
    expect(fans[liked.id], {1: Vote.want.weight});
    expect(fans[disputed.id], {0: Vote.must.weight});
  });

  group('głosy w podróży', () {
    test('przeżywają zapis i łączą się z serwerem według czasu', () {
      trip
        ..vote('n1', Vote.must)
        ..vote('n2', Vote.want)
        ..vote('n2', Vote.none);
      final copy = Trip.fromJson(jsonDecode(jsonEncode(trip.toJson())) as Map<String, dynamic>);
      expect((copy.voteOf('n1'), copy.voteOf('n2'), copy.votesDirty), (Vote.must, Vote.none, true));

      final old = trip.myVotes['n1']!.$2;
      trip.mergeVotes([
        {'id': 'ja', 'nick': 'Ja', 'votes': {'n1': [1, old - 5], 'n3': [2, 7]}},
        {'id': _anna, 'nick': 'Anna', 'votes': {'n1': [3, 1], 'n4': [0, 1]}},
      ], 'ja');
      expect((trip.voteOf('n1'), trip.voteOf('n3')), (Vote.must, Vote.want));
      expect(trip.friends.single.votes, {'n1': Vote.must, 'n4': Vote.none});
      final again = Trip.fromJson(jsonDecode(jsonEncode(trip.toJson())) as Map<String, dynamic>);
      expect(again.friends.single.votes, trip.friends.single.votes);
      again.detach();
      expect(again.friends, isEmpty);
      expect(again.votesDirty, isTrue);
    });

    test('wysyłają się na serwer, a starsza baza niczego nie psuje', () async {
      for (final knows in [true, false]) {
        SharedPreferences.setMockInitialValues({'lang': 'pl'});
        final backend = FakeBackend()..knowsVotes = knows;
        final phone = AppState(state.catalog, await SharedPreferences.getInstance(), backend);
        await phone.cloud.saveNick('Anna');
        final t = phone.createTrip(state.catalog.city('madrid')!);
        phone.vote(t, 'c:m5', Vote.must);
        await phone.cloud.syncTrip(t);
        expect(t.synced, isTrue);
        expect(t.votesDirty, !knows);
        expect(t.voteOf('c:m5'), Vote.must);
        if (knows) expect(backend.server.votes[t.uid]![backend.userId]!['c:m5']!.first, 3);
        phone.cloud.dispose();
      }
    });

    test('zmiana planu z cofnięciem oddaje dni', () {
      final [a, b, c, ...] = state.catalog.placesIn('madrid');
      state
        ..addToPlan(trip, [a.id, b.id], day: 1)
        ..setDays(trip, 2, null);
      final before = {for (final id in trip.plan) id: trip.dayOf[id]};
      state.setPlan(trip, {b.id, c.id});
      expect(trip.plan, {b.id, c.id});
      state.setPlan(trip, before.keys.toSet(), dayOf: before);
      expect(trip.plan, {a.id, b.id});
      expect((trip.dayFor(a.id), trip.dayFor(b.id)), (1, 1));
    });
  });

  testWidgets('głosowanie kartami, wyniki i plan', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final deck = ballot(state.catalog, trip, const []);
    trip.friends = [
      FriendVotes(id: _anna, nick: 'Anna', votes: {deck[1].id: Vote.must, deck[4].id: Vote.want}),
    ];
    final cards = ballot(state.catalog, trip, state.votersOf(trip));
    var arranged = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VoteView(state: state, trip: trip, onArrange: () => arranged++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Twoje głosy: 0 z ${cards.length}'), findsOneWidget);

    await tester.tap(find.byTooltip('Koniecznie'));
    await tester.pumpAndSettle();
    expect(trip.voteOf(cards[0].id), Vote.must);
    await tester.fling(find.byKey(ValueKey(cards[1].id)), const Offset(400, 0), 2000);
    await tester.pumpAndSettle();
    expect(trip.voteOf(cards[1].id), Vote.want);
    await tester.fling(find.byKey(ValueKey(cards[2].id)), const Offset(-400, 0), 2000);
    await tester.pumpAndSettle();
    expect(trip.voteOf(cards[2].id), Vote.no);
    await tester.tap(find.byTooltip('Cofnij głos'));
    await tester.pumpAndSettle();
    expect(trip.voteOf(cards[2].id), Vote.none);
    expect(find.text('Twoje głosy: 2 z ${cards.length}'), findsOneWidget);

    await tester.tap(find.text('Wyniki'));
    await tester.pumpAndSettle();
    expect(find.text('Anna'), findsOneWidget);
    expect(find.byType(VoteMarks), findsNWidgets(2));
    await tester.tap(find.text('Ułóż plan'));
    expect(arranged, 1);
    expect(tester.takeException(), isNull);
  });
}
