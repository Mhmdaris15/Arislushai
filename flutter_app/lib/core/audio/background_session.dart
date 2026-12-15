import 'package:flutter/services.dart';

/// Keeps recording alive with the screen locked.
///
/// Android: starts `RecordingService` (a foreground service of type "microphone" with a wake
/// lock) and lets the app show over the lock screen, which keeps it in the foreground CPU group.
class BackgroundSession {
  const BackgroundSession();

  static const _channel = MethodChannel('app.arislushai/background');

  /// Call while the app is visible: Android refuses to start a microphone service from the background.
  Future<void> start() => _channel.invokeMethod<void>('start');

  Future<void> stop() => _channel.invokeMethod<void>('stop');

  /// Keeps the screen from timing out while this screen is open (first-run download).
  static Future<void> keepScreenOn(bool on) => _channel.invokeMethod<void>('keepScreenOn', on);
}
