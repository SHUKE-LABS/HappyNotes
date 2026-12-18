import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/providers/theme_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('defaults to system when no preference is saved', () async {
    final provider = ThemeModeProvider();

    await provider.initialize();

    expect(provider.themeMode, ThemeMode.system);
    expect(provider.isInitialized, isTrue);
  });

  test('persists the selected mode for a new provider instance', () async {
    final provider = ThemeModeProvider();
    await provider.initialize();

    await provider.changeThemeMode(ThemeMode.dark);

    final restored = ThemeModeProvider();
    await restored.initialize();
    expect(restored.themeMode, ThemeMode.dark);
  });

  test('unknown stored value falls back to system', () async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'sepia'});
    final provider = ThemeModeProvider();

    await provider.initialize();

    expect(provider.themeMode, ThemeMode.system);
  });
}
