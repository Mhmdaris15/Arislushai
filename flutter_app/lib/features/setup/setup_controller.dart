import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/models/model_catalog.dart';
import '../../core/models/model_downloader.dart';

enum SetupPhase { checking, needsConsent, downloading, failed, done }

/// First-run setup: download whatever required model is missing, then let the app open.
///
/// Starts by itself on Wi-Fi; on mobile data it waits for [allowMobileData] (about 230 MB).
class SetupController extends ChangeNotifier {
  SetupController(this._installer, {required this.isOnMobileData, List<ModelPack>? packs, this.languagePacks})
    : packs = packs ?? requiredPacks();

  final PackInstaller _installer;
  final List<ModelPack> packs;

  /// True when the phone's only connection is mobile data.
  final Future<bool> Function() isOnMobileData;

  /// Downloads the translation packs for the languages that are on. On the first run it is part of setup;
  /// on later launches it runs in the background and a failure does not block the app (it may be offline).
  final Future<void> Function()? languagePacks;

  SetupPhase phase = SetupPhase.checking;
  String? error;

  /// The pack being downloaded, for the screen.
  ModelPack? current;
  double bytesPerSecond = 0;

  final Map<String, int> _received = {};
  List<ModelPack> _missing = const [];

  List<ModelPack> get missing => _missing;
  int get missingBytes => _missing.fold(0, (sum, p) => sum + p.bytes);
  int get receivedBytes => _missing.fold(0, (sum, p) => sum + (_received[p.id] ?? 0));

  /// 0..1 across the packs that were missing when setup started.
  double get fraction => missingBytes == 0 ? 1 : receivedBytes / missingBytes;

  int receivedOf(ModelPack p) => _received[p.id] ?? (_installer.isInstalled(p) ? p.bytes : 0);

  /// Checks what is missing and downloads it, or waits for consent on mobile data. Also the Retry action.
  Future<void> run() async {
    // Work out what is missing before notifying, or the bar briefly reads 100% (nothing missing yet).
    _missing = [
      for (final p in packs)
        if (!_installer.isInstalled(p)) p,
    ];
    _set(SetupPhase.checking, error: null);
    if (_missing.isEmpty) {
      final quiet = languagePacks;
      if (quiet != null) unawaited(quiet().catchError((Object e) => debugPrint('Language packs: $e')));
      return _set(SetupPhase.done);
    }
    if (await isOnMobileData()) return _set(SetupPhase.needsConsent);
    await _download();
  }

  Future<void> allowMobileData() => _download();

  Future<void> _download() async {
    _set(SetupPhase.downloading);
    try {
      for (final p in _missing) {
        current = p;
        await _installer.ensure(
          p,
          onProgress: (d) {
            _received[p.id] = d.received;
            if (d.bytesPerSecond > 0) bytesPerSecond = d.bytesPerSecond;
            notifyListeners();
          },
        );
        _received[p.id] = p.bytes;
      }
      current = null;
      await languagePacks?.call();
      _set(SetupPhase.done);
    } on ModelDownloadException catch (e) {
      _set(SetupPhase.failed, error: _explain(e));
    } catch (e) {
      // Only the language packs can throw anything else.
      _set(
        SetupPhase.failed,
        error:
            'A translation language pack could not be downloaded. Check the internet connection and tap Retry. '
            'If you are in Russia and this keeps failing, turn on a VPN and tap Retry.\n\n($e)',
      );
    }
  }

  static String _explain(ModelDownloadException e) {
    final what = e.network
        ? 'The download server could not be reached, or the connection kept dropping.'
        : 'A downloaded file was damaged.';
    return '$what Check the internet connection and tap Retry. If you are in Russia and this keeps '
        'failing, turn on a VPN and tap Retry. Downloaded parts are kept.\n\n(${e.message})';
  }

  bool _disposed = false;

  /// A download still running when the screen goes away finishes quietly.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _set(SetupPhase p, {Object? error = _keep}) {
    phase = p;
    if (error != _keep) this.error = error as String?;
    notifyListeners();
  }
}

const _keep = Object();
