import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/account/account.dart';
import 'core/account/firebase_accounts.dart';
import 'core/telemetry/firebase_telemetry.dart';
import 'core/telemetry/telemetry.dart';
import 'core/theme/theme_mode.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final overrides = [sharedPreferencesProvider.overrideWithValue(prefs)];
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    final telemetry = FirebaseTelemetry();
    await telemetry.setEnabled(prefs.getBool(kShareDiagnosticsKey) ?? true);
    FirebaseTelemetry.catchErrors();
    overrides.addAll([
      accountServiceProvider.overrideWithValue(FirebaseAccounts()),
      telemetryServiceProvider.overrideWithValue(telemetry),
    ]);
  } catch (e) {
    // Captions work without Firebase (for example on phones without Google services); sign-in then explains itself.
    debugPrint('Firebase unavailable: $e');
  }
  runApp(ProviderScope(overrides: overrides, child: const ArislushaiApp()));
}
