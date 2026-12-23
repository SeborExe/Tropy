// Test z prawdziwym serwerem. Działa tylko po `supabase start`:
//   flutter test test/live_test.dart --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_KEY=...
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/backend.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/config.dart';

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
    return AppState(catalog, await SharedPreferences.getInstance(), SupabaseBackend(client));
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

    // Usunięcie konta zostawia podróż drugiej osobie i w telefonie
    await ania.cloud.deleteAccount();
    expect(ania.cloud.account, isNull);
    expect(ania.trips.single.synced, isFalse);
    await bartek.cloud.syncAll();
    expect(bartek.trips.single.members, ['Bartek$stamp']);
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
