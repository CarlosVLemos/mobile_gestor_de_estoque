import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestor_de_estoque/core/config/app_timezone.dart';

void main() {
  test('aceita o identificador IANA válido para a operação', () {
    expect(resolveAppTimeZone(' America/Belem '), 'America/Belem');
  });

  test('rejeita nomes plausíveis ausentes na base e offsets soltos', () {
    expect(resolveAppTimeZone('America/Inventada'), isNull);
    expect(resolveAppTimeZone('-03:00'), isNull);
  });

  test('timezone normal ausente não inventa abreviação nem offset', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final resolved = container.read(appTimeZoneResolverProvider)();
    expect(resolved, isNull);
  });
}
