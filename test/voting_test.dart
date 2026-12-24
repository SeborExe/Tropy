import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/day_planner.dart';
import 'package:tropy/models.dart';
import 'package:tropy/opening_hours.dart';
import 'package:tropy/screens/vote_plan_sheet.dart';
import 'package:tropy/screens/vote_screen.dart';
import 'package:tropy/voting.dart';

import 'fake_backend.dart';

const _anna = '00000000-0000-0000-0000-00000000000a';

Candidate _place(String id, List<Vote> votes, {int minutes = 60, bool food = false, bool fixed = false, String? hours}) =>
    Candidate(id: id, minutes: minutes, votes: votes, isFood: food, fixed: fixed, hours: OpeningHours.parse(hours));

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

    test('krasnale nie trafiają do głosowania', () {
      final wroclaw = state.createTrip(state.catalog.city('wroclaw')!);
      state.setSubs(wroclaw, {dwarfSub, 'museum'});
      final deck = ballot(state.catalog, wroclaw, const []);
      expect(deck, isNotEmpty);
      expect(deck.any((p) => p.subs.contains(dwarfSub)), isFalse);
    });
  });

  group('wybór miejsc', () {
    test('każdy dostaje coś dla siebie, nawet gdy jedna osoba wybrała prawie wszystko', () {
      final chosen = choosePlaces([
        for (var i = 0; i < 20; i++) _place('a$i', [Vote.must, Vote.none, Vote.none]),
        for (var i = 0; i < 3; i++) _place('b$i', [Vote.none, Vote.want, Vote.none]),
        for (var i = 0; i < 3; i++) _place('c$i', [Vote.none, Vote.none, Vote.want]),
      ], days: 1, dayMinutes: 480);
      expect(chosen, hasLength(6));
      for (final who in ['a', 'b', 'c']) {
        expect(chosen.where((id) => id.startsWith(who)).length, greaterThanOrEqualTo(2), reason: who);
      }
    });

    test('wspólne życzenia są pierwsze, a niechciane miejsca odpadają', () {
      final chosen = choosePlaces([
        _place('sam', [Vote.want, Vote.none]),
        _place('razem', [Vote.want, Vote.want]),
        _place('spór', [Vote.want, Vote.no]),
        _place('nikt', [Vote.no, Vote.none]),
      ], days: 1, dayMinutes: 80);
      expect(chosen, {'razem'});
      final disputed = choosePlaces([
        _place('a', [Vote.want, Vote.no, Vote.no]),
        _place('b', [Vote.must, Vote.no, Vote.none]),
      ], days: 5, dayMinutes: 600);
      expect(disputed, {'b'});
    });

    test('jedno „nie” nie zabiera nikomu jego „koniecznie”, jeśli jest czas', () {
      final all = [
        for (var i = 0; i < 6; i++) _place('wspólne$i', [Vote.want, Vote.want]),
        _place('stadion', [Vote.no, Vote.must]),
      ];
      expect(choosePlaces(all, days: 2, dayMinutes: 420), contains('stadion'));
      expect(choosePlaces(all, days: 1, dayMinutes: 80), isNot(contains('stadion')));
      expect(fullness([60, 60], days: 1, dayMinutes: 320), 0.5);
    });

    test('pilnuje czasu, posiłków, zamkniętych dni i zostawia stałe miejsca', () {
      final random = Random(1);
      for (var round = 0; round < 50; round++) {
        final all = [
          for (var i = 0; i < 30; i++)
            _place('$i', [
              for (var v = 0; v < 3; v++) Vote.values[random.nextInt(4)],
            ], minutes: 20 + random.nextInt(120), food: random.nextInt(3) == 0),
        ];
        final days = 1 + random.nextInt(4);
        final chosen = choosePlaces(all, days: days, dayMinutes: 420);
        final picked = all.where((c) => chosen.contains(c.id));
        expect(picked.fold(0, (sum, c) => sum + c.minutes + 20), lessThanOrEqualTo(days * 420));
        expect(picked.where((c) => c.isFood).length, lessThanOrEqualTo(days * 2));
        expect(picked.every((c) => c.votes.any((v) => v.weight > 0)), isTrue);
      }
      // 24 grudnia 2026 to czwartek.
      final closed = choosePlaces([
        _place('czwartek', [Vote.want], hours: 'Th 10:00-18:00'),
        _place('niedziela', [Vote.must], hours: 'Su 10:00-18:00'),
        _place('stałe', [Vote.no], fixed: true),
      ], days: 2, dayMinutes: 600, first: DateTime(2026, 12, 24));
      expect(closed, {'czwartek', 'stałe'});
      expect(choosePlaces(const [], days: 2, dayMinutes: 600), isEmpty);
    });
  });

  test('w każdym dniu jest coś dla każdego', () {
    // Dwie okolice: w każdej są miejsca obu osób, ale najprostszy podział po położeniu je rozdziela.
    final items = [
      for (var i = 0; i < 4; i++)
        DayItem(id: 'a$i', lat: 40.41 + i * 0.001, lng: -3.70, minutes: 60, fans: const [0]),
      for (var i = 0; i < 4; i++)
        DayItem(id: 'b$i', lat: 40.415 + i * 0.001, lng: -3.70, minutes: 60, fans: const [1]),
    ];
    final days = splitDays(items, 2);
    for (final day in [1, 2]) {
      final who = {for (final MapEntry(:key, :value) in days.entries) if (value == day) key[0]};
      expect(who, {'a', 'b'}, reason: 'dzień $day');
    }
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
    VotePlan? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(
              context,
            ).push(MaterialPageRoute<VotePlan>(builder: (_) => VoteScreen(state: state, trip: trip))),
            child: const Text('start'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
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
    await tester.tap(find.text('Ułóż plan z głosów'));
    await tester.pumpAndSettle();
    expect(find.text('2 z 2 życzeń'), findsNWidgets(2));
    await tester.tap(find.text('Ułóż za mnie'));
    await tester.pumpAndSettle();
    expect(result!.places, {cards[0].id, cards[1].id});
    expect(result!.days, 3);
    expect(tester.takeException(), isNull);
  });
}
