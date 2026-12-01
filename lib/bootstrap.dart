import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'app/arara_app.dart';
import 'app/theme/app_theme_mode_controller.dart';
import 'app/theme/app_theme_preference.dart';
import 'core/config/app_mode.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppMode.fromEnvironment();
  final preference = AppThemePreference(SharedPreferencesAsync());
  final initialMode = await preference.load();
  runApp(
    ProviderScope(
      overrides: [
        initialAppThemeModeProvider.overrideWithValue(initialMode),
        saveAppThemeModeProvider.overrideWithValue(preference.save),
      ],
      child: const AraraApp(),
    ),
  );
}
