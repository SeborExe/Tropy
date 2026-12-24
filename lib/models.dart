/// Dane, z których korzysta aplikacja: kategorie, miasta, miejsca i podróże.
library;

import 'dart:math';

import 'day_planner.dart' show Pace;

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

/// Podkategoria figurek do odnajdywania. Znalezione nie zaśmiecają planu.
const dwarfSub = 'dwarf';

/// Prostokąt na mapie, w stopniach.
class CityBox {
  const CityBox(this.south, this.west, this.north, this.east);

  static CityBox? tryParse(Object? json) {
    if (json is! List) return null;
    final v = [for (final n in json.cast<num>()) n.toDouble()];
    return CityBox(v[0], v[1], v[2], v[3]);
  }

  final double south;
  final double west;
  final double north;
  final double east;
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
    required this.box,
    required this.megabytes,
    this.detail,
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
      box: CityBox.tryParse(json['bbox'])!,
      detail: CityBox.tryParse(json['detail']),
      megabytes: json['mb'] as int,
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

  /// Granice miasta i, w największych miastach, mniejszy obszar z dokładną mapą offline.
  final CityBox box;
  final CityBox? detail;

  /// Orientacyjny rozmiar mapy offline.
  final int megabytes;

  String name(String lang) => lang == 'pl' ? pl : en;
  String country(String lang) => lang == 'pl' ? countryPl : countryEn;
  String tag(String lang) => lang == 'pl' ? tagPl : tagEn;

  /// Szuka po nazwie miasta i kraju w obu językach.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return [pl, en, native, countryPl, countryEn].any((name) => name.toLowerCase().contains(q));
  }
}

/// Zdjęcie z Wikimedia Commons z podpisem, którego wymaga licencja.
class PhotoInfo {
  const PhotoInfo({required this.path, required this.by, required this.license});

  /// Ścieżka po /wikipedia/commons/, zdjęcie szerokie na 960 pikseli.
  final String path;
  final String by;
  final String license;

  /// Mała wersja do list. Zdjęcia węższe niż 960 pikseli mają tylko oryginał.
  String get small => path.replaceFirst('/960px-', '/330px-');

  /// Strona zdjęcia: autor, licencja i oryginał.
  Uri get page {
    final parts = path.split('/');
    return Uri.parse('https://commons.wikimedia.org/wiki/File:${parts.first == 'thumb' ? parts[3] : parts.last}');
  }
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
    this.fame = 0,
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
    this.photo,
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
    fame: (json['fame'] as num?)?.toInt() ?? 0,
    descPl: json['descPl'] as String?,
    descEn: json['descEn'] as String?,
    tipPl: json['tipPl'] as String?,
    tipEn: json['tipEn'] as String?,
    address: json['address'] as String?,
    hours: json['hours'] as String?,
    web: json['web'] as String?,
    phone: json['phone'] as String?,
    photo: json['img'] == null
        ? null
        : PhotoInfo(path: json['img'] as String, by: json['imgBy'] as String, license: json['imgLic'] as String),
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
  /// Jak kompletny jest opis w OpenStreetMap.
  final int score;

  /// Liczba stron o tym miejscu w różnych Wikipediach.
  final int fame;
  final String? descPl;
  final String? descEn;
  final String? tipPl;
  final String? tipEn;
  final String? address;
  final String? hours;
  final String? web;
  final String? phone;
  final PhotoInfo? photo;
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

  /// Czy ma ten sam start i te same przystanki w tej samej kolejności.
  bool sameWay(TripRoute other) =>
      lat == other.lat &&
      lng == other.lng &&
      stops.length == other.stops.length &&
      stops.indexed.every((e) => other.stops[e.$1] == e.$2);

  TripRoute withStreets(List<StreetLeg>? legs) => _copy(stops: stops, streets: legs);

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

/// Średnia ocen miejsca od wszystkich użytkowników.
class PlaceRating {
  const PlaceRating({required this.count, required this.average, this.photo, this.photoBy});

  final int count;
  final double average;

  /// Zdjęcie z jednej z opinii (ścieżka w zasobniku) i pseudonim autora.
  final String? photo;
  final String? photoBy;

  /// Średnia ostrożna: pojedyncza piątka nie wygrywa z setką ocen 4,7.
  double get fair => (average * count + 3.7 * 5) / (count + 5);
}

String newUuid() {
  final random = Random.secure();
  final b = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final hex = [for (final v in b) v.toRadixString(16).padLeft(2, '0')].join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Głos na miejsce we wspólnej podróży. Kolejność odpowiada numerom w bazie.
enum Vote {
  none(0),
  no(0),
  want(1),
  must(3);

  const Vote(this.weight);

  /// Ile znaczy przy układaniu planu.
  final int weight;

  static Vote of(num index) => values[index.toInt().clamp(0, values.length - 1)];
}

/// Głosy innej osoby z podróży.
class FriendVotes {
  const FriendVotes({required this.id, required this.nick, required this.votes});

  factory FriendVotes.fromJson(Map<String, dynamic> json) => FriendVotes(
    id: json['id'] as String,
    nick: json['nick'] as String,
    votes: {
      for (final MapEntry(:key, :value) in (json['votes'] as Map).entries)
        // Z serwera głos przychodzi razem z czasem.
        key as String: Vote.of(value is List ? value.first as num : value as num),
    },
  );

  final String id;
  final String nick;
  final Map<String, Vote> votes;

  Map<String, dynamic> toJson() => {
    'id': id,
    'nick': nick,
    'votes': {for (final MapEntry(:key, :value) in votes.entries) key: value.index},
  };
}

/// Podróż. Każda zmiana ma swój czas, dzięki czemu wersje z kilku telefonów da się połączyć:
/// przy każdym miejscu, nazwie i trasie wygrywa zmiana nowsza.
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
    String? uid,
    int? nameTime,
    int? routeTime,
    Map<String, int>? times,
    this.needsSync = true,
    this.synced = false,
    this.code,
    List<String>? members,
    this.dayCount = 0,
    this.firstDay,
    this.daysTime = 0,
    Map<String, int>? dayOf,
    Map<String, (Vote, int)>? myVotes,
    this.votesDirty = false,
    this.friends = const [],
    this.pace = Pace.normal,
    this.meals = 2,
  }) : subs = subs ?? {},
       plan = plan ?? {},
       visited = visited ?? {},
       uid = uid ?? newUuid(),
       nameTime = nameTime ?? created.millisecondsSinceEpoch,
       routeTime = routeTime ?? (route == null ? 0 : created.millisecondsSinceEpoch),
       times = times ?? {},
       members = members ?? const [],
       dayOf = dayOf ?? {},
       myVotes = myVotes ?? {} {
    // Podróże z wersji 0.3 nie mają czasów zmian.
    for (final id in {...this.plan, ...this.visited}) {
      this.times.putIfAbsent(id, () => created.millisecondsSinceEpoch);
    }
  }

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
    uid: json['uid'] as String?,
    nameTime: json['nameTime'] as int?,
    routeTime: json['routeTime'] as int?,
    times: (json['times'] as Map?)?.cast<String, int>(),
    needsSync: json['needsSync'] as bool? ?? true,
    synced: json['synced'] as bool? ?? false,
    code: json['code'] as String?,
    members: (json['members'] as List?)?.cast<String>(),
    // Podział na dni jest od wersji 0.8.
    dayCount: json['dayCount'] as int? ?? 0,
    firstDay: DateTime.tryParse(json['firstDay'] as String? ?? ''),
    daysTime: json['daysTime'] as int? ?? 0,
    dayOf: (json['dayOf'] as Map?)?.cast<String, int>(),
    // Głosowanie jest od wersji 0.10.
    myVotes: _votes(json['myVotes'] as Map?),
    votesDirty: json['votesDirty'] as bool? ?? false,
    pace: Pace.values.asNameMap()[json['pace']] ?? Pace.normal,
    meals: json['meals'] as int? ?? 2,
    friends: [
      for (final f in (json['friends'] as List? ?? const []).cast<Map<String, dynamic>>()) FriendVotes.fromJson(f),
    ],
  );

  static Map<String, (Vote, int)> _votes(Map<dynamic, dynamic>? json) => {
    for (final MapEntry(:key, :value) in (json ?? const {}).entries)
      key as String: (Vote.of((value as List)[0] as num), (value[1] as num).toInt()),
  };

  /// Podróż pobrana z serwera.
  factory Trip.fromDoc(String uid, Map<String, dynamic> doc) => Trip(
    id: uid,
    uid: uid,
    name: doc['name'] as String,
    cityId: doc['city'] as String,
    created: DateTime.fromMillisecondsSinceEpoch((doc['created'] as num).toInt()),
    nameTime: 0,
    needsSync: false,
  )..merge(doc);

  final String id;
  String name;
  final String cityId;
  final DateTime created;

  /// Zaznaczone zainteresowania: decydują, co widać w zakładce Miejsca.
  final Set<String> subs;

  /// Miejsca wybrane do planu.
  final Set<String> plan;

  /// Miejsca z planu, w których użytkownik już był.
  final Set<String> visited;

  TripRoute? route;

  /// Identyfikator na serwerze.
  String uid;
  int nameTime;
  int routeTime;

  /// Kiedy ostatnio zmieniono każde miejsce, także te usunięte z planu.
  final Map<String, int> times;

  /// Liczba dni podróży. Zero: plan nie jest podzielony na dni.
  int dayCount;

  /// Data pierwszego dnia, jeśli użytkownik ją podał.
  DateTime? firstDay;
  int daysTime;

  /// Dzień (od 1) przypisany miejscom z planu. Czytaj przez [dayFor].
  final Map<String, int> dayOf;

  /// Moje głosy z czasem oddania. Czytaj przez [voteOf].
  final Map<String, (Vote, int)> myVotes;

  /// Czy są głosy, których nie ma jeszcze na serwerze.
  bool votesDirty;

  /// Głosy pozostałych osób, ostatnio pobrane z serwera.
  List<FriendVotes> friends;

  /// Tempo i limit posiłków przy układaniu dni. Każdy telefon ma swoje.
  Pace pace;
  int meals;

  Vote voteOf(String placeId) => myVotes[placeId]?.$1 ?? Vote.none;

  void vote(String placeId, Vote value) {
    myVotes[placeId] = (value, _next(myVotes[placeId]?.$2 ?? 0));
    votesDirty = true;
    voteRevision++;
  }

  /// Rośnie z każdym moim głosem.
  int voteRevision = 0;

  Map<String, List<int>> votesDoc() => {
    for (final MapEntry(:key, :value) in myVotes.entries) key: [value.$1.index, value.$2],
  };

  /// Przyjmuje głosy z serwera. Swoje, np. z drugiego telefonu, łączy według czasu.
  void mergeVotes(List<Map<String, dynamic>> voters, String? me) {
    friends = [
      for (final v in voters)
        if (v['id'] != me) FriendVotes.fromJson(v),
    ];
    for (final v in voters) {
      if (v['id'] != me) continue;
      for (final MapEntry(:key, :value) in _votes(v['votes'] as Map).entries) {
        if (value.$2 > (myVotes[key]?.$2 ?? 0)) myVotes[key] = value;
      }
    }
  }

  bool needsSync;

  /// Czy podróż jest już na serwerze.
  bool synced;

  /// Kod zaproszenia, gdy podróż jest udostępniona.
  String? code;
  List<String> members;

  /// Rośnie przy każdej lokalnej zmianie.
  int revision = 0;

  int _next(int previous) => max(DateTime.now().millisecondsSinceEpoch, previous + 1);

  void _changed() {
    needsSync = true;
    revision++;
  }

  /// Zapisuje czas zmiany miejsca. Wywołaj po zmianie [plan] lub [visited].
  void stamp(String placeId) {
    times[placeId] = _next(times[placeId] ?? 0);
    _changed();
  }

  void stampName() {
    nameTime = _next(nameTime);
    _changed();
  }

  void stampDays() {
    daysTime = _next(daysTime);
    _changed();
  }

  /// Dzień miejsca albo null, gdy nie ma go w planie lub nie ma dnia.
  int? dayFor(String placeId) {
    final day = dayOf[placeId];
    return day != null && day <= dayCount && plan.contains(placeId) ? day : null;
  }

  /// Data dnia o numerze [day], liczonym od 1.
  DateTime? dateOf(int day) {
    final first = firstDay;
    // Przez konstruktor, a nie dodawanie 24 godzin, bo zmiana czasu przesunęłaby datę.
    return first == null ? null : DateTime(first.year, first.month, first.day + day - 1);
  }

  static String _isoDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void stampRoute() {
    routeTime = _next(routeTime);
    _changed();
  }

  /// Odłącza podróż od konta: zostaje tylko w telefonie.
  void detach() {
    uid = newUuid();
    synced = false;
    needsSync = true;
    code = null;
    members = const [];
    friends = const [];
    votesDirty = myVotes.isNotEmpty;
  }

  /// Wersja dla serwera, bez pobranych ulic, bo każdy telefon pobiera je sam.
  Map<String, dynamic> toDoc() => {
    'name': name,
    'nt': nameTime,
    'city': cityId,
    'created': created.millisecondsSinceEpoch,
    'subs': subs.toList(),
    'marks': {
      for (final MapEntry(key: id, value: time) in times.entries)
        id: [
          visited.contains(id)
              ? 2
              : plan.contains(id)
              ? 1
              : 0,
          time,
          if (plan.contains(id) && dayOf[id] != null) dayOf[id],
        ],
    },
    // Podróż bez podziału na dni wygląda dla serwera tak jak dawniej.
    if (daysTime > 0) ...{
      'days': {'n': dayCount, 'from': firstDay == null ? null : _isoDate(firstDay!)},
      'dt': daysTime,
    },
    'route': route?.withStreets(null).toJson(),
    'rt': routeTime,
  };

  /// Przyjmuje nowsze zmiany z serwera, nie ruszając nowszych zmian w telefonie.
  void merge(Map<String, dynamic> doc) {
    final nt = (doc['nt'] as num).toInt();
    if (nt >= nameTime) {
      nameTime = nt;
      name = doc['name'] as String;
      subs
        ..clear()
        ..addAll((doc['subs'] as List).cast<String>());
    }
    for (final MapEntry(key: id, value: mark) in (doc['marks'] as Map).cast<String, List<dynamic>>().entries) {
      final time = (mark[1] as num).toInt();
      final known = times[id] ?? 0;
      if (time < known) continue;
      times[id] = time;
      if (mark.length > 2) {
        dayOf[id] = (mark[2] as num).toInt();
      } else if (time > known) {
        // Ta sama zmiana bez numeru dnia pochodzi z bazy, która jeszcze nie zna dni.
        dayOf.remove(id);
      }
      final value = (mark[0] as num).toInt();
      value >= 1 ? plan.add(id) : plan.remove(id);
      value == 2 ? visited.add(id) : visited.remove(id);
    }
    final dt = (doc['dt'] as num? ?? 0).toInt();
    if (doc['days'] case final Map<dynamic, dynamic> days when dt >= daysTime) {
      daysTime = dt;
      dayCount = (days['n'] as num).toInt();
      firstDay = DateTime.tryParse(days['from'] as String? ?? '');
    }
    final rt = (doc['rt'] as num).toInt();
    if (rt > routeTime || (rt == routeTime && route == null)) {
      routeTime = rt;
      final fresh = doc['route'] == null ? null : TripRoute.fromJson((doc['route'] as Map).cast<String, dynamic>());
      // Ten sam układ przystanków: zachowujemy pobrane już ulice.
      final same = fresh != null && route != null && fresh.sameWay(route!);
      route = same ? fresh.withStreets(route!.streets) : fresh;
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'city': cityId,
    'created': created.millisecondsSinceEpoch,
    'subs': subs.toList(),
    'plan': plan.toList(),
    'visited': visited.toList(),
    if (route != null) 'route': route!.toJson(),
    'uid': uid,
    'nameTime': nameTime,
    'routeTime': routeTime,
    'times': times,
    'needsSync': needsSync,
    'synced': synced,
    if (code != null) 'code': code,
    if (members.isNotEmpty) 'members': members,
    if (daysTime > 0) ...{
      'dayCount': dayCount,
      if (firstDay != null) 'firstDay': _isoDate(firstDay!),
      'daysTime': daysTime,
      'dayOf': dayOf,
    },
    if (pace != Pace.normal) 'pace': pace.name,
    if (meals != 2) 'meals': meals,
    if (myVotes.isNotEmpty) ...{'myVotes': votesDoc(), 'votesDirty': votesDirty},
    if (friends.isNotEmpty) 'friends': [for (final f in friends) f.toJson()],
  };
}
