import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Zdjęcie z Wikimedia Commons albo z opinii, zapisywane w pamięci podręcznej telefonu.
///
/// Raz obejrzane miejsce ma zdjęcie także bez internetu.
class PhotoImage extends ImageProvider<PhotoImage> {
  const PhotoImage(this.path);

  /// Ścieżka po /wikipedia/commons/ na serwerach Wikimedia albo pełny adres.
  final String path;

  static final _http = HttpClient()
    ..userAgent = 'Tropy/0.11 (Android; +https://github.com/SeborExe/Tropy)'
    ..maxConnectionsPerHost = 4
    ..connectionTimeout = const Duration(seconds: 12);

  /// Foldery ze zdjęciami miast pobranych na wyjazd. System ich nie czyści.
  static final Map<String, Directory> saved = {};

  static Directory get _folder => Directory('${Directory.systemTemp.path}/photos');

  /// Prosty skrót nazwy: ścieżki z Commons bywają dłuższe niż nazwa pliku w Androidzie.
  static File _file(String path, [Directory? folder]) {
    var hash = 0xcbf29ce484222325;
    for (final unit in path.codeUnits) {
      hash = (hash ^ unit) * 0x100000001b3;
    }
    return File('${(folder ?? _folder).path}/${hash.toUnsigned(63).toRadixString(16)}_${path.length}');
  }

  @override
  Future<PhotoImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PhotoImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(key, decode), scale: 1, debugLabel: key.path);

  static Future<ui.Codec> _load(PhotoImage key, ImageDecoderCallback decode) async {
    try {
      return await decode(await ui.ImmutableBuffer.fromUint8List(await _bytes(key.path)));
    } on Object {
      // Bez tego nieudane zdjęcie nie spróbowałoby się pobrać jeszcze raz.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  static Future<Uint8List> _bytes(String path) async {
    final file = _file(path);
    if (await file.exists()) return file.readAsBytes();
    for (final folder in saved.values.toList()) {
      final kept = _file(path, folder);
      if (await kept.exists()) return kept.readAsBytes();
    }
    final bytes = await download(_url(path));
    try {
      await _write(file, bytes);
    } on FileSystemException catch (e) {
      debugPrint('Zapis zdjęcia: $e');
    }
    return bytes;
  }

  static Uri _url(String path) {
    if (path.startsWith('http')) return Uri.parse(path);
    // Miniatury są na osobnym serwerze niż oryginały.
    final host = path.startsWith('thumb/') ? 'thumb' : 'upload';
    return Uri.parse('https://$host.wikimedia.org/wikipedia/commons/$path');
  }

  static Future<Uint8List> download(Uri url) async {
    final request = await _http.getUrl(url);
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw HttpException('Odpowiedź ${response.statusCode}', uri: url);
    }
    return consolidateHttpClientResponseBytes(response).timeout(const Duration(seconds: 60));
  }

  /// Zapis przez plik tymczasowy: przerwany nie zostawia uszkodzonego zdjęcia.
  static Future<void> _write(File file, Uint8List bytes) async {
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes);
    await part.rename(file.path);
  }

  /// Zapisuje zdjęcie na stałe w [folder] i podaje jego rozmiar.
  static Future<int> keep(String path, Directory folder) async {
    final target = _file(path, folder);
    if (await target.exists()) return target.length();
    final cached = _file(path);
    final bytes = await cached.exists() ? await cached.readAsBytes() : await download(_url(path));
    await _write(target, bytes);
    return bytes.length;
  }

  /// Usuwa najstarsze zdjęcia, gdy zajmują za dużo miejsca.
  static Future<void> prune({int limit = 80 * 1024 * 1024}) async {
    try {
      if (!await _folder.exists()) return;
      final files = [
        await for (final f in _folder.list())
          if (f is File) (f, await f.stat()),
      ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var total = 0;
      for (final (file, stat) in files) {
        total += stat.size;
        if (total > limit) await file.delete();
      }
    } on FileSystemException catch (e) {
      debugPrint('Porządki w zdjęciach: $e');
    }
  }

  @override
  bool operator ==(Object other) => other is PhotoImage && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// Zdjęcie, które łagodnie się pojawia. Do tego czasu, i gdy się nie uda, widać [fallback].
class Photo extends StatelessWidget {
  const Photo(this.image, {super.key, required this.fallback, this.alignment = Alignment.center});

  final ImageProvider image;
  final Widget fallback;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Image(
    image: image,
    fit: BoxFit.cover,
    alignment: alignment,
    width: double.infinity,
    height: double.infinity,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => fallback,
    frameBuilder: (_, child, frame, now) => now
        ? child
        : Stack(
            fit: StackFit.expand,
            children: [
              if (frame == null) fallback,
              AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                child: child,
              ),
            ],
          ),
  );
}

/// Okładka miasta: jest w aplikacji, więc działa bez internetu.
class CityPhoto extends StatelessWidget {
  /// Najważniejsza część zdjęcia, gdy nie jest na środku.
  static const _focus = {'shanghai': Alignment(-0.62, 0), 'incheon': Alignment(0.35, 0)};

  const CityPhoto(this.cityId, {super.key, required this.color});

  final String cityId;
  final Color color;

  @override
  Widget build(BuildContext context) => Photo(
    AssetImage('assets/photos/$cityId.jpg'),
    fallback: ColoredBox(color: color),
    alignment: _focus[cityId] ?? Alignment.center,
  );
}

/// Przyciemnienie dołu zdjęcia, żeby biały tekst był czytelny.
class PhotoShade extends StatelessWidget {
  const PhotoShade({super.key, this.strong = false});

  /// Mocniejsze pod kilkoma wierszami tekstu.
  final bool strong;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: strong
            ? const [Color(0x1A000000), Color(0x73000000), Color(0xE6000000)]
            : const [Color(0x1A000000), Color(0x26000000), Color(0xD9000000)],
        stops: const [0, 0.35, 1],
      ),
    ),
  );
}
