import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestor_de_estoque/app/shell/shell_profile.dart';
import 'package:gestor_de_estoque/app/theme/app_theme_mode_controller.dart';

void main() {
  test('tema alterna a partir do brilho efetivo do sistema', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(appThemeModeProvider.notifier);

    expect(container.read(appThemeModeProvider), ThemeMode.system);

    controller.toggle(Brightness.light);
    expect(container.read(appThemeModeProvider), ThemeMode.dark);

    controller.toggle(Brightness.light);
    expect(container.read(appThemeModeProvider), ThemeMode.light);
  });

  test('tema aceita seleção explícita sem persistência adicional', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(appThemeModeProvider.notifier);

    controller.setMode(ThemeMode.light);
    expect(container.read(appThemeModeProvider), ThemeMode.light);

    controller.setMode(ThemeMode.dark);
    expect(container.read(appThemeModeProvider), ThemeMode.dark);

    controller.setMode(ThemeMode.system);
    expect(container.read(appThemeModeProvider), ThemeMode.system);
  });

  test('tema inicia com a preferência restaurada e salva mudanças em ordem', () async {
    final saved = <ThemeMode>[];
    final container = ProviderContainer(
      overrides: [
        initialAppThemeModeProvider.overrideWithValue(ThemeMode.dark),
        saveAppThemeModeProvider.overrideWithValue((mode) async {
          saved.add(mode);
        }),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(appThemeModeProvider), ThemeMode.dark);

    final controller = container.read(appThemeModeProvider.notifier);
    controller.setMode(ThemeMode.light);
    controller.setMode(ThemeMode.system);
    await Future<void>.delayed(Duration.zero);

    expect(saved, [ThemeMode.light, ThemeMode.system]);
  });

  test('nome local é normalizado e entrada vazia é ignorada', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(
      shellDisplayNameControllerProvider.notifier,
    );
    controller.updateName('   ');
    expect(container.read(shellDisplayNameControllerProvider), isNull);

    controller.updateName('  Maria Campo  ');
    expect(container.read(shellDisplayNameControllerProvider), 'Maria Campo');
  });
}
