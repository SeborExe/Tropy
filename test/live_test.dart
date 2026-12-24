// Test z prawdziwym serwerem. Działa tylko po `supabase start`:
//   flutter test test/live_test.dart --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_KEY=...
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/backend.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/config.dart';
import 'package:tropy/models.dart';
import 'package:tropy/review_photo.dart';

final _backends = Expando<SupabaseBackend>();

extension on AppState {
  SupabaseBackend get backend => _backends[this]!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Atrapa sieci z flutter_test blokuje prawdziwe połączenia.
  HttpOverrides.global = null;
  final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;

  Future<AppState> phone(Catalog catalog) async {
    SharedPreferences.setMockInitialValues({'lang': 'pl'});
    final client = SupabaseClient(
      supabaseUrl,
      supabaseKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit),
    );
    final backend = SupabaseBackend(client);
    final state = AppState(catalog, await SharedPreferences.getInstance(), backend);
    _backends[state] = backend;
    return state;
  }

  test('dwie osoby: konta, oceny, wspólna podróż, usunięcie konta', () async {
    final catalog = await Catalog.load();
    final place = catalog.placesIn('tokyo').first;
    final other = catalog.placesIn('tokyo')[1];
    final ania = await phone(catalog);
    final bartek = await phone(catalog);

    await ania.cloud.saveNick('Ania$stamp');
    await expectLater(bartek.cloud.saveNick('ania$stamp'), throwsA(predicate((e) => '$e'.contains('nick_taken'))));
    await expectLater(bartek.cloud.saveNick('x'), throwsA(predicate((e) => '$e'.contains('nick_invalid'))));
    await bartek.cloud.saveNick('Bartek$stamp');

    // Oceny
    await ania.cloud.saveReview(place.id, 'tokyo', 5, 'Świetne miejsce', ['must', 'photo']);
    await bartek.cloud.saveReview(place.id, 'tokyo', 4, '', []);
    expect(bartek.rating(place.id)!.count, 2);
    expect(bartek.rating(place.id)!.average, 4.5);
    final seen = await bartek.cloud.reviews(place.id);
    expect(seen.map((r) => r.mine), [true, false]);
    expect(seen.last.body, 'Świetne miejsce');

    // Zdjęcia
    ReviewPhoto photo(int shade) => prepareReviewPhoto(
      img.encodeJpg(img.fill(img.Image(width: 900, height: 600), color: img.ColorRgb8(shade, 80, 80))),
    );
    await ania.cloud.saveReview(place.id, 'tokyo', 5, 'Świetne miejsce', ['must'], add: [photo(10), photo(90)]);
    final had = (await bartek.cloud.reviews(place.id)).last.photos;
    expect(had, hasLength(2));
    Future<int> size(String path, {bool small = false}) async {
      final request = await HttpClient().getUrl(Uri.parse(ania.cloud.photoUrl(path, small: small)));
      final response = await request.close();
      final bytes = await response.fold(BytesBuilder(), (all, part) => all..add(part));
      return response.statusCode == 200 ? bytes.length : -response.statusCode;
    }

    expect(await size(had.first), greaterThan(1000));
    expect(await size(had.first, small: true), inExclusiveRange(500, await size(had.first)));
    await expectLater(
      bartek.backend.uploadPhoto(had.first.replaceFirst('.jpg', '_s.jpg'), Uint8List(3)),
      throwsA(isA<CloudError>()),
      reason: 'cudzy folder',
    );
    await bartek.backend.removePhotos([had.first]);
    expect(await size(had.first), greaterThan(1000), reason: 'cudzego zdjęcia nie da się usunąć');
    await ania.cloud.saveReview(place.id, 'tokyo', 5, 'Świetne miejsce', ['must'], had: had, keep: [had.last]);
    expect((await bartek.cloud.reviews(place.id)).last.photos, [had.last]);
    expect(await ania.backend.myPhotos(), hasLength(2), reason: 'zostało jedno zdjęcie z miniaturą');

    await bartek.cloud.report(seen.last, place.id, 'spam');
    await bartek.cloud.block(seen.last.userId);
    expect(await bartek.cloud.reviews(place.id), hasLength(1));
    expect((await bartek.cloud.blocked()).single.nick, 'Ania$stamp');
    await bartek.cloud.block(seen.last.userId, on: false);
    await bartek.cloud.deleteReview(place.id, 'tokyo');
    expect(bartek.rating(place.id)!.count, 1);

    // Oceny widać też bez konta
    final guest = await phone(catalog);
    await guest.cloud.loadRatings('tokyo');
    expect(guest.rating(place.id)!.average, 5);
    expect(await guest.cloud.reviews(place.id), hasLength(1));

    // Wspólna podróż
    final trip = ania.createTrip(catalog.city('tokyo')!);
    ania.togglePlan(trip, place);
    await ania.cloud.share(trip);
    expect(trip.code, hasLength(8));
    await expectLater(bartek.cloud.join('ZZZZ-ZZZZ'), throwsA(predicate((e) => '$e'.contains('bad_code'))));
    final joined = (await bartek.cloud.join(trip.code!.toLowerCase()))!;
    expect(joined.plan, {place.id});
    expect(joined.members, ['Ania$stamp', 'Bartek$stamp']);

    bartek
      ..toggleVisited(joined, place)
      ..rename(joined, 'Nasza Japonia');
    ania.togglePlan(trip, other);
    await bartek.cloud.syncTrip(joined);
    await ania.cloud.syncTrip(trip);
    await bartek.cloud.syncTrip(joined);
    for (final t in [trip, joined]) {
      expect(t.plan, {place.id, other.id});
      expect(t.visited, {place.id});
      expect(t.name, 'Nasza Japonia');
      expect(t.needsSync, isFalse);
    }

    // Dni przechodzą przez serwer, a miejsce ma zdjęcie z opinii
    ania
      ..setDays(trip, 3, DateTime(2027, 5, 1))
      ..assignDays(trip, {place.id: 2});
    await ania.cloud.syncTrip(trip);
    await bartek.cloud.syncTrip(joined);
    expect((joined.dayCount, joined.firstDay, joined.dayFor(place.id)), (3, DateTime(2027, 5, 1), 2));
    await guest.cloud.loadRatings('tokyo', force: true);
    expect((guest.rating(place.id)!.photo, guest.rating(place.id)!.photoBy), (had.last, 'Ania$stamp'));

    // Każdy głosuje u siebie, a wyniki widzą oboje, także po wyłączeniu i włączeniu aplikacji
    ania.vote(trip, place.id, Vote.must);
    bartek
      ..vote(joined, place.id, Vote.no)
      ..vote(joined, other.id, Vote.want);
    await ania.cloud.syncTrip(trip);
    await bartek.cloud.syncTrip(joined);
    await ania.cloud.syncTrip(trip);
    expect((trip.votesDirty, joined.votesDirty), (false, false));
    expect(trip.friends.single.nick, 'Bartek$stamp');
    expect(trip.friends.single.votes, {place.id: Vote.no, other.id: Vote.want});
    expect(joined.friends.single.votes, {place.id: Vote.must});
    expect(trip.voteOf(place.id), Vote.must);
    bartek.vote(joined, place.id, Vote.none);
    await bartek.cloud.syncAll();
    await ania.cloud.syncAll();
    expect(trip.friends.single.votes[place.id], Vote.none);

    // Usunięcie konta zostawia podróż drugiej osobie i w telefonie
    await ania.cloud.deleteAccount();
    expect(ania.cloud.account, isNull);
    expect(ania.trips.single.synced, isFalse);
    await bartek.cloud.syncAll();
    expect(bartek.trips.single.members, ['Bartek$stamp']);
    expect(bartek.trips.single.friends, isEmpty);
    await guest.cloud.loadRatings('tokyo', force: true);
    expect(guest.rating(place.id), isNull);

    // Po przejściu na inne konto stare znika, choć telefon jest już zalogowany na nowe
    final backend = SupabaseBackend(
      SupabaseClient(
        supabaseUrl,
        supabaseKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit),
      ),
    );
    await backend.signIn();
    await backend.call('save_profile', {'p_nick': 'Celina$stamp', 'p_terms': true});
    final (id, token) = (backend.userId, backend.accessToken!);
    await backend.uploadPhoto('$id/00000000-0000-4000-8000-000000000001.jpg', photo(50).full);
    await backend.signOut();
    await backend.signIn();
    expect(backend.userId, isNot(id));
    await backend.deleteAccountOf(token);
    await backend.call('save_profile', {'p_nick': 'Celina$stamp', 'p_terms': true});
    await backend.call('delete_account');

    await bartek.cloud.deleteAccount();
    for (final s in [ania, bartek, guest]) {
      s.cloud.dispose();
    }
  }, skip: supabaseUrl.isEmpty ? 'wymaga lokalnego Supabase' : false);
}
