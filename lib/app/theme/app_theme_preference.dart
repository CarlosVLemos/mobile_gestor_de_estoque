import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppThemePreference {
  static const _key = 'app.theme.mode';
  late final _preferences = SharedPreferencesAsync();

  Future<ThemeMode> load() async {
    try {
      return switch (await _preferences.getString(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      return ThemeMode.system;
    }
  }

  Future<void> save(ThemeMode mode) async {
    try {
      await _preferences.setString(_key, mode.name);
    } catch (_) {
      // The in-memory selection remains usable when storage is unavailable.
    }
  }
}
