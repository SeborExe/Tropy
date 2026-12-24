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
    await setHttpHeaders({'User-Agent': 'Tropy/0.11 (Android)'});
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
  await state.offline.load();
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
  Widget build(BuildContext context) => FutureBuilder<AppState>(
    future: state,
    builder: (context, snapshot) {
      final ready = snapshot.data;
      if (ready != null) {
        return _ByLanguage(state: ready, builder: (lang) => _app(HomeScreen(state: ready), lang));
      }
      final device = PlatformDispatcher.instance.locale.languageCode;
      return _app(
        Scaffold(
          body: Center(
            child: snapshot.hasError ? Text(Strings(device).dataFailed) : const CircularProgressIndicator(),
          ),
        ),
        device,
      );
    },
  );

  Widget _app(Widget home, String lang) => MaterialApp(
    title: 'Tropy',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    // Kalendarz i inne gotowe okienka mówią językiem wybranym w aplikacji.
    locale: Locale(lang == 'pl' ? 'pl' : 'en'),
    supportedLocales: const [Locale('pl'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

/// Przebudowuje całą aplikację tylko po zmianie języka, a nie po każdej zmianie w planie.
class _ByLanguage extends StatefulWidget {
  const _ByLanguage({required this.state, required this.builder});

  final AppState state;
  final Widget Function(String lang) builder;

  @override
  State<_ByLanguage> createState() => _ByLanguageState();
}

class _ByLanguageState extends State<_ByLanguage> {
  late String _lang = widget.state.lang;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_check);
  }

  @override
  void dispose() {
    widget.state.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (widget.state.lang != _lang) setState(() => _lang = widget.state.lang);
  }

  @override
  Widget build(BuildContext context) => widget.builder(_lang);
}
