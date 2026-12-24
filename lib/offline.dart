import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'look.dart';
import 'models.dart';
import 'photo.dart';

/// Miasto zapisane w telefonie.
class SavedCity {
  const SavedCity({required this.at, required this.bytes});

  final DateTime at;

  /// Rozmiar pobranych danych, razem ze zdjęciami.
  final int bytes;
}

/// Prostokąt mapy w zakresie przybliżeń.
class MapArea {
  const MapArea(this.box, this.minZoom, this.maxZoom);

  final CityBox box;
  final double minZoom;
  final double maxZoom;
}

/// Co pobrać dla miasta. Dokładna mapa jest do przybliżenia 14: bliżej telefon tylko ją powiększa.
///
/// Dostawca mapy pozwala na 50 MB w jednym pobraniu, więc największe miasta mają dokładną mapę
/// tylko w środku, a dalej od centrum odrobinę mniej szczegółów.
List<MapArea> areasOf(City city) => switch (city.detail) {
  null => [MapArea(city.box, 0, 14)],
  final CityBox detail => [MapArea(city.box, 0, 13), MapArea(detail, 14, 14)],
};

/// Wpisuje do stylu mapy stałe adresy kafelków.
///
/// Zwykły styl pyta serwer o aktualną wersję mapy, a ta zmienia się co tydzień. Bez tego
/// zapisane kafelki przestałyby pasować po pierwszym użyciu mapy z internetem.
String pinStyle(Map<String, dynamic> style, Map<String, Map<String, dynamic>> tileJson) => jsonEncode({
  ...style,
  'sources': {
    for (final MapEntry(:key, :value) in (style['sources'] as Map<String, dynamic>).entries)
      key: switch (tileJson[(value as Map<String, dynamic>)['url']]) {
        null => value,
        final info => {
          for (final MapEntry(key: k, value: v) in value.entries)
            if (k != 'url') k: v,
          for (final k in const ['tiles', 'minzoom', 'maxzoom', 'attribution'])
            if (info[k] != null) k: info[k],
        },
      },
  },
});

/// Dostęp do map zapisanych przez bibliotekę map. W testach podmieniany.
abstract interface class MapStore {
  /// Trwały folder aplikacji, którego system nie czyści.
  Future<Directory> folder();
  Future<Map<String, dynamic>> json(String url);
  Future<void> download({
    required String styleUrl,
    required MapArea area,
    required Map<String, Object> tag,
    required void Function(double progress, int bytes) onProgress,
    required Future<void> cancelled,
  });
  Future<void> delete(bool Function(Map<String, dynamic> tag) which);
}

class MapLibreStore implements MapStore {
  const MapLibreStore();

  /// Bez postępu przez tyle czasu uznajemy, że nie ma internetu.
  static const _patience = Duration(seconds: 60);

  @override
  Future<Directory> folder() async {
    final database = await ml.getOfflineDatabasePath();
    if (database == null) throw const FileSystemException('Brak folderu aplikacji');
    return Directory('${File(database).parent.path}/offline');
  }

  @override
  Future<Map<String, dynamic>> json(String url) async =>
      jsonDecode(utf8.decode(await PhotoImage.download(Uri.parse(url)))) as Map<String, dynamic>;

  @override
  Future<void> download({
    required String styleUrl,
    required MapArea area,
    required Map<String, Object> tag,
    required void Function(double progress, int bytes) onProgress,
    required Future<void> cancelled,
  }) async {
    final done = Completer<void>();
    void fail(Object error) {
      if (!done.isCompleted) done.completeError(error);
    }

    // Czekamy na [done] dopiero niżej, a błąd może przyjść wcześniej.
    done.future.ignore();
    Timer? silence;
    void alive() {
      silence?.cancel();
      silence = Timer(_patience, () => fail(TimeoutException('Mapa przestała się pobierać')));
    }

    alive();
    unawaited(cancelled.then((_) => fail(const Cancelled())));
    var count = -1;
    try {
      await ml.downloadOfflineRegion(
        ml.OfflineRegionDefinition(
          bounds: ml.LatLngBounds(
            southwest: ml.LatLng(area.box.south, area.box.west),
            northeast: ml.LatLng(area.box.north, area.box.east),
          ),
          mapStyleUrl: styleUrl,
          minZoom: area.minZoom,
          maxZoom: area.maxZoom,
        ),
        metadata: tag,
        onEvent: (event) {
          switch (event) {
            case ml.Success():
              if (!done.isCompleted) done.complete();
            case ml.Error(:final cause):
              fail(cause);
            case ml.InProgress():
              // Biblioteka powtarza ten sam stan, gdy czeka na internet.
              if (event.completedResourceCount != count) {
                count = event.completedResourceCount;
                alive();
              }
              onProgress(event.progress / 100, event.completedResourceSize);
          }
        },
      );
      await done.future;
    } finally {
      silence?.cancel();
    }
  }

  @override
  Future<void> delete(bool Function(Map<String, dynamic> tag) which) async {
    for (final region in await ml.getListOfRegions()) {
      if (which(region.metadata)) await ml.deleteOfflineRegion(region.id);
    }
  }
}

class Cancelled implements Exception {
  const Cancelled();
}

/// Miasta pobrane na wyjazd: mapa i zdjęcia, które działają bez internetu.
///
/// Opisy, godziny otwarcia i sam plan są w aplikacji zawsze.
class OfflineCities extends ChangeNotifier {
  OfflineCities([this._store = const MapLibreStore()]);

  final MapStore _store;
  final Map<String, SavedCity> _saved = {};
  Directory? _folder;
  Completer<void>? _cancel;

  /// Miasto, które się właśnie pobiera, i postęp od 0 do 1.
  String? busy;
  double progress = 0;

  /// Miasto, którego ostatnie pobieranie się nie udało.
  String? failed;

  SavedCity? operator [](String cityId) => _saved[cityId];

  Directory _home(String cityId) => Directory('${_folder!.path}/$cityId');

  /// Wczytuje listę zapisanych miast.
  Future<void> load() async {
    try {
      final folder = _folder = await _store.folder();
      if (!await folder.exists()) return;
      await for (final entry in folder.list()) {
        final info = File('${entry.path}/info.json');
        if (entry is! Directory || !await info.exists()) continue;
        final row = jsonDecode(await info.readAsString()) as Map<String, dynamic>;
        _remember(
          entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
          SavedCity(at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int), bytes: row['bytes'] as int),
        );
      }
      notifyListeners();
    } on Object catch (e) {
      debugPrint('Zapisane miasta: $e');
    }
  }

  void _remember(String cityId, SavedCity city) {
    _saved[cityId] = city;
    PhotoImage.saved[cityId] = Directory('${_home(cityId).path}/photos');
  }

  /// Styl mapy miasta: zapisany w telefonie albo zwykły, z internetu.
  String style(String cityId, {required bool dark}) {
    if (_saved.containsKey(cityId)) {
      try {
        return File('${_home(cityId).path}/${dark ? 'dark' : 'light'}.json').readAsStringSync();
      } on FileSystemException catch (e) {
        debugPrint('Styl mapy: $e');
      }
    }
    return mapStyle(dark);
  }

  /// Pobiera mapę miasta i zdjęcia [photos]. Wynik widać w [failed] i [operator []].
  Future<void> save(City city, List<String> photos) async {
    if (busy != null) return;
    final cancel = _cancel = Completer<void>();
    busy = city.id;
    progress = 0;
    failed = null;
    notifyListeners();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    HttpServer? server;
    try {
      _folder ??= await _store.folder();
      final styles = await _styles();
      // Biblioteka map pobiera tylko z adresu http, więc przez chwilę podajemy jej własne style.
      final own = server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      own.listen((request) {
        final body = styles[request.uri.pathSegments.lastOrNull?.split('.').first];
        request.response.headers.contentType = ContentType.json;
        if (body == null) {
          request.response.statusCode = HttpStatus.notFound;
        } else {
          request.response.write(body);
        }
        unawaited(request.response.close());
      });
      final areas = areasOf(city);
      final steps = [for (final name in styles.keys) for (final area in areas) (name, area)];
      var bytes = 0;
      for (final (i, (name, area)) in steps.indexed) {
        var size = 0;
        await _store.download(
          styleUrl: 'http://127.0.0.1:${own.port}/${city.id}/$stamp/$name.json',
          area: area,
          tag: {'city': city.id, 'stamp': stamp},
          cancelled: cancel.future,
          onProgress: (value, done) {
            size = done;
            _advance(_share(i, steps.length, value) * (photos.isEmpty ? 1 : 0.8));
          },
        );
        // Jasna i ciemna mapa mają wspólne kafelki, więc liczymy tylko pierwszą.
        if (i < areas.length) bytes += size;
      }
      final home = _home(city.id);
      final album = Directory('${home.path}/photos');
      bytes += await _photos(album, photos, cancel, (value) => _advance(0.8 + 0.2 * value));
      if (cancel.isCompleted) throw const Cancelled();
      for (final MapEntry(:key, :value) in styles.entries) {
        await File('${home.path}/$key.json').writeAsString(value, flush: true);
      }
      final saved = SavedCity(at: DateTime.fromMillisecondsSinceEpoch(stamp), bytes: bytes);
      await File('${home.path}/info.json').writeAsString(jsonEncode({'at': stamp, 'bytes': bytes}), flush: true);
      _remember(city.id, saved);
      // Poprzednia wersja mapy znika dopiero teraz, gdy nowa jest gotowa.
      await _store.delete((tag) => tag['city'] == city.id && tag['stamp'] != stamp);
    } on Object catch (e) {
      if (e is! Cancelled) {
        debugPrint('Miasto offline: $e');
        failed = city.id;
      }
      try {
        if (_saved[city.id]?.at.millisecondsSinceEpoch != stamp) {
          await _store.delete((tag) => tag['stamp'] == stamp);
        }
      } on Object catch (e) {
        debugPrint('Sprzątanie po pobieraniu: $e');
      }
    } finally {
      await server?.close(force: true);
      busy = null;
      _cancel = null;
      notifyListeners();
    }
  }

  /// Pierwsza mapa pobiera kafelki, druga tylko swoje kolory i napisy.
  static double _share(int step, int steps, double value) {
    final heavy = steps ~/ 2;
    return step < heavy ? (step + value) / heavy * 0.85 : 0.85 + (step - heavy + value) / heavy * 0.15;
  }

  void _advance(double value) {
    if (value <= progress || value - progress < 0.005 && value < 1) return;
    progress = value.clamp(0, 1);
    notifyListeners();
  }

  Future<Map<String, String>> _styles() async {
    final styles = {for (final dark in [false, true]) dark ? 'dark' : 'light': await _store.json(mapStyle(dark))};
    final urls = {
      for (final style in styles.values)
        for (final source in (style['sources'] as Map<String, dynamic>).values)
          if ((source as Map<String, dynamic>)['url'] case final String url) url,
    };
    final info = {for (final url in urls) url: await _store.json(url)};
    return {for (final MapEntry(:key, :value) in styles.entries) key: pinStyle(value, info)};
  }

  /// Zapisuje brakujące zdjęcia i podaje ich łączny rozmiar. Pojedyncze błędy nie przerywają pracy.
  Future<int> _photos(
    Directory album,
    List<String> paths,
    Completer<void> cancel,
    void Function(double value) onProgress,
  ) async {
    await album.create(recursive: true);
    final queue = paths.toSet().toList();
    var next = 0;
    var done = 0;
    var bytes = 0;
    var misses = 0;
    Future<void> worker() async {
      while (next < queue.length && !cancel.isCompleted && misses < 6) {
        final path = queue[next++];
        try {
          bytes += await PhotoImage.keep(path, album);
          misses = 0;
        } on Object catch (e) {
          misses++;
          debugPrint('Zdjęcie offline: $e');
        }
        onProgress(++done / queue.length);
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) worker()]);
    return bytes;
  }

  /// Dociąga zdjęcia miejsc dodanych do planu już po pobraniu miasta.
  Future<void> topUp(String cityId, List<String> photos) async {
    if (!_saved.containsKey(cityId) || busy != null) return;
    try {
      await _photos(Directory('${_home(cityId).path}/photos'), photos, Completer<void>(), (_) {});
    } on Object catch (e) {
      debugPrint('Zdjęcia offline: $e');
    }
  }

  void cancel() {
    final cancel = _cancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  Future<void> remove(String cityId) async {
    if (busy == cityId) return;
    _saved.remove(cityId);
    PhotoImage.saved.remove(cityId);
    if (failed == cityId) failed = null;
    notifyListeners();
    try {
      final home = _home(cityId);
      if (await home.exists()) await home.delete(recursive: true);
      await _store.delete((tag) => tag['city'] == cityId);
    } on Object catch (e) {
      debugPrint('Usuwanie miasta: $e');
    }
  }
}
