import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../geojson.dart';
import '../look.dart';
import '../models.dart';
import '../route_builder.dart';
import '../route_planner.dart';
import '../street_router.dart';
import 'account.dart';
import 'interests_screen.dart';
import 'place_sheet.dart';
import 'place_thumb.dart';
import 'route_sheet.dart';
import 'route_view.dart';
import 'share.dart';
import 'start_picker.dart';

const _foundSource = 'found';
const _planSource = 'plan';
const _meSource = 'me';
const _routeSource = 'route';
const _clusterLayer = 'found-clusters';
const _foundLayer = 'found-points';
const _planLayer = 'plan-points';
const _stopLayer = 'route-stops';

/// Wysokość panelu po otwarciu, jako część ekranu.
const _sheetSize = 0.46;

enum _Tab { places, plan, route }

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapLibreMapController? _map;
  final _sheet = DraggableScrollableController();
  bool _styleReady = false;
  bool _syncing = false;
  bool _syncAgain = false;

  _Tab _tab = _Tab.places;
  bool _searching = false;
  bool _routing = false;
  RouteOptions? _options;

  /// Miejsca z poprzednich propozycji: „Inna trasa” ma pokazać coś nowego.
  final Set<String> _proposed = {};

  /// Trasa, dla której ostatnio pytaliśmy o ulice, i czy się nie udało.
  TripRoute? _asked;
  bool _streetsFailed = false;
  bool _nearest = false;
  bool _topRated = false;
  Timer? _shared;
  String _query = '';
  String? _category;
  Position? _me;
  StreamSubscription<Position>? _following;
  bool _locating = false;

  AppState get _state => widget.state;
  Trip get _trip => widget.trip;

  @override
  void initState() {
    super.initState();
    _state.addListener(_changed);
    unawaited(_state.cloud.loadRatings(_trip.cityId));
    unawaited(_state.cloud.syncTrip(_trip));
    // Wspólna podróż: co pół minuty sprawdzamy, co zmienili inni.
    _shared = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_trip.code != null || _trip.members.length > 1) unawaited(_state.cloud.syncTrip(_trip));
    });
  }

  @override
  void dispose() {
    _state.removeListener(_changed);
    _shared?.cancel();
    unawaited(_following?.cancel());
    _sheet.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    unawaited(_syncMap());
    unawaited(_loadStreets());
  }

  void _update(VoidCallback change) {
    setState(change);
    unawaited(_syncMap());
  }

  // ---------- dane ----------

  /// Miejsca dla wybranego trybu, przed filtrem kategorii.
  List<Place> _inMode() {
    if (_tab == _Tab.places) return _state.catalog.matching(_trip.cityId, _trip.subs);
    return [
      for (final id in _trip.plan)
        if (_state.catalog.place(id) case final Place p) p,
    ];
  }

  String _categoryId(Place p) => _state.catalog.mainSub(p, _trip.subs).categoryId;

  List<Place> _visible(List<Place> inMode) => [
    for (final p in inMode)
      if ((_category == null || _categoryId(p) == _category) && _state.catalog.matchesQuery(p, _query)) p,
  ];

  double? _distance(Place p) {
    final me = _me;
    return me == null ? null : Geolocator.distanceBetween(me.latitude, me.longitude, p.lat, p.lng);
  }

  // ---------- mapa ----------

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    _styleReady = false;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? '#FFFFFF' : '#15141A';
    const empty = {'type': 'FeatureCollection', 'features': <Object>[]};
    SymbolLayerProperties label(double offset) => SymbolLayerProperties(
      textField: const [Expressions.get, 'n'],
      textFont: const ['Noto Sans Regular'],
      textSize: 13,
      // Gdy pod kropką nie ma miejsca, podpis przeskakuje na inną stronę.
      textVariableAnchor: const ['top', 'bottom', 'left', 'right'],
      textRadialOffset: offset,
      textJustify: 'auto',
      textMaxWidth: 9,
      textColor: ink,
      textHaloColor: dark ? '#1F2536' : '#FFFFFF',
      textHaloWidth: 1.6,
    );
    try {
      await map.addSource(
        _foundSource,
        const GeojsonSourceProperties(
          data: empty,
          cluster: true,
          clusterRadius: 45,
          clusterMaxZoom: 14,
          clusterProperties: {
            'plan': [
              '+',
              ['get', 'p'],
            ],
          },
        ),
      );
      await map.addSource(_planSource, const GeojsonSourceProperties(data: empty));
      await map.addCircleLayer(
        _foundSource,
        _clusterLayer,
        const CircleLayerProperties(
          // Czerwona grupa zawiera coś z planu.
          circleColor: [
            Expressions.caseExpression,
            ['>', [Expressions.get, 'plan'], 0],
            '#D92638',
            '#2B2833',
          ],
          circleOpacity: 0.88,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2,
          circleRadius: [Expressions.step, [Expressions.get, 'point_count'], 16, 25, 21, 100, 27],
        ),
        filter: ['has', 'point_count'],
      );
      await map.addSymbolLayer(
        _foundSource,
        'found-counts',
        const SymbolLayerProperties(
          textField: [Expressions.get, 'point_count_abbreviated'],
          textFont: ['Noto Sans Bold'],
          textSize: 13,
          textColor: '#FFFFFF',
          textAllowOverlap: true,
        ),
        filter: ['has', 'point_count'],
        enableInteraction: false,
      );
      await map.addCircleLayer(
        _foundSource,
        _foundLayer,
        CircleLayerProperties(
          circleColor: const [Expressions.get, 'c'],
          circleRadius: const [
            Expressions.caseExpression,
            ['==', [Expressions.get, 'p'], 1],
            10,
            8,
          ],
          // Miejsca z planu mają grubą obwódkę.
          circleStrokeColor: [
            Expressions.caseExpression,
            ['==', [Expressions.get, 'p'], 1],
            ink,
            dark ? '#1F2536' : '#FFFFFF',
          ],
          circleStrokeWidth: const [
            Expressions.caseExpression,
            ['==', [Expressions.get, 'p'], 1],
            3,
            2,
          ],
        ),
        filter: [
          '!',
          ['has', 'point_count'],
        ],
      );
      await map.addSymbolLayer(
        _foundSource,
        'found-labels',
        label(1),
        minzoom: 15,
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        enableInteraction: false,
      );
      const pointColor = [
        Expressions.caseExpression,
        ['==', [Expressions.get, 'v'], 1],
        visitedColor,
        [Expressions.get, 'c'],
      ];
      // Zakładka Plan: miejsca zawsze osobno i z nazwą.
      await map.addCircleLayer(
        _planSource,
        _planLayer,
        CircleLayerProperties(
          circleColor: pointColor,
          circleRadius: 10,
          circleStrokeColor: ink,
          circleStrokeWidth: 3,
        ),
      );
      await map.addSymbolLayer(_planSource, 'plan-labels', label(1.3), enableInteraction: false);
      // Zakładka Trasa: linia, start i numery przystanków.
      await map.addSource(_routeSource, const GeojsonSourceProperties(data: empty));
      // Odcinki szybsze komunikacją: cienka linia pod dojściami.
      await map.addLineLayer(
        _routeSource,
        'route-hop',
        LineLayerProperties(lineColor: dark ? '#FFB4AB' : '#D92638', lineWidth: 2.5, lineOpacity: 0.75, lineJoin: 'round'),
        filter: [
          '==',
          ['get', 't'],
          'hop',
        ],
        enableInteraction: false,
      );
      await map.addLineLayer(
        _routeSource,
        'route-line-edge',
        LineLayerProperties(lineColor: dark ? '#1F2536' : '#FFFFFF', lineWidth: 8, lineJoin: 'round', lineCap: 'round'),
        filter: [
          '==',
          ['get', 't'],
          'line',
        ],
        enableInteraction: false,
      );
      await map.addLineLayer(
        _routeSource,
        'route-line',
        LineLayerProperties(lineColor: dark ? '#FFB4AB' : '#D92638', lineWidth: 4, lineJoin: 'round', lineCap: 'round'),
        filter: [
          '==',
          ['get', 't'],
          'line',
        ],
        enableInteraction: false,
      );
      await map.addCircleLayer(
        _routeSource,
        'route-start',
        const CircleLayerProperties(
          circleColor: '#FFFFFF',
          circleRadius: 6,
          circleStrokeColor: '#D92638',
          circleStrokeWidth: 4,
        ),
        filter: [
          '==',
          ['get', 't'],
          'start',
        ],
        enableInteraction: false,
      );
      await map.addCircleLayer(
        _routeSource,
        _stopLayer,
        CircleLayerProperties(
          circleColor: pointColor,
          circleRadius: 14,
          circleStrokeColor: ink,
          circleStrokeWidth: 2.5,
        ),
        filter: [
          '==',
          ['get', 't'],
          'stop',
        ],
      );
      await map.addSymbolLayer(
        _routeSource,
        'route-numbers',
        const SymbolLayerProperties(
          textField: [Expressions.get, 'i'],
          textFont: ['Noto Sans Bold'],
          textSize: 14,
          textColor: '#FFFFFF',
          textAllowOverlap: true,
        ),
        filter: [
          '==',
          ['get', 't'],
          'stop',
        ],
        enableInteraction: false,
      );
      await map.addSymbolLayer(
        _routeSource,
        'route-names',
        label(1.6),
        filter: [
          '==',
          ['get', 't'],
          'stop',
        ],
        enableInteraction: false,
      );
      await map.addSource(_meSource, const GeojsonSourceProperties(data: empty));
      await map.addCircleLayer(
        _meSource,
        'me-dot',
        const CircleLayerProperties(
          circleColor: '#1A73E8',
          circleRadius: 8,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
        enableInteraction: false,
      );
    } on Object catch (e) {
      debugPrint('Warstwy mapy: $e');
      return;
    }
    if (!mounted) return;
    _styleReady = true;
    await _syncMap();
    await _drawMe();
  }

  /// Niebieska kropka „tu jesteś”.
  Future<void> _drawMe() async {
    final me = _me;
    if (me == null || !_styleReady) return;
    try {
      await _map!.setGeoJsonSource(_meSource, {
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {
              'type': 'Point',
              'coordinates': [me.longitude, me.latitude],
            },
          },
        ],
      });
    } on Object catch (e) {
      debugPrint('Kropka lokalizacji: $e');
    }
  }

  /// Po pierwszym ustaleniu pozycji kropka i odległości podążają za użytkownikiem.
  void _follow() {
    _following ??= Geolocator.getPositionStream(
      locationSettings: const LocationSettings(distanceFilter: 15),
    ).listen((position) {
      if (!mounted) return;
      setState(() => _me = position);
      unawaited(_drawMe());
    }, onError: (Object e) => debugPrint('Lokalizacja: $e'));
  }

  /// Wysyła na mapę aktualne miejsca. Gdy zmiany przychodzą szybko, liczy się ostatnia.
  Future<void> _syncMap() async {
    if (!_styleReady) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        Map<String, dynamic> geo(_Tab tab) => placesGeoJson(
          _tab == tab ? _visible(_inMode()) : const <Place>[],
          _state.catalog,
          _trip,
          _state.lang,
        );
        final route = _trip.route;
        await _map!.setGeoJsonSource(_foundSource, geo(_Tab.places));
        await _map!.setGeoJsonSource(_planSource, geo(_Tab.plan));
        await _map!.setGeoJsonSource(
          _routeSource,
          _tab == _Tab.route && route != null && route.stops.isNotEmpty
              ? routeGeoJson(
                  route,
                  RouteBuilder(_state, _trip).steps(route),
                  _state.catalog,
                  _trip,
                  _state.lang,
                )
              : const {'type': 'FeatureCollection', 'features': <Object>[]},
        );
      } while (_syncAgain && mounted);
    } on Object catch (e) {
      debugPrint('Punkty na mapie: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _onMapClick(Point<double> point, LatLng _) async {
    final map = _map;
    if (map == null || !_styleReady) return;
    try {
      // Pole dotyku jest większe niż sama kropka, żeby łatwo było trafić palcem.
      final hits = await map.queryRenderedFeaturesInRect(
        Rect.fromCircle(center: Offset(point.x, point.y), radius: 14),
        [_stopLayer, _planLayer, _foundLayer, _clusterLayer],
        null,
      );
      if (!mounted || hits.isEmpty) return;
      final features = hits.cast<Map<dynamic, dynamic>>();
      Map<dynamic, dynamic> props(Map<dynamic, dynamic> f) => f['properties'] as Map<dynamic, dynamic>;
      for (final f in features) {
        final place = _state.catalog.place('${props(f)['pid']}');
        if (place != null) {
          _open(place);
          return;
        }
      }
      final cluster = features.first;
      final id = (props(cluster)['cluster_id'] as num?)?.toInt();
      if (id == null) return;
      final at = ((cluster['geometry'] as Map)['coordinates'] as List).cast<num>();
      final zoom = await map.getClusterExpansionZoom(_foundSource, id);
      await map.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(at[1].toDouble(), at[0].toDouble()), zoom + 0.3),
      );
    } on Object catch (e) {
      debugPrint('Dotknięcie mapy: $e');
    }
  }

  /// Ustawia mapę tak, żeby punkt był nad panelem, a nie pod nim.
  void _fly(double lat, double lng, double zoom) {
    final shift = MediaQuery.sizeOf(context).height * 0.22;
    unawaited(
      _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(lat - shift * _degreesPerPixel(lat, zoom), lng), zoom)) ??
          Future<void>.value(),
    );
  }

  /// Pokazuje cały plan albo całą trasę nad panelem.
  void _fit() {
    final route = _trip.route;
    final points = <(double, double)>[
      if (_tab == _Tab.route && route != null) ...[
        (route.lat, route.lng),
        for (final id in route.stops)
          if (_state.catalog.place(id) case final Place p) (p.lat, p.lng),
      ] else if (_tab == _Tab.plan)
        for (final p in _inMode()) (p.lat, p.lng),
    ];
    if (points.isEmpty) return;
    if (points.length == 1) {
      _fly(points.first.$1, points.first.$2, 14);
      return;
    }
    final lats = points.map((p) => p.$1);
    final lngs = points.map((p) => p.$2);
    unawaited(
      _map?.animateCamera(
            CameraUpdate.newLatLngBounds(
              LatLngBounds(
                southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
                northeast: LatLng(lats.reduce(max), lngs.reduce(max)),
              ),
              left: 56,
              top: 56,
              right: 56,
              bottom: MediaQuery.sizeOf(context).height * _sheetSize,
            ),
          ) ??
          Future<void>.value(),
    );
  }

  /// Punkt na środku widocznej części mapy, czyli nad panelem.
  LatLng? _mapCentre() {
    final camera = _map?.cameraPosition;
    if (camera == null) return null;
    final shift = MediaQuery.sizeOf(context).height * 0.22;
    return LatLng(camera.target.latitude + shift * _degreesPerPixel(camera.target.latitude, camera.zoom), camera.target.longitude);
  }

  double _degreesPerPixel(double lat, double zoom) => 360 / (512 * pow(2, zoom)) * cos(lat * pi / 180);

  // ---------- akcje ----------

  Future<bool> _locate({bool quiet = false}) async {
    if (_locating) return false;
    setState(() => _locating = true);
    Position? found;
    try {
      if (await Geolocator.isLocationServiceEnabled()) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
          found = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(timeLimit: Duration(seconds: 15)),
          );
        }
      }
    } on Object catch (e) {
      debugPrint('Lokalizacja: $e');
    }
    if (!mounted) return false;
    setState(() {
      _locating = false;
      _me = found ?? _me;
    });
    if (found == null) {
      if (!quiet) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_state.s.noLocation)));
    } else {
      unawaited(_drawMe());
      _follow();
    }
    return found != null;
  }

  Future<void> _goToMe() async {
    if (await _locate()) _fly(_me!.latitude, _me!.longitude, 15);
  }

  Future<void> _toggleNearest(bool on) async {
    if (on && _me == null && !await _locate()) return;
    if (!mounted) return;
    setState(() {
      _nearest = on;
      if (on) _topRated = false;
    });
  }

  void _open(Place place) {
    unawaited(showPlaceSheet(context, state: _state, trip: _trip, place: place, distance: _distance(place)));
  }

  void _openFromList(Place place) {
    _fly(place.lat, place.lng, 16);
    _open(place);
  }

  void _show(_Tab tab) {
    _update(() {
      _tab = tab;
      _category = null;
      _query = '';
      _searching = false;
    });
    _fit();
    // Wejście na zakładkę ponawia nieudane pobieranie.
    if (tab == _Tab.route) unawaited(_loadStreets(retry: true));
  }

  Future<void> _askRoute([StartPoint? start]) async {
    final options = await showRouteSheet(
      context,
      state: _state,
      city: _state.catalog.city(_trip.cityId)!,
      start: start,
      planned: RouteBuilder(_state, _trip).unvisitedPlan().length,
      last: _options,
    );
    if (options != null && mounted) await _makeRoute(options);
  }

  Future<void> _makeRoute(RouteOptions options, {bool another = false}) async {
    if (_routing) return;
    if (another) {
      _proposed.addAll(_trip.route?.stops ?? const []);
    } else {
      _proposed.clear();
    }
    final s = _state.s;
    final city = _state.catalog.city(_trip.cityId)!;
    void say(String message) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    double fromCity(double lat, double lng) => distanceMeters(lat, lng, city.lat, city.lng);

    _options = options;
    _update(() {
      _tab = _Tab.route;
      _routing = true;
    });
    try {
      String? note;
      LatLng? start;
      final chosen = options.start;
      if (!options.fromMe && chosen != null) {
        start = LatLng(chosen.lat, chosen.lng);
      } else {
        if (_me != null || await _locate(quiet: true)) {
          final me = _me!;
          if (fromCity(me.latitude, me.longitude) <= cityRadius) {
            start = LatLng(me.latitude, me.longitude);
          } else {
            note = s.farAway(city.name(_state.lang));
          }
        } else {
          note = s.startsAtMap;
        }
      }
      if (!mounted) return;
      final here = options.fromMe && start != null;
      var from = options.fromMe ? null : chosen;
      if (start == null) {
        final centre = _mapCentre();
        start = centre != null && fromCity(centre.latitude, centre.longitude) <= cityRadius
            ? centre
            : LatLng(city.lat, city.lng);
        from = StartPoint(lat: start.latitude, lng: start.longitude, name: s.startMap);
      }
      final route = await RouteBuilder(_state, _trip).build(
        RouteOptions(
          discover: options.discover,
          count: options.count,
          minutes: options.minutes,
          food: options.food,
          fromMe: here,
          start: from,
        ),
        lat: start.latitude,
        lng: start.longitude,
        // Godziny otwarcia mają sens tylko wtedy, gdy użytkownik rusza teraz.
        startAt: here ? DateTime.now() : null,
        avoid: _proposed,
      );
      if (!mounted) return;
      if (route == null) {
        say(s.noRoute);
        return;
      }
      _state.setRoute(_trip, route);
      if (note == null && route.stops.length < options.count) note = s.fewerStops;
      if (note != null) say(note);
    } on Object catch (e) {
      debugPrint('Trasa: $e');
      if (mounted) say(s.noRoute);
    } finally {
      if (mounted) {
        _update(() => _routing = false);
        if (_sheet.isAttached) {
          unawaited(
            _sheet.animateTo(_sheetSize, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
          );
        }
        _fit();
      }
    }
  }

  /// Pobiera drogę ulicami dla bieżącej trasy, jeśli jeszcze jej nie ma.
  Future<void> _loadStreets({bool retry = false}) async {
    final route = _trip.route;
    if (_tab != _Tab.route || route == null || route.stops.isEmpty || route.streets != null) return;
    if (identical(route, _asked) && !(retry && _streetsFailed)) return;
    _asked = route;
    if (_streetsFailed) setState(() => _streetsFailed = false);
    try {
      final legs = await const StreetRouter().legs([
        (route.lat, route.lng),
        for (final id in route.stops)
          if (_state.catalog.place(id) case final Place p) (p.lat, p.lng),
      ]);
      // W międzyczasie trasa mogła się zmienić: wtedy ten wynik jest już niepotrzebny.
      if (mounted && identical(_trip.route, route)) _state.setRoute(_trip, route.withStreets(legs));
    } on Object catch (e) {
      debugPrint('Ulice: $e');
      if (mounted && identical(_trip.route, route)) setState(() => _streetsFailed = true);
    }
  }

  /// Przytrzymanie mapy: trasa z tego punktu.
  void _onMapLongClick(Point<double> _, LatLng at) {
    final city = _state.catalog.city(_trip.cityId)!;
    if (_routing || distanceMeters(at.latitude, at.longitude, city.lat, city.lng) > cityRadius) return;
    unawaited(_askRoute(StartPoint(lat: at.latitude, lng: at.longitude, name: _state.s.mapPoint)));
  }

  Future<void> _openMaps(Map<String, String> query) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.https('www.google.com', '/maps/dir/', {'api': '1', ...query}),
        mode: LaunchMode.externalApplication,
      );
    } on Object catch (e) {
      debugPrint('Mapy Google: $e');
    }
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(_state.s.cannotOpen)));
  }

  void _navigate(RouteStep step) {
    final city = _state.catalog.city(_trip.cityId)!;
    final route = _trip.route!;
    unawaited(
      _openMaps({
        // Z wybranego punktu startujemy tylko do pierwszego miejsca, potem z bieżącej lokalizacji.
        if (!route.fromMe && step.place.id == route.stops.first) 'origin': '${route.lat},${route.lng}',
        'destination': mapsTarget(step.place, city),
        'travelmode': step.leg.walking ? 'walking' : 'transit',
      }),
    );
  }

  void _wholeRoute(List<RouteStep> steps) {
    final city = _state.catalog.city(_trip.cityId)!;
    final route = _trip.route!;
    // Mapy Google przyjmują do dziewięciu punktów pośrednich.
    final shown = steps.take(10).toList();
    unawaited(
      _openMaps({
        if (!route.fromMe && shown.first.place.id == route.stops.first) 'origin': '${route.lat},${route.lng}',
        'waypoints': shown.take(shown.length - 1).map((e) => mapsTarget(e.place, city)).join('|'),
        'destination': mapsTarget(shown.last.place, city),
        if (shown.every((e) => e.leg.walking)) 'travelmode': 'walking',
      }),
    );
  }

  Future<void> _rename() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(state: _state, initial: _trip.name),
    );
    if (name == null || name.trim().isEmpty) return;
    _state.rename(_trip, name.trim());
  }

  Future<void> _share() async {
    if (!await ensureAccount(context, _state) || !mounted) return;
    await showShareSheet(context, state: _state, trip: _trip);
  }

  // ---------- widok ----------

  @override
  Widget build(BuildContext context) {
    final s = _state.s;
    final city = _state.catalog.city(_trip.cityId)!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(_trip.name),
        actions: [
          IconButton(
            tooltip: s.editInterests,
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => InterestsScreen(state: _state, trip: _trip, isNew: false)),
            ),
          ),
          PopupMenuButton<VoidCallback>(
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (_state.cloud.enabled) PopupMenuItem(value: _share, child: Text(s.shareTrip)),
              PopupMenuItem(value: _rename, child: Text(s.rename)),
            ],
          ),
        ],
      ),
      // Bez tego systemowy pasek nawigacji zasłaniałby listę.
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: MapLibreMap(
                  key: ValueKey(dark),
                  styleString: mapStyle(dark),
                  initialCameraPosition: CameraPosition(target: LatLng(city.lat - 0.03, city.lng), zoom: 11),
                  onMapCreated: (controller) {
                    _styleReady = false;
                    _map = controller;
                  },
                  onStyleLoadedCallback: _onStyleLoaded,
                  onMapClick: _onMapClick,
                  onMapLongClick: _onMapLongClick,
                  featureTapsTriggersMapClick: true,
                  tiltGesturesEnabled: false,
                  trackCameraPosition: true,
                  // Informacja o źródle mapy jest stale widoczna tuż nad panelem.
                  attributionEnabled: false,
                  compassViewPosition: CompassViewPosition.topLeft,
                  compassViewMargins: const Point(12, 12),
                ),
              ),
              ListenableBuilder(
                listenable: _sheet,
                builder: (context, child) => Positioned(
                  right: 6,
                  bottom:
                      min(_sheet.isAttached ? _sheet.size : _sheetSize, _sheetSize + 0.02) * box.maxHeight + 4,
                  child: child!,
                ),
                child: _Attribution(dark: dark),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: s.myLocation,
                  onPressed: _locating ? null : _goToMe,
                  child: _locating
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location),
                ),
              ),
              DraggableScrollableSheet(
                controller: _sheet,
                initialChildSize: _sheetSize,
                minChildSize: 0.16,
                maxChildSize: 0.95,
                snap: true,
                snapSizes: const [_sheetSize],
                builder: _list,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, ScrollController scroll) {
    final s = _state.s;
    final scheme = Theme.of(context).colorScheme;
    final onRoute = _tab == _Tab.route;
    final inMode = onRoute ? const <Place>[] : _inMode();
    final present = {for (final p in inMode) _categoryId(p)};
    final places = _visible(inMode);
    if (_nearest && _me != null) {
      final far = {for (final p in places) p.id: _distance(p)!};
      places.sort((a, b) => far[a.id]!.compareTo(far[b.id]!));
    } else if (_topRated) {
      // Miejsca bez ocen zostają na końcu, w dotychczasowej kolejności.
      final rated = [for (final p in places) if (_state.rating(p.id) != null) p]
        ..sort((a, b) => _state.rating(b.id)!.fair.compareTo(_state.rating(a.id)!.fair));
      final rest = [for (final p in places) if (_state.rating(p.id) == null) p];
      places
        ..clear()
        ..addAll(rated)
        ..addAll(rest);
    }
    return Material(
      color: scheme.surface,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SegmentedButton<_Tab>(
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: _Tab.places, label: Text(s.explore)),
                      ButtonSegment(value: _Tab.plan, label: Text('${s.plan} (${_trip.plan.length})')),
                      ButtonSegment(value: _Tab.route, label: Text(s.route)),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (value) => _show(value.first),
                  ),
                ),
                if (_tab == _Tab.plan && _trip.plan.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(value: _trip.visited.length / _trip.plan.length),
                        ),
                        const SizedBox(width: 12),
                        Text(s.visitedOf(_trip.visited.length, _trip.plan.length)),
                      ],
                    ),
                  ),
                if (_searching && !onRoute)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: s.search,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: s.cancel,
                          icon: const Icon(Icons.close),
                          onPressed: () => _update(() {
                            _searching = false;
                            _query = '';
                          }),
                        ),
                        isDense: true,
                      ),
                      textInputAction: TextInputAction.search,
                      onChanged: (value) => _update(() => _query = value),
                    ),
                  ),
                if (!onRoute) SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      if (!_searching)
                        IconButton(
                          tooltip: s.search,
                          icon: const Icon(Icons.search),
                          onPressed: () {
                            setState(() => _searching = true);
                            unawaited(
                              _sheet.animateTo(
                                0.95,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              ),
                            );
                          },
                        ),
                      if (_tab == _Tab.plan && _trip.plan.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: const Icon(Icons.route, size: 18),
                            label: Text(s.planRoute),
                            onPressed: () => _askRoute(),
                          ),
                        ),
                      FilterChip(
                        avatar: const Icon(Icons.near_me_outlined, size: 18),
                        label: Text(s.nearest),
                        selected: _nearest,
                        showCheckmark: false,
                        onSelected: _toggleNearest,
                      ),
                      if (inMode.any((p) => _state.rating(p.id) != null))
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: FilterChip(
                            avatar: const Icon(Icons.star_outline, size: 18),
                            label: Text(s.topRated),
                            selected: _topRated,
                            showCheckmark: false,
                            onSelected: (on) => setState(() {
                              _topRated = on;
                              if (on) _nearest = false;
                            }),
                          ),
                        ),
                      for (final c in _state.catalog.categories)
                        if (present.contains(c.id))
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: FilterChip(
                              avatar: Icon(categoryIcon(c.id), size: 18, color: accent(c.color, Theme.of(context).brightness)),
                              label: Text(c.name(_state.lang)),
                              selected: _category == c.id,
                              showCheckmark: false,
                              onSelected: (on) => _update(() => _category = on ? c.id : null),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onRoute)
            SliverToBoxAdapter(
              child: RouteView(
                state: _state,
                trip: _trip,
                busy: _routing,
                streets: _trip.route?.streets != null
                    ? StreetStatus.ready
                    : _streetsFailed
                    ? StreetStatus.failed
                    : StreetStatus.loading,
                onRetryStreets: () => _loadStreets(retry: true),
                onCredit: () => launchUrl(
                  Uri.parse('https://www.openstreetmap.org/fixthemap'),
                  mode: LaunchMode.externalApplication,
                ),
                onPlan: () => _askRoute(),
                onAnother: _options == null ? () => _askRoute() : () => _makeRoute(_options!, another: true),
                onOpen: _openFromList,
                onNavigate: _navigate,
                onWholeRoute: _wholeRoute,
              ),
            )
          else if (places.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _tab == _Tab.plan && _trip.plan.isEmpty ? s.emptyPlan : s.nothingFound,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          SliverList.builder(itemCount: places.length, itemBuilder: (context, i) => _tile(places[i])),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Place place) {
    final s = _state.s;
    final sub = _state.catalog.mainSub(place, _trip.subs);
    final category = _state.catalog.categoryOf(sub);
    final planned = _trip.plan.contains(place.id);
    final visited = _trip.visited.contains(place.id);
    final distance = _distance(place);
    final rating = _state.rating(place.id);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      key: ValueKey(place.id),
      onTap: () => _openFromList(place),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(
          children: [
            PlaceThumb(place: place, category: category, visited: visited),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name(_state.lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(height: 1.25),
                  ),
                  const SizedBox(height: 3),
                  DefaultTextStyle.merge(
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted, height: 1.3),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (rating != null) RatingLabel(s.decimal(rating.average), rating.count),
                        Text([sub.name(_state.lang), if (distance != null) s.distance(distance)].join(' · ')),
                        if (place.curated)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified, size: 15, color: theme.colorScheme.primary),
                              const SizedBox(width: 3),
                              Text(
                                s.ourPick,
                                style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: planned ? s.inPlan : s.addToPlan,
              isSelected: planned,
              color: planned ? theme.colorScheme.primary : muted,
              icon: const Icon(Icons.bookmark_add_outlined),
              selectedIcon: Icon(Icons.bookmark, color: theme.colorScheme.primary),
              onPressed: () => _state.togglePlan(_trip, place),
            ),
          ],
        ),
      ),
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => unawaited(
      launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication),
    ),
    child: Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0x99000000) : const Color(0xB3FFFFFF),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        'OpenFreeMap © OpenMapTiles Data from OpenStreetMap',
        style: TextStyle(fontSize: 9, color: dark ? const Color(0xFFDDDDE6) : const Color(0xFF333333)),
      ),
    ),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.state, required this.initial});

  final AppState state;
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    return AlertDialog(
      title: Text(s.tripName),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: 60,
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(_text.text), child: Text(s.save)),
      ],
    );
  }
}
