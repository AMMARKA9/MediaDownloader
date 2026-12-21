import 'package:flutter/material.dart';

/// The two brand colors. Everything else is a tint/mix of these two (plus white for light surfaces).
const Color kGreen = Color(0xFF0B3B2E);
const Color kSand = Color(0xFFB9A372);

class Pal {
  final bool dark;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color text;
  final Color textDim;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color onAccent;
  final Color danger;

  const Pal._({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.textDim,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.onAccent,
    required this.danger,
  });

  // Light: warm sand-tinted paper, green ink.
  static const Pal light = Pal._(
    dark: false,
    bg: Color(0xFFF4F1EA),
    surface: Color(0xFFFBFAF7),
    surface2: Color(0xFFEDE8DC),
    border: Color(0xFFE0D8C4),
    text: kGreen,
    textDim: Color(0xFF4C6E63),
    primary: kGreen,
    onPrimary: Color(0xFFF4F1EA),
    accent: kSand,
    onAccent: kGreen,
    danger: Color(0xFFB3423A),
  );

  // Dark: the brand green itself is the background (softer than near-black), sand as the accent.
  static const Pal darkPal = Pal._(
    dark: true,
    bg: kGreen,
    surface: Color(0xFF194333),
    surface2: Color(0xFF234938),
    border: Color(0xFF2E503C),
    text: Color(0xFFEFE9DA),
    textDim: Color(0xFFC7B58E),
    primary: kSand,
    onPrimary: kGreen,
    accent: kSand,
    onAccent: kGreen,
    danger: Color(0xFFE0867D),
  );

  static Pal of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? darkPal : light;
}

ThemeData buildTheme(Pal p) {
  final scheme = ColorScheme(
    brightness: p.dark ? Brightness.dark : Brightness.light,
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: p.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.text,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    dividerColor: p.border,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: p.text,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      modalBackgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.border,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.primary,
      contentTextStyle: TextStyle(color: p.onPrimary),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.onPrimary : p.textDim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.primary : p.surface2,
      ),
      trackOutlineColor: WidgetStateProperty.all(p.border),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.primary,
      selectionHandleColor: p.primary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.primary,
      linearTrackColor: p.surface2,
    ),
  );
}
