// Flutter 3.50 temporarily deprecates Material while Material 3 widgets remain
// the supported stable option for this application.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

enum ThemePreset {
  obsidian(
    'Obsidian',
    'Midnight charcoal with an electric cyan accent.',
    Color(0xFF08D8E8),
    Color(0xFF07111B),
    Color(0xFF111D29),
    Color(0xFF1A2B3A),
    Color(0xFFEAF5FA),
    Color(0xFFA5BAC8),
    Color(0xFF83B8FF),
  ),
  amethyst(
    'Amethyst',
    'Deep plum with soft lavender highlights.',
    Color(0xFFC6A4FF),
    Color(0xFF160F20),
    Color(0xFF21162D),
    Color(0xFF30213F),
    Color(0xFFF3EAFB),
    Color(0xFFC6B5D6),
    Color(0xFFEDB5F2),
  ),
  porcelain(
    'Porcelain',
    'Warm ivory and muted teal.',
    Color(0xFF215F5A),
    Color(0xFFF5F1E8),
    Color(0xFFFFFCF5),
    Color(0xFFEAE5D9),
    Color(0xFF202C2A),
    Color(0xFF667571),
    Color(0xFF4C837B),
  ),
  sunset(
    'Sunset',
    'Warm aubergine with coral and amber.',
    Color(0xFFFF9B72),
    Color(0xFF1A1119),
    Color(0xFF281922),
    Color(0xFF38232A),
    Color(0xFFFFF0E8),
    Color(0xFFD6B6AA),
    Color(0xFFFFC56B),
  );

  const ThemePreset(
    this.label,
    this.description,
    this.accent,
    this.background,
    this.surface,
    this.raisedSurface,
    this.foreground,
    this.mutedForeground,
    this.secondaryAccent,
  );

  final String label;
  final String description;
  final Color accent;
  final Color background;
  final Color surface;
  final Color raisedSurface;
  final Color foreground;
  final Color mutedForeground;
  final Color secondaryAccent;

  bool get isLight => this == ThemePreset.porcelain;

  ThemeData get themeData => _themes.putIfAbsent(this, _buildTheme);

  ThemeData _buildTheme() {
    final brightness = isLight ? Brightness.light : Brightness.dark;
    final seed = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: surface,
    );
    final scheme = seed.copyWith(
      primary: accent,
      onPrimary: isLight ? Colors.white : background,
      secondary: secondaryAccent,
      onSecondary: background,
      surface: surface,
      onSurface: foreground,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: raisedSurface,
      surfaceContainerHigh: raisedSurface,
      surfaceContainerHighest: raisedSurface,
      onSurfaceVariant: mutedForeground,
      outline: mutedForeground.withValues(alpha: .42),
      outlineVariant: mutedForeground.withValues(alpha: .2),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(21),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: background,
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        shape: shape,
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: foreground,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ).copyWith(color: foreground),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accent.withValues(alpha: isLight ? .15 : .2),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? accent
                : mutedForeground,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? foreground
                : mutedForeground,
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: mutedForeground,
        textColor: foreground,
        selectedColor: accent,
        selectedTileColor: accent.withValues(alpha: isLight ? .1 : .14),
        shape: shape,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: accent,
        inactiveTrackColor: mutedForeground.withValues(alpha: .25),
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: .16),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: mutedForeground.withValues(alpha: .22),
      ),
      iconTheme: IconThemeData(color: foreground),
      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(bodyColor: foreground, displayColor: foreground)
          .copyWith(
            headlineLarge: TextStyle(
              color: foreground,
              fontSize: 39,
              height: 1.13,
              fontWeight: FontWeight.w800,
              letterSpacing: -.65,
            ),
            headlineSmall: TextStyle(
              color: foreground,
              fontSize: 25,
              height: 1.18,
              fontWeight: FontWeight.w800,
              letterSpacing: -.35,
            ),
            titleLarge: TextStyle(
              color: foreground,
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
            titleMedium: TextStyle(
              color: foreground,
              fontSize: 16,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide: BorderSide(color: accent, width: 1.35),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: mutedForeground.withValues(alpha: .16),
        space: 1,
      ),
    );
  }
}

final _themes = <ThemePreset, ThemeData>{};
