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
  ),
  spotify(
    'Spotify',
    'Deep black surfaces with fresh Spotify-inspired green.',
    Color(0xFF1ED760),
    Color(0xFF090B09),
    Color(0xFF141814),
    Color(0xFF202720),
    Color(0xFFF5FFF6),
    Color(0xFFA0B1A2),
    Color(0xFF8FE3AA),
  ),
  soundcloud(
    'SoundCloud',
    'Dark charcoal with vivid SoundCloud-inspired orange.',
    Color(0xFFFF6A1A),
    Color(0xFF121212),
    Color(0xFF1F1B18),
    Color(0xFF2A2521),
    Color(0xFFFFF3EA),
    Color(0xFFC0B1A6),
    Color(0xFFFFAE64),
  ),
  aurora(
    'Aurora',
    'Midnight blue with glowing teal and periwinkle.',
    Color(0xFF48D8E4),
    Color(0xFF07131F),
    Color(0xFF102434),
    Color(0xFF1A3447),
    Color(0xFFEAF8FF),
    Color(0xFFA0BACB),
    Color(0xFF8B9CFF),
  ),
  forest(
    'Forest',
    'Quiet evergreen tones with soft moss highlights.',
    Color(0xFF88D498),
    Color(0xFF0D1913),
    Color(0xFF17261D),
    Color(0xFF22372A),
    Color(0xFFEFF8F0),
    Color(0xFF9FB5A5),
    Color(0xFFD4C47A),
  ),
  roseQuartz(
    'Rose Quartz',
    'Deep rose with blush pink and lavender accents.',
    Color(0xFFFF83A8),
    Color(0xFF1A1018),
    Color(0xFF291B27),
    Color(0xFF3A2636),
    Color(0xFFFFF0F6),
    Color(0xFFC9AFC0),
    Color(0xFFC7A5FF),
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

  AuralisTheme get palette => AuralisTheme.fromPreset(this);

  ThemeData get themeData => _themes.putIfAbsent(this, () => palette.themeData);
}

/// Complete color palette used to build the application-wide Material theme.
///
/// Built-in themes and user-created presets share this model so every screen
/// consumes the same semantic color roles.
@immutable
class AuralisTheme {
  const AuralisTheme({
    required this.id,
    required this.name,
    required this.description,
    required this.accent,
    required this.secondaryAccent,
    required this.background,
    required this.surface,
    required this.raisedSurface,
    required this.foreground,
    required this.mutedForeground,
  });

  final String id;
  final String name;
  final String description;
  final Color accent;
  final Color secondaryAccent;
  final Color background;
  final Color surface;
  final Color raisedSurface;
  final Color foreground;
  final Color mutedForeground;

  bool get isLight => background.computeLuminance() >= .42;

  factory AuralisTheme.fromPreset(ThemePreset preset) => AuralisTheme(
    id: 'builtin:' + preset.name,
    name: preset.label,
    description: preset.description,
    accent: preset.accent,
    secondaryAccent: preset.secondaryAccent,
    background: preset.background,
    surface: preset.surface,
    raisedSurface: preset.raisedSurface,
    foreground: preset.foreground,
    mutedForeground: preset.mutedForeground,
  );

  factory AuralisTheme.fromJson(Map<String, Object?> json) {
    String readText(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Invalid custom theme field: ' + key);
      }
      return value;
    }

    Color readColor(String key) {
      final value = json[key];
      final parsed = value is int ? value : int.tryParse(value?.toString() ?? '');
      if (parsed == null || parsed < 0 || parsed > 0xFFFFFFFF) {
        throw FormatException('Invalid custom theme color: ' + key);
      }
      return Color(parsed);
    }

    final id = readText('id');
    if (!id.startsWith('custom:')) {
      throw const FormatException('Invalid custom theme identifier.');
    }

    return AuralisTheme(
      id: id,
      name: readText('name'),
      description: (json['description'] as String?) ?? 'Custom color palette',
      accent: readColor('accent'),
      secondaryAccent: readColor('secondaryAccent'),
      background: readColor('background'),
      surface: readColor('surface'),
      raisedSurface: readColor('raisedSurface'),
      foreground: readColor('foreground'),
      mutedForeground: readColor('mutedForeground'),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'accent': accent.toARGB32(),
    'secondaryAccent': secondaryAccent.toARGB32(),
    'background': background.toARGB32(),
    'surface': surface.toARGB32(),
    'raisedSurface': raisedSurface.toARGB32(),
    'foreground': foreground.toARGB32(),
    'mutedForeground': mutedForeground.toARGB32(),
  };

  AuralisTheme copyWith({
    String? id,
    String? name,
    String? description,
    Color? accent,
    Color? secondaryAccent,
    Color? background,
    Color? surface,
    Color? raisedSurface,
    Color? foreground,
    Color? mutedForeground,
  }) => AuralisTheme(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    accent: accent ?? this.accent,
    secondaryAccent: secondaryAccent ?? this.secondaryAccent,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    raisedSurface: raisedSurface ?? this.raisedSurface,
    foreground: foreground ?? this.foreground,
    mutedForeground: mutedForeground ?? this.mutedForeground,
  );

  ThemeData get themeData {
    final brightness = isLight ? Brightness.light : Brightness.dark;
    final seed = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: surface,
    );
    final tertiary = Color.lerp(accent, secondaryAccent, .5) ?? secondaryAccent;
    final scheme = seed.copyWith(
      primary: accent,
      onPrimary: _contentColor(accent),
      secondary: secondaryAccent,
      onSecondary: _contentColor(secondaryAccent),
      tertiary: tertiary,
      onTertiary: _contentColor(tertiary),
      surface: surface,
      onSurface: foreground,
      surfaceTint: accent,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: raisedSurface,
      surfaceContainerHigh: raisedSurface,
      surfaceContainerHighest: raisedSurface,
      onSurfaceVariant: mutedForeground,
      outline: mutedForeground.withValues(alpha: .48),
      outlineVariant: mutedForeground.withValues(alpha: .23),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(21),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      splashFactory: InkRipple.splashFactory,
      splashColor: accent.withValues(alpha: isLight ? .10 : .14),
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

  static Color _contentColor(Color color) =>
      color.computeLuminance() > .42 ? const Color(0xFF101318) : Colors.white;
}

final _themes = <ThemePreset, ThemeData>{};
