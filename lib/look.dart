import 'package:material_ui/material_ui.dart';

/// Zamienia #RRGGBB na [Color].
Color hexColor(String hex) => Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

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
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
  );
}
