import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tropy/look.dart';
import 'package:tropy/models.dart';
import 'package:tropy/offline.dart';
import 'package:tropy/photo.dart';

const _planet = 'https://tiles.openfreemap.org/planet';
const _tiles = 'https://tiles.openfreemap.org/planet/20261220_080001_pt/{z}/{x}/{y}.pbf';

/// Zamiast biblioteki map: pobiera styl spod podanego adresu i pamięta regiony.
class FakeStore implements MapStore {
  FakeStore(this.root);

  final Directory root;
  final List<Map<String, dynamic>> regions = [];
  final List<Map<String, dynamic>> styles = [];
  bool online = true;
  void Function()? during;

  @override
  Future<Directory> folder() async => Directory('${root.path}/offline');

  @override
  Future<Map<String, dynamic>> json(String url) async {
    if (!online) throw const SocketException('brak internetu');
    if (url == _planet) return {'tiles': [_tiles], 'minzoom': 0, 'maxzoom': 14};
    return {
      'name': url,
      'sources': {
        'openmaptiles': {'type': 'vector', 'url': _planet},
        'relief': {'type': 'raster', 'tiles': ['https://example.org/{z}/{x}/{y}.png']},
      },
    };
  }

  @override
  Future<void> download({
    required String styleUrl,
    required MapArea area,
    required Map<String, Object> tag,
    required void Function(double progress, int bytes) onProgress,
    required Future<void> cancelled,
  }) async {
    final response = await (await HttpClient().getUrl(Uri.parse(styleUrl))).close();
    expect(response.statusCode, 200);
    styles.add(jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>);
    regions.add({...tag, 'url': styleUrl, 'max': area.maxZoom});
    onProgress(0.5, 1000);
    var stop = false;
    cancelled.then((_) => stop = true).ignore();
    during?.call();
    await Future<void>.delayed(Duration.zero);
    if (stop) throw const Cancelled();
    onProgress(1, 2000000);
  }

  @override
  Future<void> delete(bool Function(Map<String, dynamic> tag) which) async => regions.removeWhere(which);
}

City _city({List<double>? detail}) => City.fromJson({
  'id': 'warsaw', 'pl': 'Warszawa', 'en': 'Warsaw', 'native': 'Warszawa', 'countryPl': 'Polska', //
  'countryEn': 'Poland', 'color': '#A61E4D', 'center': [52.2, 21.0], 'bbox': [52.1, 20.9, 52.3, 21.1],
  'tagPl': '', 'tagEn': '', 'mb': 28, 'detail': ?detail,
});

void main() {
  late Directory root;
  late FakeStore store;
  late OfflineCities offline;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('tropy');
    store = FakeStore(root);
    offline = OfflineCities(store);
    PhotoImage.saved.clear();
  });
  tearDown(() => root.delete(recursive: true));

  test('styl ma na stałe wpisany adres kafelków', () async {
    final style = await store.json(mapStyle(true));
    final pinned = jsonDecode(pinStyle(style, {_planet: await store.json(_planet)})) as Map<String, dynamic>;
    final sources = pinned['sources'] as Map<String, dynamic>;
    expect(sources['openmaptiles'], {'type': 'vector', 'tiles': [_tiles], 'minzoom': 0, 'maxzoom': 14});
    expect(sources['relief'], (style['sources'] as Map)['relief']);
  });

  test('miasto zapisuje się w jasnej i ciemnej wersji i przeżywa ponowne uruchomienie', () async {
    expect(offline.style('warsaw', dark: true), mapStyle(true));
    final seen = <double>[];
    offline.addListener(() => seen.add(offline.progress));
    await offline.save(_city(), const []);
    expect(offline.failed, isNull);
    expect(offline.busy, isNull);
    expect(offline['warsaw']!.bytes, 2000000);
    expect(store.regions, hasLength(2));
    expect(seen, orderedEquals([...seen]..sort()));

    final again = OfflineCities(store);
    await again.load();
    expect(again['warsaw']!.at, offline['warsaw']!.at);
    final style = jsonDecode(again.style('warsaw', dark: true)) as Map<String, dynamic>;
    expect(style, store.styles.firstWhere((s) => s['name'] == mapStyle(true)));
    expect(again.style('tokyo', dark: true), mapStyle(true));
  });

  test('największe miasto ma dokładną mapę tylko w środku', () async {
    final city = _city(detail: [52.15, 20.95, 52.25, 21.05]);
    expect([for (final a in areasOf(city)) a.maxZoom], [13, 14]);
    expect(areasOf(city).last.box.south, 52.15);
    await offline.save(city, const []);
    expect(store.regions, hasLength(4));
  });

  test('nowa wersja zastępuje starą, a nieudana jej nie psuje', () async {
    await offline.save(_city(), const []);
    final first = offline['warsaw']!.at;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await offline.save(_city(), const []);
    expect(offline['warsaw']!.at.isAfter(first), isTrue);
    expect(store.regions, hasLength(2));

    store.online = false;
    final second = offline['warsaw']!.at;
    await offline.save(_city(), const []);
    expect(offline.failed, 'warsaw');
    expect(offline['warsaw']!.at, second);
    expect(store.regions, hasLength(2));
  });

  test('anulowanie sprząta i nie jest błędem', () async {
    store.during = offline.cancel;
    await offline.save(_city(), const []);
    expect(offline['warsaw'], isNull);
    expect(offline.failed, isNull);
    expect(store.regions, isEmpty);
  });

  test('zdjęcia zapisują się na stałe i znikają razem z miastem', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => (r.response..add([1, 2, 3])).close());
    final url = 'http://127.0.0.1:${server.port}/zdjecie.jpg';
    await offline.save(_city(), [url, url]);
    final album = PhotoImage.saved['warsaw']!;
    expect(await album.list().length, 1);
    expect(offline['warsaw']!.bytes, 2000003);
    await server.close(force: true);
    // Zapisane zdjęcie nie potrzebuje już serwera.
    expect(await PhotoImage.keep(url, album), 3);

    await offline.remove('warsaw');
    expect(offline['warsaw'], isNull);
    expect(store.regions, isEmpty);
    expect(await album.exists(), isFalse);
    expect(PhotoImage.saved, isEmpty);
  });
}
