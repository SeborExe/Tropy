/// Dane, z których korzysta aplikacja: kategorie, miasta, miejsca i podróże.
library;

class SubCategory {
  const SubCategory({
    required this.id,
    required this.pl,
    required this.en,
    required this.categoryId,
    required this.minutes,
  });

  final String id;
  final String pl;
  final String en;
  final String categoryId;

  /// Ile zwykle trwa wizyta.
  final int minutes;

  String name(String lang) => lang == 'pl' ? pl : en;
}

class PlaceCategory {
  const PlaceCategory({required this.id, required this.pl, required this.en, required this.color, required this.subs});

  factory PlaceCategory.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    return PlaceCategory(
      id: id,
      pl: json['pl'] as String,
      en: json['en'] as String,
      color: json['color'] as String,
      subs: [
        for (final s in (json['subs'] as List).cast<Map<String, dynamic>>())
          SubCategory(
            id: s['id'] as String,
            pl: s['pl'] as String,
            en: s['en'] as String,
            categoryId: id,
            minutes: s['min'] as int,
          ),
      ],
    );
  }

  final String id;
  final String pl;
  final String en;

  /// Kolor w zapisie #RRGGBB, wspólny dla mapy i interfejsu.
  final String color;
  final List<SubCategory> subs;

  String name(String lang) => lang == 'pl' ? pl : en;
}

class City {
  const City({
    required this.id,
    required this.pl,
    required this.en,
    required this.native,
    required this.countryPl,
    required this.countryEn,
    required this.color,
    required this.lat,
    required this.lng,
    required this.tagPl,
    required this.tagEn,
  });

  factory City.fromJson(Map<String, dynamic> json) {
    final center = (json['center'] as List).cast<num>();
    return City(
      id: json['id'] as String,
      pl: json['pl'] as String,
      en: json['en'] as String,
      native: json['native'] as String,
      countryPl: json['countryPl'] as String,
      countryEn: json['countryEn'] as String,
      color: json['color'] as String,
      lat: center[0].toDouble(),
      lng: center[1].toDouble(),
      tagPl: json['tagPl'] as String,
      tagEn: json['tagEn'] as String,
    );
  }

  final String id;
  final String pl;
  final String en;
  final String native;
  final String countryPl;
  final String countryEn;
  final String color;
  final double lat;
  final double lng;
  final String tagPl;
  final String tagEn;

  String name(String lang) => lang == 'pl' ? pl : en;
  String country(String lang) => lang == 'pl' ? countryPl : countryEn;
  String tag(String lang) => lang == 'pl' ? tagPl : tagEn;
}

class Place {
  const Place({
    required this.id,
    required this.label,
    required this.lat,
    required this.lng,
    required this.subs,
    required this.curated,
    required this.verified,
    this.local,
    this.namePl,
    this.score = 0,
    this.descPl,
    this.descEn,
    this.tipPl,
    this.tipEn,
    this.address,
    this.hours,
    this.web,
    this.phone,
    this.wikiPl,
    this.wikiEn,
  });

  factory Place.fromJson(Map<String, dynamic> json, {required bool curated}) => Place(
    id: json['id'] as String,
    label: json['name'] as String,
    lat: (json['lat'] as num).toDouble(),
    lng: (json['lng'] as num).toDouble(),
    subs: (json['subs'] as List).cast<String>(),
    curated: curated,
    verified: !curated || json['verified'] == true,
    local: json['local'] as String?,
    namePl: json['namePl'] as String?,
    score: (json['score'] as num?)?.toInt() ?? 0,
    descPl: json['descPl'] as String?,
    descEn: json['descEn'] as String?,
    tipPl: json['tipPl'] as String?,
    tipEn: json['tipEn'] as String?,
    address: json['address'] as String?,
    hours: json['hours'] as String?,
    web: json['web'] as String?,
    phone: json['phone'] as String?,
    wikiPl: json['wikiPl'] as String?,
    wikiEn: json['wikiEn'] as String?,
  );

  final String id;
  final String label;
  final double lat;
  final double lng;
  final List<String> subs;

  /// Miejsce dodane ręcznie, z naszym opisem i wskazówką.
  final bool curated;

  /// Czy położenie zostało potwierdzone w OpenStreetMap.
  final bool verified;
  final String? local;
  final String? namePl;
  final int score;
  final String? descPl;
  final String? descEn;
  final String? tipPl;
  final String? tipEn;
  final String? address;
  final String? hours;
  final String? web;
  final String? phone;
  final String? wikiPl;
  final String? wikiEn;

  String name(String lang) => lang == 'pl' ? (namePl ?? label) : label;
  String? desc(String lang) => lang == 'pl' ? (descPl ?? descEn) : descEn;
  String? tip(String lang) => lang == 'pl' ? tipPl : tipEn;
  String? wiki(String lang) => lang == 'pl' ? (wikiPl ?? wikiEn) : (wikiEn ?? wikiPl);

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        [label, local, namePl].any((n) => n != null && n.toLowerCase().contains(q));
  }
}

/// Wybrany punkt startu trasy.
class StartPoint {
  const StartPoint({required this.lat, required this.lng, required this.name});

  final double lat;
  final double lng;
  final String name;
}

/// Dojście ulicami między dwoma przystankami.
class StreetLeg {
  const StreetLeg({required this.meters, required this.minutes, required this.points});

  factory StreetLeg.fromJson(Map<String, dynamic> json) => StreetLeg(
    meters: (json['m'] as num).toDouble(),
    minutes: (json['t'] as num).toDouble(),
    points: [
      for (final p in json['p'] as List) [for (final v in p as List) (v as num).toDouble()],
    ],
  );

  final double meters;
  final double minutes;

  /// Kolejne punkty drogi jako [długość, szerokość], tak jak w GeoJSON.
  final List<List<double>> points;

  Map<String, dynamic> toJson() => {'m': meters.round(), 't': (minutes * 10).round() / 10, 'p': points};
}

/// Ułożona trasa: punkt startu i miejsca w kolejności zwiedzania.
class TripRoute {
  const TripRoute({
    required this.stops,
    required this.lat,
    required this.lng,
    required this.fromMe,
    required this.discovered,
    this.startName,
    this.streets,
  });

  factory TripRoute.fromJson(Map<String, dynamic> json) => TripRoute(
    stops: (json['stops'] as List).cast<String>(),
    lat: (json['lat'] as num).toDouble(),
    lng: (json['lng'] as num).toDouble(),
    fromMe: json['fromMe'] as bool,
    discovered: json['discovered'] as bool,
    startName: json['startName'] as String?,
    streets: json['streets'] == null
        ? null
        : [for (final l in json['streets'] as List) StreetLeg.fromJson(l as Map<String, dynamic>)],
  );

  final List<String> stops;
  final double lat;
  final double lng;

  /// Start w miejscu, w którym był użytkownik (inaczej: w punkcie [startName]).
  final bool fromMe;

  /// Miejsca dobrała aplikacja (inaczej: pochodzą z planu).
  final bool discovered;
  final String? startName;

  /// Prawdziwe dojścia, po jednym na przystanek. Null, dopóki nie uda się ich pobrać.
  final List<StreetLeg>? streets;

  /// Po usunięciu przystanku dojścia trzeba pobrać od nowa.
  TripRoute without(String id) => _copy(
    stops: [
      for (final s in stops)
        if (s != id) s,
    ],
  );

  TripRoute withStreets(List<StreetLeg> legs) => _copy(stops: stops, streets: legs);

  TripRoute _copy({required List<String> stops, List<StreetLeg>? streets}) => TripRoute(
    stops: stops,
    lat: lat,
    lng: lng,
    fromMe: fromMe,
    discovered: discovered,
    startName: startName,
    streets: streets,
  );

  Map<String, dynamic> toJson() => {
    'stops': stops,
    'lat': lat,
    'lng': lng,
    'fromMe': fromMe,
    'discovered': discovered,
    if (startName != null) 'startName': startName,
    if (streets != null) 'streets': [for (final l in streets!) l.toJson()],
  };
}

class Trip {
  Trip({
    required this.id,
    required this.name,
    required this.cityId,
    required this.created,
    Set<String>? subs,
    Set<String>? plan,
    Set<String>? visited,
    this.route,
  }) : subs = subs ?? {},
       plan = plan ?? {},
       visited = visited ?? {};

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    name: json['name'] as String,
    cityId: json['city'] as String,
    created: DateTime.fromMillisecondsSinceEpoch(json['created'] as int),
    subs: (json['subs'] as List).cast<String>().toSet(),
    plan: (json['plan'] as List).cast<String>().toSet(),
    visited: (json['visited'] as List).cast<String>().toSet(),
    // Podróże zapisane w wersji 0.1 nie mają trasy.
    route: json['route'] == null ? null : TripRoute.fromJson(json['route'] as Map<String, dynamic>),
  );

  final String id;
  String name;
  final String cityId;
  final DateTime created;

  /// Zaznaczone zainteresowania: decydują, co widać w trybie Odkrywaj.
  final Set<String> subs;

  /// Miejsca wybrane do planu.
  final Set<String> plan;

  /// Miejsca z planu, w których użytkownik już był.
  final Set<String> visited;

  TripRoute? route;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'city': cityId,
    'created': created.millisecondsSinceEpoch,
    'subs': subs.toList(),
    'plan': plan.toList(),
    'visited': visited.toList(),
    if (route != null) 'route': route!.toJson(),
  };
}
