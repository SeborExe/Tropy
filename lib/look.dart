import 'package:material_ui/material_ui.dart';

import 'models.dart';

/// Zamienia #RRGGBB na [Color].
Color hexColor(String hex) => Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// Czerwień z ikony aplikacji. Biały tekst na niej ma kontrast powyżej 4,5.
const brand = Color(0xFFD92638);

/// Gwiazdki ocen.
const gold = Color(0xFFE8A400);

const _dayColors = ['#D92638', '#1971C2', '#B35C00', '#7048E8', '#0C7C8C', '#C2255C', '#8A6D00', '#4C6EF5'];

/// Kolor dnia podróży, na liście i na mapie. Zieleń jest zajęta przez odwiedzone miejsca.
String dayColor(int day) => _dayColors[(day - 1) % _dayColors.length];

/// Zielony znacznik odwiedzonych miejsc, na mapie i na listach.
const visitedColor = '#2B8A3E';

/// Kolor kategorii na tle interfejsu: w ciemnym motywie jaśniejszy, żeby był czytelny.
Color accent(String hex, Brightness brightness) =>
    brightness == Brightness.dark ? Color.lerp(hexColor(hex), Colors.white, 0.4)! : hexColor(hex);

/// Blade tło w kolorze kategorii, pod ikonę.
Color tint(String hex, Brightness brightness) =>
    hexColor(hex).withValues(alpha: brightness == Brightness.dark ? 0.28 : 0.12);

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

/// Ikona miejsca: krasnal ma własną, reszta ikonę kategorii.
IconData placeIcon(Place place, String categoryId) =>
    place.subs.contains(dwarfSub) ? Icons.emoji_people : categoryIcon(categoryId);

ColorScheme _scheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(seedColor: brand, brightness: brightness);
  // Neutralne szarości zamiast różowawych: kolor niosą zdjęcia i kategorie.
  return brightness == Brightness.light
      ? base.copyWith(
          primary: brand,
          onPrimary: Colors.white,
          surface: Colors.white,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xFFF6F7F8),
          surfaceContainer: const Color(0xFFF1F2F4),
          surfaceContainerHigh: const Color(0xFFEAECEF),
          surfaceContainerHighest: const Color(0xFFE2E5E9),
          onSurface: const Color(0xFF16181D),
          onSurfaceVariant: const Color(0xFF5A5F6B),
          outline: const Color(0xFF8A909C),
          outlineVariant: const Color(0xFFDCDFE4),
          secondaryContainer: const Color(0xFFEAECEF),
          onSecondaryContainer: const Color(0xFF16181D),
          inverseSurface: const Color(0xFF26292F),
          onInverseSurface: Colors.white,
          inversePrimary: const Color(0xFFFF8F98),
          surfaceTint: Colors.transparent,
        )
      : base.copyWith(
          primary: const Color(0xFFFF7D87),
          onPrimary: const Color(0xFF3B0509),
          surface: const Color(0xFF131417),
          surfaceContainerLowest: const Color(0xFF0E0F11),
          surfaceContainerLow: const Color(0xFF1B1D21),
          surfaceContainer: const Color(0xFF202227),
          surfaceContainerHigh: const Color(0xFF292C32),
          surfaceContainerHighest: const Color(0xFF34373E),
          onSurface: const Color(0xFFF2F3F5),
          onSurfaceVariant: const Color(0xFFA9AEB9),
          outline: const Color(0xFF747A86),
          outlineVariant: const Color(0xFF363A41),
          secondaryContainer: const Color(0xFF2B2E35),
          onSecondaryContainer: const Color(0xFFF2F3F5),
          inverseSurface: const Color(0xFF3B3F47),
          onInverseSurface: Colors.white,
          inversePrimary: const Color(0xFFFF8F98),
          surfaceTint: Colors.transparent,
        );
}

const _text = TextTheme(
  displaySmall: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5),
  headlineLarge: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.12),
  headlineMedium: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.15),
  headlineSmall: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.18),
  titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3),
  titleMedium: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.1),
  titleSmall: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0),
  bodyLarge: TextStyle(letterSpacing: 0, height: 1.45),
  bodyMedium: TextStyle(letterSpacing: 0, height: 1.42),
  bodySmall: TextStyle(fontSize: 12.5, letterSpacing: 0, height: 1.35),
  labelLarge: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0),
  labelMedium: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0),
);

ThemeData appTheme(Brightness brightness) {
  final scheme = _scheme(brightness);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const button = TextStyle(fontFamily: 'Figtree', fontSize: 15.5, fontWeight: FontWeight.w700);
  WidgetStateProperty<T> whenSelected<T>(T on, T off) =>
      WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? on : off);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Figtree',
    textTheme: _text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Figtree',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: brand,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Figtree',
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? Colors.white : scheme.onSurfaceVariant,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    // Tor paska musi być blady, inaczej pusty pasek wygląda na pełny.
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearTrackColor: scheme.surfaceContainerHighest,
      linearMinHeight: 5,
      borderRadius: BorderRadius.circular(3),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 50)),
        shape: WidgetStatePropertyAll(shape),
        textStyle: const WidgetStatePropertyAll(button),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? scheme.surfaceContainerHighest : brand,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? scheme.onSurfaceVariant : Colors.white,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? scheme.onSurfaceVariant : Colors.white,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 50),
        shape: shape,
        textStyle: button,
        foregroundColor: scheme.onSurface,
        iconColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: shape, textStyle: button.copyWith(fontSize: 14.5)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: whenSelected(scheme.onSurface, scheme.surfaceContainerLow),
        foregroundColor: whenSelected(scheme.surface, scheme.onSurface),
        iconColor: whenSelected(scheme.surface, scheme.onSurface),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        shape: WidgetStatePropertyAll(shape),
        textStyle: WidgetStatePropertyAll(button.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surface,
      selectedColor: scheme.onSurface,
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontFamily: 'Figtree',
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? scheme.outline
              : states.contains(WidgetState.selected)
              ? scheme.surface
              : scheme.onSurface,
        ),
      ),
      checkmarkColor: scheme.surface,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainer,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      dragHandleColor: scheme.outlineVariant,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
