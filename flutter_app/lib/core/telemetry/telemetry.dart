import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_mode.dart';

/// Crash reports, anonymous usage and performance timings for the app's owner. Never audio or transcripts.
abstract class Telemetry {
  Future<void> setEnabled(bool on);
}

class NoTelemetry implements Telemetry {
  const NoTelemetry();

  @override
  Future<void> setEnabled(bool on) async {}
}

/// Replaced in main() with the Firebase implementation.
final telemetryServiceProvider = Provider<Telemetry>((ref) => const NoTelemetry());

const kShareDiagnosticsKey = 'share_diagnostics';

/// The student's choice to share diagnostics. On by default, explained and switchable in Settings.
class TelemetryConsent extends Notifier<bool> {
  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(kShareDiagnosticsKey) ?? true;

  Future<void> set(bool on) async {
    state = on;
    await ref.read(sharedPreferencesProvider).setBool(kShareDiagnosticsKey, on);
    await ref.read(telemetryServiceProvider).setEnabled(on);
  }
}

final telemetryConsentProvider = NotifierProvider<TelemetryConsent, bool>(TelemetryConsent.new);
