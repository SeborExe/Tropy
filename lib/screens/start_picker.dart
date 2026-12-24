import 'dart:async';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../route_planner.dart';
import '../street_router.dart';

/// Dalej od centrum miasta niż tyle metrów trasa nie może się zaczynać.
const cityRadius = 45000.0;

/// Wybór punktu startu: przesuwaniem mapy pod znacznikiem albo wyszukiwaniem.
class StartPicker extends StatefulWidget {
  const StartPicker({super.key, required this.state, required this.city, this.initial});

  final AppState state;
  final City city;
  final StartPoint? initial;

  @override
  State<StartPicker> createState() => _StartPickerState();
}

class _StartPickerState extends State<StartPicker> {
  final _text = TextEditingController();
  MapLibreMapController? _map;
  late LatLng _at = LatLng(widget.initial?.lat ?? widget.city.lat, widget.initial?.lng ?? widget.city.lng);

  /// Wynik wyszukiwania, na którym stoi mapa. Znika po ręcznym przesunięciu.
  late StartPoint? _named = widget.initial;
  List<StartPoint> _found = const [];
  bool _searching = false;
  bool _failed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Nasze miejsca podpowiadamy od razu, bez internetu.
  void _suggest(String text) {
    final lang = widget.state.lang;
    setState(() {
      _failed = false;
      _found = text.trim().length < 2
          ? const []
          : [
              for (final p in widget.state.catalog.placesIn(widget.city.id).where((p) => p.matches(text)).take(4))
                StartPoint(lat: p.lat, lng: p.lng, name: p.name(lang)),
            ];
    });
  }

  Future<void> _search(String text) async {
    if (text.trim().isEmpty || _searching) return;
    setState(() => _searching = true);
    try {
      final found = await const AddressSearch().find(text.trim(), widget.city);
      if (!mounted) return;
      setState(() {
        _found = [..._found.take(3), ...found];
        _failed = _found.isEmpty;
      });
    } on Object catch (e) {
      debugPrint('Adres: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _choose(StartPoint point) {
    FocusScope.of(context).unfocus();
    _text.text = point.name;
    setState(() {
      _named = point;
      _at = LatLng(point.lat, point.lng);
      _found = const [];
    });
    unawaited(_map?.animateCamera(CameraUpdate.newLatLngZoom(_at, 16)) ?? Future<void>.value());
  }

  void _moved() {
    final target = _map?.cameraPosition?.target;
    if (target == null) return;
    final named = _named;
    setState(() {
      _at = target;
      if (named != null && distanceMeters(named.lat, named.lng, target.latitude, target.longitude) > 30) {
        _named = null;
        _text.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final scheme = Theme.of(context).colorScheme;
    final far = distanceMeters(_at.latitude, _at.longitude, widget.city.lat, widget.city.lng) > cityRadius;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: Text(s.chooseStart)),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _text,
                textInputAction: TextInputAction.search,
                onChanged: _suggest,
                onSubmitted: _search,
                decoration: InputDecoration(
                  hintText: s.searchAddress,
                  isDense: true,
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : IconButton(
                          tooltip: s.search,
                          icon: const Icon(Icons.search),
                          onPressed: () => _search(_text.text),
                        ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: MapLibreMap(
                      styleString: widget.state.offline.style(
                        widget.city.id,
                        dark: Theme.of(context).brightness == Brightness.dark,
                      ),
                      initialCameraPosition: CameraPosition(target: _at, zoom: widget.initial == null ? 12 : 15),
                      onMapCreated: (controller) => _map = controller,
                      trackCameraPosition: true,
                      onCameraIdle: _moved,
                      tiltGesturesEnabled: false,
                      rotateGesturesEnabled: false,
                      attributionEnabled: false,
                    ),
                  ),
                  // Czubek znacznika wskazuje dokładnie środek mapy.
                  IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 48),
                        child: Icon(
                          Icons.place,
                          size: 52,
                          color: hexColor('#C2263A'),
                          shadows: const [Shadow(color: Colors.white, blurRadius: 6)],
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    right: 6,
                    bottom: 4,
                    child: Text(
                      'OpenFreeMap © OpenMapTiles Data from OpenStreetMap',
                      style: TextStyle(
                        fontSize: 9,
                        color: Color(0xFF333333),
                        backgroundColor: Color(0xCCFFFFFF),
                      ),
                    ),
                  ),
                  if (_found.isNotEmpty || _failed)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: Material(
                        elevation: 6,
                        color: scheme.surfaceContainerHigh,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 300),
                          child: ListView(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            children: [
                              if (_failed) ListTile(title: Text(s.searchFailed)),
                              for (final p in _found)
                                ListTile(
                                  leading: const Icon(Icons.place_outlined),
                                  title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  onTap: () => _choose(p),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(far ? s.tooFar(widget.city.name(widget.state.lang)) : (_named?.name ?? s.moveMap)),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: far
                        ? null
                        : () => Navigator.of(context).pop(
                            StartPoint(lat: _at.latitude, lng: _at.longitude, name: _named?.name ?? s.mapPoint),
                          ),
                    child: Text(s.startHere),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
