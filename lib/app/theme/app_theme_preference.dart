import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppThemePreference {
  AppThemePreference(this._preferences);

  static const _key = 'app.theme.mode';
  final SharedPreferencesAsync _preferences;

  Future<ThemeMode> load() async {
    try {
      return switch (await _preferences.getString(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } on Exception {
      return ThemeMode.system;
    }
  }

  Future<void> save(ThemeMode mode) async {
    try {
      await _preferences.setString(_key, mode.name);
    } on Exception {
      // The in-memory selection remains usable when storage is unavailable.
    }
  }
}
