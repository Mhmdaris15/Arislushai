import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';

import 'telemetry.dart';

/// Firebase Crashlytics, Analytics and Performance behind one switch.
class FirebaseTelemetry implements Telemetry {
  /// Routes uncaught errors to Crashlytics. Call once, after Firebase starts.
  static void catchErrors() {
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  @override
  Future<void> setEnabled(bool on) async {
    // Debug builds on the developer's phone stay out of the owner's numbers.
    final send = on && !kDebugMode;
    await Future.wait([
      FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(send),
      FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(send),
      FirebasePerformance.instance.setPerformanceCollectionEnabled(send),
    ]);
  }
}
