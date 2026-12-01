import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as iana;
import 'package:timezone/timezone.dart';

typedef AppTimeZoneResolver = String? Function();

final appTimeZoneResolverProvider = Provider<AppTimeZoneResolver>((ref) {
  return () {
    const raw = String.fromEnvironment('APP_TIMEZONE');
    return resolveAppTimeZone(raw);
  };
});

final _ianaLocations = _loadIanaLocations();

Set<String> _loadIanaLocations() {
  iana.initializeTimeZones();
  return timeZoneDatabase.locations.keys.toSet();
}

String? resolveAppTimeZone(String raw) {
  final value = raw.trim();
  return value.isNotEmpty && _ianaLocations.contains(value) ? value : null;
}
