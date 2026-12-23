import 'package:material_ui/material_ui.dart';

/// Zamienia #RRGGBB na [Color].
Color hexColor(String hex) => Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// Zielony znacznik odwiedzonych miejsc, na mapie i na listach.
const visitedColor = '#2B8A3E';

/// Kolor kategorii na tle interfejsu: w ciemnym motywie jaśniejszy, żeby był czytelny.
Color accent(String hex, Brightness brightness) =>
    brightness == Brightness.dark ? Color.lerp(hexColor(hex), Colors.white, 0.4)! : hexColor(hex);

/// Styl mapy OpenFreeMap dla jasnego i ciemnego motywu.
String mapStyle(bool dark) => 'https://tiles.openfreemap.org/styles/${dark ? 'fiord' : 'liberty'}';

const Map<String, IconData> categoryIcons = {
  'food': Icons.ramen_dining,
  'cafe': Icons.local_cafe,
  'pop': Icons.auto_awesome,
  'views': Icons.landscape,
  'famous': Icons.temple_buddhist,
  'culture': Icons.museum,
  'nature': Icons.park,
  'fun': Icons.attractions,
  'night': Icons.nightlife,
  'shop': Icons.shopping_bag,
};

IconData categoryIcon(String id) => categoryIcons[id] ?? Icons.place;

ThemeData appTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFFE0303F), brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    // Tor paska musi być blady, inaczej pusty pasek wygląda na pełny.
    progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: scheme.surfaceContainerHighest),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
  );
}
