import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/audio/audio_recorder_service.dart';
import '../../core/audio/recording_session.dart';
import '../../core/audio/vad_chunker.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/pill_button.dart';
import '../live/widgets/amplitude_bars.dart';

/// Hidden `/audio-lab` route for Phase 1: record, watch the chunks the VAD produces, and check
/// that recording survives a locked screen. Not the Live tab (that is Phase 3).
class AudioLabScreen extends StatefulWidget {
  const AudioLabScreen({super.key});

  static const route = '/audio-lab';

  @override
  State<AudioLabScreen> createState() => _AudioLabScreenState();
}

class _AudioLabScreenState extends State<AudioLabScreen> {
  final _session = RecordingSession();
  final _levels = List<double>.filled(14, 0, growable: true);
  Timer? _ticker;
  String? _message;

  AudioRecorderService get _rec => _session.recorder;

  @override
  void initState() {
    super.initState();
    _rec.level.addListener(_onLevel);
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

    return AuraScaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _rec.status,
          _rec.error,
          _session.chunks,
          _session.vadStatus,
          _session.slowestFeedMs,
        ]),
        builder: (context, _) {
          final status = _rec.status.value;
          final chunks = _session.chunks.value;
          final active = status != RecorderStatus.idle;
          return ListView(
            padding: const EdgeInsets.only(top: AppSpace.s24, bottom: AppSpace.s48),
            children: [
              Text('Audio', style: t.heroLight),
              Text('lab', style: t.heroBold),
              const SizedBox(height: AppSpace.s8),
              Text(
                _session.vadStatus.value.isEmpty ? 'Phase 1 · recorder and chunker' : _session.vadStatus.value,
                style: t.bodyMuted,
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
              if (_rec.error.value != null || _message != null) ...[
                const SizedBox(height: AppSpace.s16),
                BentoCard(
                  surface: BentoSurface.inset,
                  child: Text('${_rec.error.value ?? _message}', style: t.bodyMuted),
                ),
              ],
              const SizedBox(height: AppSpace.s24),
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
