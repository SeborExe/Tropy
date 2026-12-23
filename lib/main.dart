import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'backend.dart';
import 'catalog.dart';
import 'config.dart';
import 'look.dart';
import 'photo.dart';
import 'screens/home_screen.dart';
import 'strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    // Serwer map prosi, żeby aplikacje się przedstawiały.
    await setHttpHeaders({'User-Agent': 'Tropy/0.6 (Android)'});
  } on Object catch (e) {
    debugPrint('User-Agent: $e');
  }
  runApp(TropyApp(state: _load()));
}

Future<AppState> _load() async {
  Backend? backend;
  try {
    backend = await SupabaseBackend.start(supabaseUrl, supabaseKey, googleClientId);
  } on Object catch (e) {
    // Bez serwera aplikacja działa dalej, tylko bez ocen.
    debugPrint('Supabase: $e');
  }
  final state = AppState(await Catalog.load(all: false), await SharedPreferences.getInstance(), backend);
  unawaited(state.cloud.restore());
  unawaited(PhotoImage.prune());
  unawaited(_warmUp(state));
  return state;
}

/// Miasta z zapisanych podróży wczytują się w tle: otwierają się od razu, a trasy znają gust z planów.
Future<void> _warmUp(AppState state) async {
  for (final id in {for (final trip in state.trips) trip.cityId}) {
    try {
      await state.catalog.open(id);
    } on Object catch (e) {
      debugPrint('Dane miasta: $e');
    }
  }
}

class TropyApp extends StatelessWidget {
  const TropyApp({super.key, required this.state});

  final Future<AppState> state;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tropy',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: FutureBuilder<AppState>(
      future: state,
      builder: (context, snapshot) {
        final ready = snapshot.data;
        if (ready != null) return HomeScreen(state: ready);
        return Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Text(Strings(PlatformDispatcher.instance.locale.languageCode).dataFailed)
                : const CircularProgressIndicator(),
          ),
        );
      },
    ),
  );
}
