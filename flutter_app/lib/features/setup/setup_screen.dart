import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio/background_session.dart';
import '../../core/audio/recording_session.dart';
import '../../core/models/model_downloader.dart';
import '../../core/settings/translation_targets.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';
import 'setup_controller.dart';

/// Shows [child] once the required models are on the phone; until then, the first-run setup screen.
class SetupGate extends ConsumerStatefulWidget {
  const SetupGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SetupGate> createState() => _SetupGateState();
}

class _SetupGateState extends ConsumerState<SetupGate> {
  SetupController? _controller;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final files = await RecordingSession.filesDir();
    final controller = SetupController(
      ModelDownloader(Directory('${files.path}/models')),
      isOnMobileData: _isOnMobileData,
      languagePacks: () => ref.read(translationServiceProvider).ensurePacks(),
    )..addListener(_onChange);
    setState(() => _controller = controller);
    await controller.run();
  }

  static Future<bool> _isOnMobileData() async {
    final kinds = await Connectivity().checkConnectivity();
    return kinds.contains(ConnectivityResult.mobile) &&
        !kinds.contains(ConnectivityResult.wifi) &&
        !kinds.contains(ConnectivityResult.ethernet);
  }

  bool _screenKeptOn = false;

  void _onChange() {
    final downloading = _controller?.phase == SetupPhase.downloading;
    if (downloading != _screenKeptOn) {
      _screenKeptOn = downloading;
      unawaited(BackgroundSession.keepScreenOn(downloading).catchError((Object e) => debugPrint('$e')));
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onChange);
    _controller?.dispose();
    if (_screenKeptOn) unawaited(BackgroundSession.keepScreenOn(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c != null && c.phase == SetupPhase.done) return widget.child;
    return SetupScreen(controller: c);
  }
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.controller});

  /// Null while the app is still finding its storage folder.
  final SetupController? controller;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final s = controller;
    final phase = s?.phase ?? SetupPhase.checking;

    return AuraScaffold(
      body: ListView(
        padding: const EdgeInsets.only(top: AppSpace.s48, bottom: AppSpace.s48),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text('Setting', style: t.heroLight), Text('things up', style: t.heroBold)],
                ),
              ),
              const Illustration('package', size: 80),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            'Арислушай works offline. First it downloads its speech models, once. After that, lectures are '
            'captioned without the internet.',
            style: t.bodyMuted,
          ),
          const SizedBox(height: AppSpace.s24),
          if (s != null && s.missing.isNotEmpty)
            BentoCard(
              surface: BentoSurface.obsidian,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        // After the speech models come the translation packs, which report no progress.
                        phase == SetupPhase.downloading && s.fraction >= 1 ? 'Translation packs' : _phaseLabel(phase),
                        style: t.label.copyWith(color: c.onObsidianMuted),
                      ),
                      const Spacer(),
                      if (phase == SetupPhase.downloading && s.bytesPerSecond > 0)
                        Text(
                          '${_mb(s.bytesPerSecond)}/s',
                          style: t.metricSmall.copyWith(color: c.onObsidianMuted),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s16),
                  Text(
                    '${(s.fraction * 100).floor()}%',
                    style: t.metricLarge.copyWith(color: c.onObsidian),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  _Bar(fraction: s.fraction, color: c.accent, track: c.obsidianRaised),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    '${_mb(s.receivedBytes.toDouble())} of ${_mb(s.missingBytes.toDouble())}',
                    style: t.metricSmall.copyWith(color: c.onObsidianMuted),
                  ),
                  if (phase == SetupPhase.downloading) ...[
                    const SizedBox(height: AppSpace.s16),
                    Text(
                      'Keep the app open until this finishes. If it closes, it continues from here next time.',
                      style: t.body.copyWith(color: c.onObsidianMuted),
                    ),
                  ],
                ],
              ),
            ),
          if (s != null) ...[
            const SizedBox(height: AppSpace.s16),
            for (final p in s.packs)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s8),
                child: BentoCard.inner(
                  child: Row(
                    children: [
                      Expanded(child: Text(p.title, style: t.body)),
                      Text(
                        s.receivedOf(p) >= p.bytes ? 'Ready' : _mb(p.bytes.toDouble()),
                        style: t.metricSmall.copyWith(
                          color: s.receivedOf(p) >= p.bytes ? c.offlineReady : c.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (phase == SetupPhase.needsConsent && s != null) ...[
            const SizedBox(height: AppSpace.s16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You are on mobile data', style: t.title),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    'The download is about ${_mb(s.missingBytes.toDouble())}. Connect to Wi-Fi, or continue '
                    'over mobile data.',
                    style: t.body,
                  ),
                  const SizedBox(height: AppSpace.s16),
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(label: 'Use mobile data', onPressed: s.allowMobileData),
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                        child: PillButton(
                          label: 'Check again',
                          style: PillButtonStyle.light,
                          onPressed: s.run,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (phase == SetupPhase.failed && s != null) ...[
            const SizedBox(height: AppSpace.s16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Download stopped', style: t.title),
                  const SizedBox(height: AppSpace.s8),
                  Text(s.error ?? '', style: t.body),
                  const SizedBox(height: AppSpace.s16),
                  PillButton(label: 'Retry', onPressed: s.run),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _phaseLabel(SetupPhase p) => switch (p) {
    SetupPhase.checking => 'Checking',
    SetupPhase.needsConsent => 'Waiting',
    SetupPhase.downloading => 'Downloading',
    SetupPhase.failed => 'Stopped',
    SetupPhase.done => 'Ready',
  };
}

String _mb(double bytes) => '${(bytes / 1e6).toStringAsFixed(bytes < 1e7 ? 1 : 0)} MB';

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color, required this.track});

  final double fraction;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        key: const Key('setup-progress-track'),
        height: 8,
        child: DecoratedBox(
          decoration: BoxDecoration(color: track),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction.clamp(0.0, 1.0),
              heightFactor: 1, // without it the empty fill collapses to 0 px tall
              child: DecoratedBox(key: const Key('setup-progress-fill'), decoration: BoxDecoration(color: color)),
            ),
          ),
        ),
      ),
    );
  }
}
