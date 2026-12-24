import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropy/app_state.dart';
import 'package:tropy/backend.dart';
import 'package:tropy/catalog.dart';
import 'package:tropy/review_photo.dart';
import 'package:tropy/screens/reviews.dart';

import 'fake_backend.dart';

Uint8List _jpg(int width, int height) => img.encodeJpg(
  img.fill(img.Image(width: width, height: height), color: img.ColorRgb8(200, 60, 60)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('zdjęcie traci miejsce zrobienia, ale nie obrót', () {
    final photo = img.Image(width: 2000, height: 1000);
    photo.exif.imageIfd.orientation = 6; // telefon trzymany pionowo
    photo.exif.imageIfd['Make'] = 'Samsung';
    photo.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
    final raw = img.encodeJpg(photo);
    expect(img.decodeJpg(raw)!.exif.gpsIfd.isEmpty, isFalse, reason: 'test ma co usuwać');

    final ready = prepareReviewPhoto(raw);
    final full = img.decodeJpg(ready.full)!;
    expect((full.width, full.height), (700, 1400));
    expect(full.exif.isEmpty, isTrue);
    expect(String.fromCharCodes(ready.full), isNot(contains('Exif')));
    final small = img.decodeJpg(ready.small)!;
    expect((small.width, small.height), (240, 480));
    expect(() => prepareReviewPhoto(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });

  group('ocena ze zdjęciami', () {
    late AppState state;
    late FakeBackend backend;
    final photo = ReviewPhoto(full: _jpg(40, 40), small: _jpg(20, 20));

    Future<void> start() async {
      SharedPreferences.setMockInitialValues({'lang': 'pl'});
      backend = FakeBackend();
      state = AppState(await Catalog.load(), await SharedPreferences.getInstance(), backend);
      await state.cloud.saveNick('Seba');
    }

    tearDown(() => state.cloud.dispose());

    test('odpięte i osierocone pliki znikają', () async {
      await start();
      Future<List<String>> photos() async => (await state.cloud.reviews('n1')).single.photos;
      await state.cloud.saveReview('n1', 'tokyo', 5, '', [], add: [photo, photo]);
      final had = await photos();
      expect(had, hasLength(2));
      expect(backend.server.files, hasLength(4));

      // Zmiana samej treści nie rusza zdjęć.
      await state.cloud.saveReview('n1', 'tokyo', 4, 'x', [], had: had, keep: had);
      expect(await photos(), had);

      backend.failSave = true;
      await expectLater(
        state.cloud.saveReview('n1', 'tokyo', 4, 'x', [], had: had, keep: had, add: [photo]),
        throwsA(isA<CloudError>()),
      );
      expect(backend.server.files, hasLength(4), reason: 'nieudany zapis sprząta po sobie');
      backend.failSave = false;

      await state.cloud.saveReview('n1', 'tokyo', 4, 'x', [], had: had, keep: [had.last]);
      expect(backend.server.files, hasLength(2));
      await state.cloud.deleteReview('n1', 'tokyo', photos: await photos());
      expect(backend.server.files, isEmpty);

      await state.cloud.saveReview('n1', 'tokyo', 5, '', [], add: [photo]);
      await state.cloud.deleteAccount();
      expect(backend.server.files, isEmpty, reason: 'konto znika razem ze zdjęciami');
    });

    testWidgets('formularz dodaje najwyżej trzy i pozwala usunąć', (tester) async {
      await tester.runAsync(start);
      final limits = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReviewForm(
              state: state,
              place: state.catalog.placesIn('tokyo').first,
              cityId: 'tokyo',
              pick: ({required camera, required limit}) async {
                limits.add(limit);
                return List.filled(camera ? 1 : limit, photo);
              },
            ),
          ),
        ),
      );
      Future<void> add(String from) async {
        await tester.ensureVisible(find.text('Dodaj zdjęcie'));
        await tester.tap(find.text('Dodaj zdjęcie'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(from));
        await tester.pumpAndSettle();
      }

      await add('Zrób zdjęcie');
      await add('Wybierz z galerii');
      expect(limits, [3, 2]);
      expect(find.text('Dodaj zdjęcie'), findsNothing);
      expect(find.byTooltip('Usuń zdjęcie'), findsNWidgets(3));
      await tester.tap(find.byTooltip('Usuń zdjęcie').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Usuń zdjęcie'), findsNWidgets(2));
      await tester.ensureVisible(find.byTooltip('5 na 5 gwiazdek'));
      await tester.tap(find.byTooltip('5 na 5 gwiazdek'));
      await tester.pump();
      await tester.ensureVisible(find.text('Zapisz'));
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
      expect(backend.server.files, hasLength(4));
      state.cloud.dispose();
    });
  });
}
