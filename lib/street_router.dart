import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'route_planner.dart';

const _agent = 'Tropy/0.10 (Android; +https://github.com/SeborExe/Tropy)';

Future<Object?> _getJson(Uri uri) async {
  final client = HttpClient()
    ..userAgent = _agent
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final response = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 15));
    final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}', uri: uri);
    return jsonDecode(body);
  } finally {
    client.close(force: true);
  }
}

/// Dojścia ulicami i ścieżkami z serwera OSRM (FOSSGIS, dane OpenStreetMap).
///
/// Serwer jest darmowy i wspólny: najwyżej jedno zapytanie na sekundę, bez dużego ruchu.
/// Dlatego pytamy raz o całą trasę, a wynik zapisujemy razem z podróżą.
/// Przed publikacją w Google Play trzeba tu wpisać własny serwer lub płatny plan.
class StreetRouter {
  const StreetRouter();

  static const _host = 'routing.openstreetmap.de';
  static DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// [points] to pary (szerokość, długość): start i kolejne przystanki.
  Future<List<StreetLeg>> legs(List<(double, double)> points) async {
    final wait = const Duration(milliseconds: 1100) - DateTime.now().difference(_last);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _last = DateTime.now();
    final path = points.map((p) => '${p.$2.toStringAsFixed(6)},${p.$1.toStringAsFixed(6)}').join(';');
    final json = await _getJson(
      Uri.https(_host, '/routed-foot/route/v1/foot/$path', {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'false',
      }),
    );
    return parseOsrm(json, points.length - 1);
  }
}

/// Dzieli wspólną linię z OSRM na odcinki między przystankami.
List<StreetLeg> parseOsrm(Object? json, int count) {
  final route = ((json as Map)['routes'] as List).first as Map;
  final legs = (route['legs'] as List).cast<Map<dynamic, dynamic>>();
  if (legs.length != count) throw const FormatException('Inna liczba odcinków');
  final line = [
    for (final c in (route['geometry'] as Map)['coordinates'] as List)
      [((c as List)[0] as num).toDouble(), (c[1] as num).toDouble()],
  ];
  final along = <double>[0];
  for (var i = 1; i < line.length; i++) {
    along.add(along.last + distanceMeters(line[i - 1][1], line[i - 1][0], line[i][1], line[i][0]));
  }
  final reported = legs.fold(0.0, (sum, l) => sum + (l['distance'] as num));
  final scale = reported == 0 ? 0.0 : along.last / reported;
  final result = <StreetLeg>[];
  var from = 0;
  var end = 0.0;
  for (final (i, leg) in legs.indexed) {
    end += (leg['distance'] as num) * scale;
    var to = from;
    if (i == legs.length - 1) {
      to = line.length - 1;
    } else {
      // Koniec odcinka to punkt linii najbliższy przebytej odległości.
      while (to < line.length - 1 && (along[to + 1] - end).abs() <= (along[to] - end).abs()) {
        to++;
      }
    }
    result.add(
      StreetLeg(
        meters: (leg['distance'] as num).toDouble(),
        minutes: (leg['duration'] as num) / 60,
        points: [
          for (final p in line.sublist(from, to + 1))
            [double.parse(p[0].toStringAsFixed(5)), double.parse(p[1].toStringAsFixed(5))],
        ],
      ),
    );
    from = to;
  }
  return result;
}

/// Wyszukiwarka adresów Photon (komoot, dane OpenStreetMap). Pytamy tylko po zatwierdzeniu tekstu.
class AddressSearch {
  const AddressSearch();

  Future<List<StartPoint>> find(String text, City city) async {
    final json = await _getJson(
      Uri.https('photon.komoot.io', '/api/', {
        'q': text,
        'lat': '${city.lat}',
        'lon': '${city.lng}',
        'limit': '8',
        'lang': 'en',
        // Zachód, południe, wschód, północ: okolice miasta.
        'bbox': '${city.lng - 0.45},${city.lat - 0.35},${city.lng + 0.45},${city.lat + 0.35}',
      }),
    );
    return parsePhoton(json);
  }
}

List<StartPoint> parsePhoton(Object? json) {
  final result = <StartPoint>[];
  final names = <String>{};
  for (final f in ((json as Map)['features'] as List).cast<Map<dynamic, dynamic>>()) {
    final p = f['properties'] as Map;
    final at = ((f['geometry'] as Map)['coordinates'] as List).cast<num>();
    final street = [p['street'], p['housenumber']].whereType<String>().join(' ');
    final parts = <String>{
      for (final v in [p['name'], street, p['district'], p['city']])
        if (v is String && v.isNotEmpty) v,
    };
    final name = parts.take(3).join(', ');
    // Duża stacja ma w OSM wiele obiektów o tej samej nazwie: wystarczy pierwszy.
    if (name.isEmpty || !names.add(name)) continue;
    result.add(StartPoint(lat: at[1].toDouble(), lng: at[0].toDouble(), name: name));
  }
  return result;
}
