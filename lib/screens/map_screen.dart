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
import 'interests_screen.dart';
import 'place_sheet.dart';

const _mapStyle = 'https://tiles.openfreemap.org/styles/liberty';
const _foundSource = 'found';
const _planSource = 'plan';
const _meSource = 'me';
const _clusterLayer = 'found-clusters';
const _foundLayer = 'found-points';
const _planLayer = 'plan-points';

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

  bool _planOnly = false;
  bool _nearest = false;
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
  }

  @override
  void dispose() {
    _state.removeListener(_changed);
    unawaited(_following?.cancel());
    _sheet.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    unawaited(_syncMap());
  }

  void _update(VoidCallback change) {
    setState(change);
    unawaited(_syncMap());
  }

  // ---------- dane ----------

  /// Miejsca dla wybranego trybu, przed filtrem kategorii.
  List<Place> _inMode() {
    if (!_planOnly) return _state.catalog.matching(_trip.cityId, _trip.subs);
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
    const empty = {'type': 'FeatureCollection', 'features': <Object>[]};
    const label = SymbolLayerProperties(
      textField: [Expressions.get, 'n'],
      textFont: ['Noto Sans Regular'],
      textSize: 12,
      textAnchor: 'top',
      textOffset: [0, 1],
      textMaxWidth: 9,
      textColor: '#1B1A20',
      textHaloColor: '#FFFFFF',
      textHaloWidth: 1.5,
    );
    try {
      await map.addSource(
        _foundSource,
        const GeojsonSourceProperties(data: empty, cluster: true, clusterRadius: 45, clusterMaxZoom: 14),
      );
      await map.addSource(_planSource, const GeojsonSourceProperties(data: empty));
      await map.addCircleLayer(
        _foundSource,
        _clusterLayer,
        const CircleLayerProperties(
          circleColor: '#2B2833',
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
        const CircleLayerProperties(
          circleColor: [Expressions.get, 'c'],
          circleRadius: 8,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2,
        ),
        filter: [
          '!',
          ['has', 'point_count'],
        ],
      );
      await map.addSymbolLayer(
        _foundSource,
        'found-labels',
        label,
        minzoom: 15,
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        enableInteraction: false,
      );
      // Miejsca z planu są większe, w ciemnej obwódce i nigdy się nie łączą w grupy.
      await map.addCircleLayer(
        _planSource,
        _planLayer,
        const CircleLayerProperties(
          circleColor: [
            Expressions.caseExpression,
            ['==', [Expressions.get, 'v'], 1],
            '#2B8A3E',
            [Expressions.get, 'c'],
          ],
          circleRadius: 11,
          circleStrokeColor: '#15141A',
          circleStrokeWidth: 3,
        ),
      );
      await map.addSymbolLayer(_planSource, 'plan-labels', label, minzoom: 12, enableInteraction: false);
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
        final visible = _visible(_inMode());
        Map<String, dynamic> geo(Iterable<Place> places) =>
            placesGeoJson(places, _state.catalog, _trip, _state.lang);
        await _map!.setGeoJsonSource(_foundSource, geo(visible.where((p) => !_trip.plan.contains(p.id))));
        await _map!.setGeoJsonSource(_planSource, geo(visible.where((p) => _trip.plan.contains(p.id))));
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
        [_planLayer, _foundLayer, _clusterLayer],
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
    final degreesPerPixel = 360 / (512 * pow(2, zoom)) * cos(lat * pi / 180);
    unawaited(
      _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(lat - shift * degreesPerPixel, lng), zoom)) ??
          Future<void>.value(),
    );
  }

  void _fitPlan() {
    final places = _inMode();
    if (places.isEmpty) return;
    if (places.length == 1) {
      _fly(places.first.lat, places.first.lng, 14);
      return;
    }
    final lats = places.map((p) => p.lat);
    final lngs = places.map((p) => p.lng);
    unawaited(
      _map?.animateCamera(
            CameraUpdate.newLatLngBounds(
              LatLngBounds(
                southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
                northeast: LatLng(lats.reduce(max), lngs.reduce(max)),
              ),
              left: 48,
              top: 72,
              right: 48,
              bottom: MediaQuery.sizeOf(context).height * 0.4,
            ),
          ) ??
          Future<void>.value(),
    );
  }

  // ---------- akcje ----------

  Future<bool> _locate() async {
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_state.s.noLocation)));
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
    if (mounted) setState(() => _nearest = on);
  }

  void _open(Place place) {
    unawaited(showPlaceSheet(context, state: _state, trip: _trip, place: place, distance: _distance(place)));
  }

  void _openFromList(Place place) {
    _fly(place.lat, place.lng, 16);
    _open(place);
  }

  Future<void> _rename() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(state: _state, initial: _trip.name),
    );
    if (name == null || name.trim().isEmpty) return;
    _trip.name = name.trim();
    _state.touch(_trip);
  }

  // ---------- widok ----------

  @override
  Widget build(BuildContext context) {
    final s = _state.s;
    final city = _state.catalog.city(_trip.cityId)!;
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
          IconButton(tooltip: s.rename, icon: const Icon(Icons.edit_outlined), onPressed: _rename),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: MapLibreMap(
              styleString: _mapStyle,
              initialCameraPosition: CameraPosition(target: LatLng(city.lat - 0.03, city.lng), zoom: 11),
              onMapCreated: (controller) => _map = controller,
              onStyleLoadedCallback: _onStyleLoaded,
              onMapClick: _onMapClick,
              featureTapsTriggersMapClick: true,
              tiltGesturesEnabled: false,
              // Informacja o źródle mapy jest stale widoczna w lewym górnym rogu.
              attributionEnabled: false,
              compassViewPosition: CompassViewPosition.topLeft,
              compassViewMargins: const Point(12, 40),
            ),
          ),
          const Positioned(left: 0, top: 0, child: _Attribution()),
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
            initialChildSize: 0.42,
            minChildSize: 0.16,
            maxChildSize: 0.95,
            snap: true,
            snapSizes: const [0.42],
            builder: _list,
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, ScrollController scroll) {
    final s = _state.s;
    final scheme = Theme.of(context).colorScheme;
    final inMode = _inMode();
    final present = {for (final p in inMode) _categoryId(p)};
    final places = _visible(inMode);
    if (_nearest && _me != null) {
      final far = {for (final p in places) p.id: _distance(p)!};
      places.sort((a, b) => far[a.id]!.compareTo(far[b.id]!));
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
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<bool>(
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: false, icon: const Icon(Icons.explore_outlined), label: Text(s.explore)),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.bookmark_outline),
                        label: Text('${s.plan} (${_trip.plan.length})'),
                      ),
                    ],
                    selected: {_planOnly},
                    onSelectionChanged: (value) {
                      _update(() {
                        _planOnly = value.first;
                        _category = null;
                      });
                      if (_planOnly) _fitPlan();
                    },
                  ),
                ),
                if (_planOnly && _trip.plan.isNotEmpty)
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: s.search,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    textInputAction: TextInputAction.search,
                    onTap: () => unawaited(
                      _sheet.animateTo(0.95, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                    ),
                    onChanged: (value) => _update(() => _query = value),
                  ),
                ),
                SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      FilterChip(
                        avatar: const Icon(Icons.near_me_outlined, size: 18),
                        label: Text(s.nearest),
                        selected: _nearest,
                        showCheckmark: false,
                        onSelected: _toggleNearest,
                      ),
                      for (final c in _state.catalog.categories)
                        if (present.contains(c.id))
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: FilterChip(
                              avatar: Icon(categoryIcon(c.id), size: 18, color: hexColor(c.color)),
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
          if (places.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _planOnly && _trip.plan.isEmpty ? s.emptyPlan : s.nothingFound,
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
    return ListTile(
      key: ValueKey(place.id),
      leading: CircleAvatar(
        backgroundColor: hexColor(category.color),
        foregroundColor: Colors.white,
        child: Icon(visited ? Icons.check : categoryIcon(category.id), size: 20),
      ),
      title: Text(place.name(_state.lang), maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          sub.name(_state.lang),
          if (place.curated) s.ourPick,
          if (distance != null) s.distance(distance),
        ].join(' · '),
      ),
      trailing: IconButton(
        tooltip: planned ? s.inPlan : s.addToPlan,
        isSelected: planned,
        icon: const Icon(Icons.bookmark_add_outlined),
        selectedIcon: const Icon(Icons.bookmark),
        onPressed: () => _state.togglePlan(_trip, place),
      ),
      onTap: () => _openFromList(place),
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => unawaited(
      launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication),
    ),
    child: Container(
      color: const Color(0xCCFFFFFF),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: const Text(
        'OpenFreeMap © OpenMapTiles Data from OpenStreetMap',
        style: TextStyle(fontSize: 10, color: Color(0xFF333333)),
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
