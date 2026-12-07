import 'package:material_ui/material_ui.dart';

const Color noiceBackground = Color(0xFF0A1013);
const Color noiceSurface = Color(0xFF121C20);
const Color noiceSurfaceHigh = Color(0xFF1A272C);
const Color noiceAccent = Color(0xFF7BD3C0);

ThemeData buildNoiceTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: noiceAccent,
        brightness: Brightness.dark,
      ).copyWith(
        surface: noiceSurface,
        primary: noiceAccent,
        onPrimary: const Color(0xFF04201B),
        secondary: const Color(0xFF9AB8D8),
      );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: noiceBackground,
    canvasColor: noiceBackground,
    sliderTheme: const SliderThemeData(
      trackHeight: 3,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: noiceSurface,
      indicatorColor: noiceAccent.withValues(alpha: 0.18),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
        ),
      ),
    ),
  );
}
