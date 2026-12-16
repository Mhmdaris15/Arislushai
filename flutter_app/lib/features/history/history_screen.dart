import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio/audio_recorder_service.dart';
import '../../core/history/session_store.dart';
import '../../core/live/live_providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';

/// Saved recordings, grouped by day, newest first.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.onOpen, required this.onRecord});

  final ValueChanged<String> onOpen;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    final history = ref.watch(historyProvider);
    final session = ref.watch(recordingSessionProvider);
    return ValueListenableBuilder(
      valueListenable: session.recorder.status,
      builder: (context, status, _) {
        final recordingId = status == RecorderStatus.idle
            ? null
            : session.sessionDir?.uri.pathSegments.where((s) => s.isNotEmpty).last;
        return switch (history) {
          AsyncData(:final value) when value.isEmpty => EmptyState(
            illustration: 'books',
            title: 'No recordings yet',
            body:
                'Every lecture you record is saved here with its transcript and translations, ready to read again, '
                'copy or share.',
            action: _TextButton(label: 'Go to Live', onTap: onRecord),
          ),
          AsyncData(:final value) => ListView(
            padding: const EdgeInsets.only(top: AppSpace.s24, bottom: 120),
            children: [
              Text('Your', style: t.heroLight),
              Text('lectures', style: t.heroBold),
              for (final (day, items) in _byDay(value)) ...[
                const SizedBox(height: AppSpace.s24),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: AppSpace.s8),
                  child: Text(day, style: t.bodyMuted.copyWith(fontWeight: FontWeight.w600)),
                ),
                for (final s in items) ...[
                  _SessionCard(info: s, recordingNow: s.id == recordingId, onTap: () => onOpen(s.id)),
                  const SizedBox(height: AppSpace.s8),
                ],
              ],
            ],
          ),
          AsyncError(:final error) => EmptyState(
            illustration: 'books',
            title: 'History could not be read',
            body: '$error',
          ),
          _ => const SizedBox.shrink(),
        };
      },
    );
  }
}

/// "Today", "Yesterday", or "15 December 2026", each with its recordings.
List<(String, List<SessionInfo>)> _byDay(List<SessionInfo> all) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final out = <(String, List<SessionInfo>)>[];
  for (final s in all) {
    final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
    final label = switch (today.difference(d).inDays) {
      0 => 'Today',
      1 => 'Yesterday',
      _ => formatDateTime(d).split(',').first,
    };
    if (out.isEmpty || out.last.$1 != label) out.add((label, []));
    out.last.$2.add(s);
  }
  return out;
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.info, required this.recordingNow, required this.onTap});

  final SessionInfo info;
  final bool recordingNow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final time = formatDateTime(info.startedAt).split(', ').last;
    final heading = sessionHeading(info);
    final sub = recordingNow ? 'Recording now' : '${formatLength(info.durationSec)}, started $time';
    return BentoCard(
      onTap: onTap,
      semanticLabel: '$heading. $sub',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  heading,
                  style: t.body.copyWith(fontWeight: FontWeight.w700),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Icon(AppIcon.caretRight.regular, size: 20, color: c.inkMuted),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (recordingNow) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c.recording, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Text(sub, style: t.bodyMuted),
            ],
          ),
          if (info.title != null && info.preview.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text(info.preview, style: t.bodyMuted, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}

/// What a recording is called: its AI title, else its first words, else what is true about it.
String sessionHeading(SessionInfo info) =>
    info.title ??
    (!info.transcribed
        ? 'Not transcribed yet'
        : info.preview.isEmpty
        ? 'No speech recognised'
        : _firstWords(info.preview));

String _firstWords(String s) {
  final words = s.split(' ');
  final w = words.take(8).join(' ');
  final head = w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}';
  return words.length > 8 ? '$head…' : head;
}

class _TextButton extends StatelessWidget {
  const _TextButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(color: c.obsidian, borderRadius: BorderRadius.circular(AppRadius.pill)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24, vertical: 14),
            child: Text(label, style: context.type.chip.copyWith(color: c.onObsidian)),
          ),
        ),
      ),
    );
  }
}
