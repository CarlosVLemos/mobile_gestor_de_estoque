import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final initialAppThemeModeProvider = Provider((ref) => ThemeMode.system);
final saveAppThemeModeProvider = Provider<Future<void> Function(ThemeMode)?>(
  (ref) => null,
);

final appThemeModeProvider =
    NotifierProvider<AppThemeModeController, ThemeMode>(
      AppThemeModeController.new,
    );

class AppThemeModeController extends Notifier<ThemeMode> {
  Future<void> _pendingSave = Future<void>.value();

  @override
  ThemeMode build() => ref.read(initialAppThemeModeProvider);

  void setMode(ThemeMode mode) {
    state = mode;
    final save = ref.read(saveAppThemeModeProvider);
    if (save != null) {
      _pendingSave = _pendingSave.then((_) => save(mode));
      unawaited(_pendingSave);
    }
  }

  void toggle(Brightness platformBrightness) {
    setMode(switch (state) {
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.system =>
        platformBrightness == Brightness.dark
            ? ThemeMode.light
            : ThemeMode.dark,
    });
  }
}
