import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/asr/asr_engine.dart';
import '../../core/audio/audio_format.dart';
import '../../core/audio/audio_recorder_service.dart';
import '../../core/audio/recording_session.dart';
import '../../core/history/session_store.dart';
import '../../core/live/live_providers.dart';
import '../../core/settings/translation_targets.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';
import '../../core/theme/pill_chip.dart';
import '../summary/live_summary.dart';
import 'widgets/amplitude_bars.dart';
import 'widgets/caption_bubble.dart';

/// Recording and live captions. The newest caption is at the bottom and the list follows it, unless you scroll up to
/// re-read; then a "Live" pill brings you back.
class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key, required this.onOpenSession});

  final ValueChanged<String> onOpenSession;

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  late final RecordingSession _session = ref.read(recordingSessionProvider);
  final _levels = List<double>.filled(16, 0, growable: true);
  final _scroll = ScrollController();
  Timer? _ticker;
  String? _error;
  bool _following = true;

  AudioRecorderService get _rec => _session.recorder;

  @override
  void initState() {
    super.initState();
    _rec.level.addListener(_onLevel);
    _scroll.addListener(() {
      final following = !_scroll.hasClients || _scroll.offset < 48;
      if (following != _following) setState(() => _following = following);
    });
    // Came back to this tab during a recording: keep the clock ticking.
    if (_rec.status.value != RecorderStatus.idle) _startTicker();
  }

  void _onLevel() => _levels
    ..removeAt(0)
    ..add(_rec.level.value);

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _start() async {
    HapticFeedback.mediumImpact();
    setState(() => _error = null);
    ref.read(liveSummaryProvider.notifier).reset();
    try {
      await _session.start();
      _startTicker();
      ref.invalidate(historyProvider);
    } on MicrophoneDeniedException {
      setState(
        () => _error =
            'Арислушай needs the microphone to hear the lecture. Allow it in the phone settings, then tap Start again.',
      );
    } catch (e) {
      setState(() => _error = 'Recording could not start: $e');
    }
  }

  Future<void> _stop() async {
    HapticFeedback.mediumImpact();
    _ticker?.cancel();
    await _session.stop();
    ref.invalidate(historyProvider);
    final id = _session.lastSaved.value;
    if (id != null) unawaited(ref.read(liveSummaryProvider.notifier).finishRecording(id, _session.captions.value));
    if (mounted) setState(() {});
  }

  void _jumpToLive() => _scroll.animateTo(0, duration: AppMotion.standard, curve: AppMotion.curve);

  @override
  void dispose() {
    _ticker?.cancel();
    _rec.level.removeListener(_onLevel);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targets = ref.watch(translationTargetsProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        _rec.status,
        _session.captions,
        _session.tentative,
        _session.tentativeTranslations,
        _session.lastSaved,
        _session.asrStatus,
      ]),
      builder: (context, _) {
        final status = _rec.status.value;
        final recording = status != RecorderStatus.idle;
        final captions = _session.captions.value;
        final tentative = _session.tentative.value;
        final saved = !recording ? _session.lastSaved.value : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpace.s16),
            _Header(recording: recording),
            const SizedBox(height: AppSpace.s16),
            _RecorderCard(
              status: status,
              elapsed: _rec.recorded,
              levels: List.of(_levels),
              onStart: _start,
              onStop: _stop,
              onPause: _rec.pause,
              onResume: _rec.resume,
            ),
            const SizedBox(height: AppSpace.s16),
            _LanguageRow(targets: targets),
            if (_error != null) ...[const SizedBox(height: AppSpace.s16), _ErrorCard(message: _error!)],
            const SizedBox(height: AppSpace.s8),
            Expanded(
              child: captions.isEmpty && tentative.isEmpty && saved == null
                  ? (recording ? const _Listening() : const _ReadyEmpty())
                  : Stack(
                      children: [
                        _CaptionStream(
                          controller: _scroll,
                          captions: captions,
                          tentative: tentative,
                          tentativeTranslations: _session.tentativeTranslations.value,
                          targets: targets,
                          footer: [
                            if (recording) const LiveSummaryCard(),
                            if (saved != null) ...[
                              const LiveSummaryCard(),
                              _SavedCard(onOpen: () => widget.onOpenSession(saved)),
                            ],
                          ],
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 104,
                          child: IgnorePointer(
                            ignoring: _following,
                            child: AnimatedOpacity(
                              opacity: _following ? 0 : 1,
                              duration: AppMotion.standard,
                              child: Center(child: _JumpPill(onTap: _jumpToLive)),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.recording});
  final bool recording;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text('Арислушай', style: t.title.copyWith(fontWeight: FontWeight.w700)),
        ),
        Icon(AppIcon.shield.regular, size: 18, color: c.offlineReady),
        const SizedBox(width: 6),
        Text('On this phone', style: t.label.copyWith(color: c.inkMuted)),
      ],
    );
  }
}

class _RecorderCard extends StatelessWidget {
  const _RecorderCard({
    required this.status,
    required this.elapsed,
    required this.levels,
    required this.onStart,
    required this.onStop,
    required this.onPause,
    required this.onResume,
  });

  final RecorderStatus status;
  final Duration elapsed;
  final List<double> levels;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onPause;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final idle = status == RecorderStatus.idle;
    return BentoCard(
      surface: BentoSurface.obsidian,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _StatusDot(recording: status == RecorderStatus.recording),
              const SizedBox(width: AppSpace.s8),
              Text(_statusLabel(status), style: t.label.copyWith(color: c.onObsidianMuted)),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatClock(elapsed.inMilliseconds), style: t.metricLarge.copyWith(color: c.onObsidian)),
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              AmplitudeBars(levels: idle ? List.filled(levels.length, 0) : levels, color: c.accent),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          if (idle)
            PillButton(
              label: 'Start recording',
              icon: AppIcon.microphone.fill,
              style: PillButtonStyle.accent,
              onPressed: onStart,
            )
          else
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: 'Stop',
                    icon: AppIcon.stop.fill,
                    style: PillButtonStyle.light,
                    onPressed: status == RecorderStatus.stopping ? null : onStop,
                  ),
                ),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: switch (status) {
                    RecorderStatus.paused || RecorderStatus.interrupted => PillButton(
                      label: 'Resume',
                      icon: AppIcon.microphone.fill,
                      style: PillButtonStyle.accent,
                      onPressed: onResume,
                    ),
                    _ => const SummaryButton(),
                  },
                ),
              ],
            ),
          if (status == RecorderStatus.recording) ...[
            const SizedBox(height: AppSpace.s8),
            Center(
              child: GestureDetector(
                onTap: onPause,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s8),
                  child: Text('Pause', style: t.label.copyWith(color: c.onObsidianMuted)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _statusLabel(RecorderStatus s) => switch (s) {
  RecorderStatus.idle => 'Ready to record',
  RecorderStatus.starting => 'Starting',
  RecorderStatus.recording => 'Recording',
  RecorderStatus.paused => 'Paused',
  RecorderStatus.interrupted => 'Paused by another app',
  RecorderStatus.stopping => 'Saving',
};

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.recording});
  final bool recording;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: recording ? c.recording : c.onObsidianMuted, shape: BoxShape.circle),
    );
    if (!recording || MediaQuery.disableAnimationsOf(context)) return dot;
    return dot
        .animate(onPlay: (ctl) => ctl.repeat(reverse: true))
        .fade(begin: 1, end: 0.35, duration: 900.ms, curve: Curves.easeInOut);
  }
}

/// Which translations appear under each caption. Russian is always shown.
class _LanguageRow extends ConsumerWidget {
  const _LanguageRow({required this.targets});
  final Set<String> targets;

  Future<void> _toggle(BuildContext context, WidgetRef ref, String code) async {
    final on = !targets.contains(code);
    await ref.read(translationTargetsProvider.notifier).set(code, on: on);
    if (!on) return;
    try {
      await ref.read(translationServiceProvider).ensurePacks();
    } catch (_) {
      if (context.mounted) {
        showToast(
          context,
          '${kTranslationLanguages[code]} needs a one-time download. Connect to the internet and try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    return Row(
      children: [
        Text('Translate into', style: t.bodyMuted),
        const SizedBox(width: AppSpace.s8),
        for (final MapEntry(key: code, value: name) in kTranslationLanguages.entries) ...[
          PillChip(label: name, selected: targets.contains(code), onTap: () => _toggle(context, ref, code)),
          const SizedBox(width: AppSpace.s8),
        ],
      ],
    );
  }
}

class _CaptionStream extends StatelessWidget {
  const _CaptionStream({
    required this.controller,
    required this.captions,
    required this.tentative,
    required this.tentativeTranslations,
    required this.targets,
    required this.footer,
  });

  final ScrollController controller;
  final List<Caption> captions;
  final String tentative;
  final Map<String, String> tentativeTranslations;
  final Set<String> targets;

  /// Shown under the newest caption (summary, "saved to History").
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final c in captions)
        if (c.text.isNotEmpty) c,
    ];
    // Reversed: index 0 is the bottom, so the list follows new captions without any scrolling code.
    final items = <Widget>[
      ...footer.reversed,
      if (tentative.isNotEmpty)
        CaptionBubble(
          russian: tentative,
          tentative: true,
          translations: translationLines(tentativeTranslations, targets),
        ),
      for (final c in shown.reversed)
        _CopyableCaption(
          text: c.text,
          child: CaptionBubble(
            russian: c.text,
            translations: translationLines(c.translations, targets),
            timestamp: formatClock(c.startSample * 1000 ~/ kSampleRate),
          ),
        ),
    ];
    return ListView.separated(
      controller: controller,
      reverse: true,
      padding: const EdgeInsets.only(top: AppSpace.s8, bottom: 112),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpace.s8),
      itemBuilder: (_, i) => items[i],
    );
  }
}

/// Translation lines in a fixed order (EN, then ID), only for languages still switched on.
List<Translation> translationLines(Map<String, String> t, Set<String> targets) => [
  for (final code in kTranslationLanguages.keys)
    if (targets.contains(code) && t[code] != null) (lang: code.toUpperCase(), text: t[code]!),
];

/// Long-press copies the Russian text of one caption.
class _CopyableCaption extends StatelessWidget {
  const _CopyableCaption({required this.text, required this.child});
  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    onLongPressHint: 'Copy caption',
    child: GestureDetector(
      onLongPress: () async {
        await Clipboard.setData(ClipboardData(text: text));
        HapticFeedback.selectionClick();
        if (context.mounted) showToast(context, 'Caption copied');
      },
      child: child,
    ),
  );
}

class _JumpPill extends StatelessWidget {
  const _JumpPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Jump to the newest caption',
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(color: c.obsidian, borderRadius: BorderRadius.circular(AppRadius.pill)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcon.arrowDown.regular, size: 16, color: c.accent),
                const SizedBox(width: 6),
                Text('Live', style: context.type.chip.copyWith(color: c.onObsidian)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedCard extends StatelessWidget {
  const _SavedCard({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return BentoCard(
      onTap: onOpen,
      semanticLabel: 'Saved to History. Open the transcript',
      child: Row(
        children: [
          Icon(AppIcon.checkCircle.fill, color: c.offlineReady, size: 24),
          const SizedBox(width: AppSpace.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Saved to History', style: t.body.copyWith(fontWeight: FontWeight.w600)),
                Text('Open it to copy or share the transcript.', style: t.bodyMuted),
              ],
            ),
          ),
          Icon(AppIcon.caretRight.regular, color: c.inkMuted, size: 20),
        ],
      ),
    );
  }
}

class _ReadyEmpty extends StatelessWidget {
  const _ReadyEmpty();

  @override
  Widget build(BuildContext context) => const EmptyState(
    illustration: 'studio_microphone',
    title: 'Ready when the lecture starts',
    body:
        'Put the phone near the speaker and tap Start recording. Russian captions appear here with your '
        'translations. Everything runs on this phone, even in airplane mode.',
  );
}

class _Listening extends StatelessWidget {
  const _Listening();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 96),
      child: Text(
        'Listening. Each caption appears a moment after a sentence ends.',
        style: context.type.bodyMuted,
        textAlign: TextAlign.center,
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return BentoCard(
      surface: BentoSurface.inset,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcon.warning.regular, color: c.recording, size: 22),
          const SizedBox(width: AppSpace.s16),
          Expanded(child: Text(message, style: context.type.body)),
        ],
      ),
    );
  }
}
