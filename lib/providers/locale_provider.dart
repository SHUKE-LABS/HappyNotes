import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleProvider extends ChangeNotifier {
  static const _localeKey = 'app_locale';
  static const _autoDetectKey = 'app_locale_auto_detect';

  static const supportedLocales = <Locale>[Locale('en'), Locale('zh')];

  Locale _locale = const Locale('en');
  bool _isInitialized = false;
  bool _isAutoDetectMode = true;

  Locale get locale => _locale;
  bool get isInitialized => _isInitialized;
  bool get isAutoDetectMode => _isAutoDetectMode;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCode = prefs.getString(_localeKey);
      final autoDetect = prefs.getBool(_autoDetectKey) ?? savedCode == null;

      if (!autoDetect && savedCode != null) {
        final saved = _localeForCode(savedCode);
        if (saved != null) {
          _locale = saved;
          _isAutoDetectMode = false;
          return;
        }
      }

      _isAutoDetectMode = true;
      _locale = _systemLocale();
    } catch (_) {
      _locale = const Locale('en');
      _isAutoDetectMode = true;
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> changeLocale(Locale locale) async {
    final supported = _localeForCode(locale.languageCode);
    if (supported == null) return;

    _locale = supported;
    _isAutoDetectMode = false;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localeKey, supported.languageCode);
    await prefs.setBool(_autoDetectKey, false);
  }

  Future<void> resetToSystemLocale() async {
    _isAutoDetectMode = true;
    _locale = _systemLocale();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_localeKey);
    await prefs.setBool(_autoDetectKey, true);
  }

  Locale _systemLocale() {
    final locales = WidgetsBinding.instance.platformDispatcher.locales;
    for (final locale in locales) {
      final supported = _localeForCode(locale.languageCode);
      if (supported != null) return supported;
    }
    return const Locale('en');
  }

  Locale? _localeForCode(String code) {
    for (final locale in supportedLocales) {
      if (locale.languageCode == code) return locale;
    }
    return null;
  }
}
