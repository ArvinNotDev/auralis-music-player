import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auralis/app/auralis_theme.dart';
import 'package:auralis/music/app_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all presets apply distinct surface and accent palettes', () {
    final themes = ThemePreset.values
        .map((preset) => preset.themeData)
        .toList();
    expect(
      ThemePreset.values.map((preset) => preset.label).toSet(),
      hasLength(ThemePreset.values.length),
    );
    expect(
      themes.map((theme) => theme.colorScheme.primary).toSet(),
      hasLength(ThemePreset.values.length),
    );
    expect(
      themes.map((theme) => theme.colorScheme.surfaceContainerLowest).toSet(),
      hasLength(ThemePreset.values.length),
    );
    expect(themes.map((theme) => theme.brightness).toSet(), hasLength(2));
    for (var index = 0; index < themes.length; index++) {
      final preset = ThemePreset.values[index];
      final theme = themes[index];
      expect(theme.scaffoldBackgroundColor, Colors.transparent);
      expect(theme.colorScheme.surfaceContainerLowest, preset.background);
      expect(theme.cardTheme.color, preset.surface);
      expect(theme.dialogTheme.backgroundColor, preset.surface);
      expect(theme.bottomSheetTheme.backgroundColor, preset.surface);
      expect(
        theme.navigationBarTheme.indicatorColor,
        preset.accent.withValues(alpha: preset.isLight ? .15 : .2),
      );
      expect(theme.sliderTheme.activeTrackColor, preset.accent);
      expect(theme.progressIndicatorTheme.color, preset.accent);
      expect(theme.splashFactory, InkRipple.splashFactory);
    }
  });

  test('legacy appearance modes migrate to a matching safe preset', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 1});
    var preferences = await SharedPreferences.getInstance();
    await migrateThemePreference(preferences);
    expect(AppController.readThemePreset(preferences), ThemePreset.porcelain);
    expect(preferences.containsKey('theme_mode'), isFalse);

    SharedPreferences.setMockInitialValues({'theme_mode': 2});
    preferences = await SharedPreferences.getInstance();
    await migrateThemePreference(preferences);
    expect(AppController.readThemePreset(preferences), ThemePreset.obsidian);

    SharedPreferences.setMockInitialValues({'theme_mode': 0});
    preferences = await SharedPreferences.getInstance();
    await migrateThemePreference(preferences);
    expect(AppController.readThemePreset(preferences), ThemePreset.obsidian);
  });

  test('invalid saved preset is clamped and legacy key is removed', () async {
    SharedPreferences.setMockInitialValues({
      'theme_preset': 100,
      'theme_mode': 1,
    });
    final preferences = await SharedPreferences.getInstance();
    await migrateThemePreference(preferences);
    expect(
      AppController.readThemePreset(preferences),
      ThemePreset.values.last,
    );
    expect(preferences.containsKey('theme_mode'), isFalse);
  });

  test('selected theme restores from preferences after a fresh read', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await migrateThemePreference(preferences);
    await preferences.setInt('theme_preset', ThemePreset.sunset.index);
    await preferences.reload();
    expect(AppController.readThemePreset(preferences), ThemePreset.sunset);
  });
  test('custom palette serializes every color role and builds a full theme', () {
    final palette = ThemePreset.obsidian.palette.copyWith(
      id: 'custom:night-ocean',
      name: 'Night Ocean',
      accent: const Color(0xFF00B4D8),
      secondaryAccent: const Color(0xFF7C4DFF),
      background: const Color(0xFF081421),
      surface: const Color(0xFF102438),
      raisedSurface: const Color(0xFF19334A),
      foreground: const Color(0xFFF2F8FC),
      mutedForeground: const Color(0xFF9BB2C4),
    );

    final restored = AuralisTheme.fromJson(palette.toJson());
    expect(restored.id, palette.id);
    expect(restored.name, palette.name);
    expect(restored.accent, palette.accent);
    expect(restored.secondaryAccent, palette.secondaryAccent);
    expect(restored.background, palette.background);
    expect(restored.surface, palette.surface);
    expect(restored.raisedSurface, palette.raisedSurface);
    expect(restored.foreground, palette.foreground);
    expect(restored.mutedForeground, palette.mutedForeground);

    final theme = restored.themeData;
    expect(theme.colorScheme.primary, palette.accent);
    expect(theme.colorScheme.secondary, palette.secondaryAccent);
    expect(theme.colorScheme.surfaceContainerLowest, palette.background);
    expect(theme.colorScheme.surface, palette.surface);
    expect(theme.colorScheme.surfaceContainer, palette.raisedSurface);
    expect(theme.colorScheme.onSurface, palette.foreground);
    expect(theme.colorScheme.onSurfaceVariant, palette.mutedForeground);
    expect(theme.brightness, Brightness.dark);
  });

  test('selected custom palette is restored after preference migration', () async {
    final custom = ThemePreset.amethyst.palette.copyWith(
      id: 'custom:violet-sea',
      name: 'Violet Sea',
      accent: const Color(0xFF65D6CE),
      background: const Color(0xFF071B24),
    );
    SharedPreferences.setMockInitialValues({
      'theme_preset': ThemePreset.obsidian.index,
      'custom_theme_presets': jsonEncode([custom.toJson()]),
      'active_theme_id': custom.id,
    });
    final preferences = await SharedPreferences.getInstance();

    await migrateThemePreference(preferences);

    final active = AppController.readCurrentTheme(preferences);
    expect(active.id, custom.id);
    expect(active.name, 'Violet Sea');
    expect(active.accent, custom.accent);
    expect(preferences.getString('active_theme_id'), custom.id);
  });

  test('malformed custom theme entries are ignored independently', () async {
    final valid = ThemePreset.sunset.palette.copyWith(
      id: 'custom:valid-sunset',
      name: 'Valid Sunset',
    );
    SharedPreferences.setMockInitialValues({
      'custom_theme_presets': jsonEncode([
        valid.toJson(),
        {'id': 'custom:broken', 'name': 'Broken'},
      ]),
      'active_theme_id': valid.id,
    });
    final preferences = await SharedPreferences.getInstance();

    final themes = AppController.readCustomThemes(preferences);
    expect(themes, hasLength(1));
    expect(themes.single.id, valid.id);
    expect(AppController.readCurrentTheme(preferences).name, 'Valid Sunset');
  });

}
