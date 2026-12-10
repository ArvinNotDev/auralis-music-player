import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auralis/app/auralis_theme.dart';
import 'package:auralis/music/app_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the four presets apply distinct surface and accent palettes', () {
    final themes = ThemePreset.values
        .map((preset) => preset.themeData)
        .toList();
    expect(
      ThemePreset.values.map((preset) => preset.label).toSet(),
      hasLength(4),
    );
    expect(
      themes.map((theme) => theme.colorScheme.primary).toSet(),
      hasLength(4),
    );
    expect(
      themes.map((theme) => theme.colorScheme.surfaceContainerLowest).toSet(),
      hasLength(4),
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
    expect(AppController.readThemePreset(preferences), ThemePreset.sunset);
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
}
