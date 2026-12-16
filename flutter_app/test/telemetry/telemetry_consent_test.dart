import 'package:arislushai/core/telemetry/telemetry.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder implements Telemetry {
  final calls = <bool>[];
  @override
  Future<void> setEnabled(bool on) async => calls.add(on);
}

Future<(ProviderContainer, _Recorder, SharedPreferences)> _make(Map<String, Object> saved) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final rec = _Recorder();
  final c = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs), telemetryServiceProvider.overrideWithValue(rec)],
  );
  addTearDown(c.dispose);
  return (c, rec, prefs);
}

void main() {
  test('diagnostics are shared by default', () async {
    final (c, _, _) = await _make({});
    expect(c.read(telemetryConsentProvider), isTrue);
  });

  test('turning sharing off is saved and reaches the services', () async {
    final (c, rec, prefs) = await _make({});
    await c.read(telemetryConsentProvider.notifier).set(false);
    expect(c.read(telemetryConsentProvider), isFalse);
    expect(rec.calls, [false]);
    expect(prefs.getBool('share_diagnostics'), isFalse);
  });

  test('a saved choice survives a restart', () async {
    final (c, _, _) = await _make({'share_diagnostics': false});
    expect(c.read(telemetryConsentProvider), isFalse);
  });
}
