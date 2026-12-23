import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'catalog.dart';
import 'look.dart';
import 'screens/home_screen.dart';
import 'strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    // Serwer map prosi, żeby aplikacje się przedstawiały.
    await setHttpHeaders({'User-Agent': 'Tropy/0.3 (Android)'});
  } on Object catch (e) {
    debugPrint('User-Agent: $e');
  }
  runApp(TropyApp(state: _load()));
}

Future<AppState> _load() async => AppState(await Catalog.load(), await SharedPreferences.getInstance());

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
