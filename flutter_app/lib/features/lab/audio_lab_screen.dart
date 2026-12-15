import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio/audio_recorder_service.dart';
import '../../core/audio/recording_session.dart';
import '../../core/audio/vad_chunker.dart';
import '../../core/settings/translation_targets.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/pill_button.dart';
import '../../core/theme/pill_chip.dart';
import '../live/widgets/amplitude_bars.dart';
import '../live/widgets/caption_bubble.dart';

/// Hidden `/audio-lab` route: record or replay a saved recording, watch chunks and captions, and measure
/// recognition speed. Not the Live tab (that is Phase 3).
class AudioLabScreen extends ConsumerStatefulWidget {
  const AudioLabScreen({super.key});

  static const route = '/audio-lab';

  @override
  ConsumerState<AudioLabScreen> createState() => _AudioLabScreenState();
}

class _AudioLabScreenState extends ConsumerState<AudioLabScreen> {
  late final _session = RecordingSession(translation: ref.read(translationServiceProvider));
  final _levels = List<double>.filled(14, 0, growable: true);
  Timer? _ticker;
  String? _message;
  List<(File, double)> _recordings = const []; // newest first, with length in seconds

  AudioRecorderService get _rec => _session.recorder;

  @override
  void initState() {
    super.initState();
    _rec.level.addListener(_onLevel);
    unawaited(_loadRecordings());
  }

  Future<void> _loadRecordings() async {
    final dir = Directory('${(await RecordingSession.filesDir()).path}/sessions');
    if (!dir.existsSync()) return;
    final wavs = [
      for (final d in dir.listSync().whereType<Directory>())
        if (File('${d.path}/audio.wav').existsSync()) File('${d.path}/audio.wav'),
    ]..sort((a, b) => b.path.compareTo(a.path));
    if (!mounted) return;
    setState(() => _recordings = [for (final f in wavs.take(5)) (f, (f.lengthSync() - 44) / 32000)]);
  }

  /// Switching a language on fetches its pack now, while there may still be internet.
  Future<void> _toggleLanguage(String code, bool on) async {
    await ref.read(translationTargetsProvider.notifier).set(code, on: on);
    if (!on) return;
    try {
      await ref.read(translationServiceProvider).ensurePacks();
    } catch (e) {
      if (mounted) setState(() => _message = 'Could not download the ${kTranslationLanguages[code]} pack: $e');
    }
  }

  Future<void> _replay(File wav, {required bool realTime}) async {
    setState(() => _message = null);
    try {
      await _session.startReplay(wav, realTime: realTime);
    } catch (e) {
      setState(() => _message = '$e');
    }
  }

  void _onLevel() {
    _levels
      ..removeAt(0)
      ..add(_rec.level.value);
  }

  Future<void> _start() async {
    setState(() => _message = null);
    try {
      await _session.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => setState(() {}));
    } catch (e) {
      setState(() => _message = '$e');
    }
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    final file = await _session.stop();
    setState(() => _message = file == null ? null : 'Saved ${file.path}');
    unawaited(_loadRecordings());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _rec.level.removeListener(_onLevel);
    unawaited(_session.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final targets = ref.watch(translationTargetsProvider);

    return AuraScaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _rec.status,
          _rec.error,
          _session.chunks,
          _session.vadStatus,
          _session.slowestFeedMs,
          _session.captions,
          _session.tentative,
          _session.asrStatus,
          _session.lastDecodeMs,
          _session.maxQueueDepth,
          _session.replaying,
          _session.replayResult,
          _session.tentativeTranslations,
        ]),
        builder: (context, _) {
          final status = _rec.status.value;
          final chunks = _session.chunks.value;
          final captions = _session.captions.value;
          final tentative = _session.tentative.value;
          final replaying = _session.replaying.value;
          final active = status != RecorderStatus.idle || replaying;
          return ListView(
            padding: const EdgeInsets.only(top: AppSpace.s24, bottom: AppSpace.s48),
            children: [
              Text('Audio', style: t.heroLight),
              Text('lab', style: t.heroBold),
              const SizedBox(height: AppSpace.s8),
              Text(
                _session.vadStatus.value.isEmpty ? 'Phase 2 · recorder, chunker, recognition' : _session.vadStatus.value,
                style: t.bodyMuted,
              ),
              if (_session.asrStatus.value.isNotEmpty) Text(_session.asrStatus.value, style: t.bodyMuted),
              const SizedBox(height: AppSpace.s16),
              Wrap(
                spacing: AppSpace.s8,
                runSpacing: AppSpace.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Translate into', style: t.bodyMuted),
                  for (final MapEntry(key: code, value: name) in kTranslationLanguages.entries)
                    PillChip(
                      label: name,
                      selected: targets.contains(code),
                      onTap: () => _toggleLanguage(code, !targets.contains(code)),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.s24),
              BentoCard(
                surface: BentoSurface.obsidian,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _StatusDot(status: status),
                        const SizedBox(width: AppSpace.s8),
                        Text(_statusLabel(status), style: t.label.copyWith(color: c.onObsidianMuted)),
                        const Spacer(),
                        Text(
                          '${chunks.length} chunks',
                          style: t.metricSmall.copyWith(color: c.onObsidianMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _clock(_rec.recorded),
                              style: t.metricLarge.copyWith(color: c.onObsidian),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s16),
                        AmplitudeBars(levels: List.of(_levels), color: c.accent),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s24),
                    Row(
                      children: [
                        if (!active)
                          Expanded(
                            child: PillButton(
                              label: 'Start recording',
                              icon: AppIcon.microphone.fill,
                              style: PillButtonStyle.accent,
                              onPressed: _start,
                            ),
                          )
                        else ...[
                          Expanded(
                            child: PillButton(
                              label: 'Stop',
                              icon: AppIcon.stop.fill,
                              style: PillButtonStyle.light,
                              onPressed: status == RecorderStatus.stopping ? null : _stop,
                            ),
                          ),
                          const SizedBox(width: AppSpace.s16),
                          Expanded(
                            child: switch (status) {
                              RecorderStatus.paused || RecorderStatus.interrupted => PillButton(
                                label: 'Resume',
                                icon: AppIcon.microphone.fill,
                                style: PillButtonStyle.accent,
                                onPressed: _rec.resume,
                              ),
                              _ => PillButton(
                                label: 'Pause',
                                style: PillButtonStyle.accent,
                                onPressed: status == RecorderStatus.recording ? _rec.pause : null,
                              ),
                            },
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s16),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: 'Slowest VAD step (worker)',
                      icon: AppIcon.lightning.regular,
                      value: _session.slowestFeedMs.value.toStringAsFixed(1),
                      unit: 'ms',
                    ),
                  ),
                  const SizedBox(width: AppSpace.s16),
                  Expanded(
                    child: _Stat(
                      label: 'Longest chunk',
                      icon: AppIcon.timer.regular,
                      value: chunks.isEmpty
                          ? '–'
                          : (chunks.map((ch) => ch.duration.inMilliseconds).reduce((a, b) => a > b ? a : b) / 1000)
                                .toStringAsFixed(1),
                      unit: 's',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s16),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: 'Decode (last chunk)',
                      icon: AppIcon.sparkle.regular,
                      value: captions.isEmpty ? '–' : (_session.lastDecodeMs.value / 1000).toStringAsFixed(2),
                      unit: 's',
                    ),
                  ),
                  const SizedBox(width: AppSpace.s16),
                  Expanded(
                    child: _Stat(
                      label: 'Queue (most waiting)',
                      icon: AppIcon.stack.regular,
                      value: '${_session.maxQueueDepth.value}',
                      unit: 'chunks',
                    ),
                  ),
                ],
              ),
              if (_rec.error.value != null || _message != null) ...[
                const SizedBox(height: AppSpace.s16),
                BentoCard(
                  surface: BentoSurface.inset,
                  child: Text('${_rec.error.value ?? _message}', style: t.bodyMuted),
                ),
              ],
              if (_session.replayResult.value.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s16),
                BentoCard(
                  surface: BentoSurface.inset,
                  child: Text(_session.replayResult.value, style: t.body),
                ),
              ],
              if (!active && _recordings.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s16),
                BentoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Replay a recording', style: t.title),
                      const SizedBox(height: AppSpace.s4),
                      Text('Feeds it through chunking and recognition, to test without speaking.', style: t.bodyMuted),
                      for (final (wav, secs) in _recordings) ...[
                        const SizedBox(height: AppSpace.s16),
                        Text(
                          '${wav.parent.path.split('/').last} · ${secs.toStringAsFixed(0)} s',
                          style: t.metricSmall,
                        ),
                        const SizedBox(height: AppSpace.s8),
                        Wrap(
                          spacing: AppSpace.s8,
                          runSpacing: AppSpace.s8,
                          children: [
                            PillChip(label: 'Real time', onTap: () => _replay(wav, realTime: true)),
                            PillChip(label: 'As fast as possible', onTap: () => _replay(wav, realTime: false)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.s24),
              if (tentative.isNotEmpty) ...[
                CaptionBubble(
                  russian: tentative,
                  tentative: true,
                  translations: _lines(_session.tentativeTranslations.value, targets),
                ),
                const SizedBox(height: AppSpace.s8),
              ],
              // Newest first, so the latest caption is in view without scrolling.
              for (final cap in captions.reversed.take(50)) ...[
                CaptionBubble(
                  russian: cap.text.isEmpty ? '…' : cap.text,
                  translations: _lines(cap.translations, targets),
                  timestamp: _clock(Duration(milliseconds: cap.startSample ~/ 16)),
                ),
                const SizedBox(height: AppSpace.s8),
              ],
              // Without recognition, show the raw chunks instead.
              if (captions.isEmpty && tentative.isEmpty)
                for (final ch in chunks.reversed.take(30)) ...[
                  _ChunkRow(chunk: ch),
                  const SizedBox(height: AppSpace.s8),
                ],
            ],
          );
        },
      ),
    );
  }
}

/// Translation lines in a fixed order (EN, then ID), only for languages still switched on.
List<Translation> _lines(Map<String, String> t, Set<String> targets) => [
  for (final code in kTranslationLanguages.keys)
    if (targets.contains(code) && t[code] != null) (lang: code.toUpperCase(), text: t[code]!),
];

String _statusLabel(RecorderStatus s) => switch (s) {
  RecorderStatus.idle => 'Ready',
  RecorderStatus.starting => 'Starting',
  RecorderStatus.recording => 'Recording',
  RecorderStatus.paused => 'Paused',
  RecorderStatus.interrupted => 'Interrupted by another app',
  RecorderStatus.stopping => 'Saving',
};

String _clock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});
  final RecorderStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: status == RecorderStatus.recording ? c.recording : c.onObsidianMuted,
        shape: BoxShape.circle,
      ),
    );
    if (status != RecorderStatus.recording) return dot;
    return dot
        .animate(onPlay: (ctl) => ctl.repeat(reverse: true))
        .fade(begin: 1, end: 0.35, duration: 900.ms, curve: Curves.easeInOut);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.icon, required this.value, required this.unit});
  final String label;
  final IconData icon;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: t.bodyMuted, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Icon(icon, size: 20, color: c.inkMuted),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: value, style: t.metric),
                TextSpan(text: ' $unit', style: t.metricSmall.copyWith(color: c.inkMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChunkRow extends StatelessWidget {
  const _ChunkRow({required this.chunk});
  final AudioChunk chunk;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final startSec = chunk.start.inMilliseconds / 1000;
    final durSec = chunk.duration.inMilliseconds / 1000;
    return BentoCard(
      surface: BentoSurface.inset,
      child: Row(
        children: [
          Text('#${chunk.index}', style: t.metricSmall),
          const SizedBox(width: AppSpace.s16),
          Expanded(
            child: Text(
              '${startSec.toStringAsFixed(1)} s · ${durSec.toStringAsFixed(1)} s long',
              style: t.metricSmall.copyWith(color: c.inkMuted),
            ),
          ),
          Text(chunk.end == ChunkEnd.pause ? 'pause' : 'cut', style: t.label),
        ],
      ),
    );
  }
}
