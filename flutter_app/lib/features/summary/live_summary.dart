import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/ai/ai_client.dart';
import '../../core/ai/summary_prompt.dart';
import '../../core/asr/asr_engine.dart';
import '../../core/history/session_store.dart';
import '../../core/live/live_providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';

class LiveSummaryState {
  const LiveSummaryState({this.running = false, this.title = '', this.text = '', this.error = '', this.covered = 0});

  final bool running;
  final String title;
  final String text;
  final String error;

  /// How many captions [text] covers; the next request sends only the rest.
  final int covered;

  bool get visible => running || text.isNotEmpty || error.isNotEmpty;

  LiveSummaryState copyWith({bool? running, String? title, String? text, String? error, int? covered}) =>
      LiveSummaryState(
        running: running ?? this.running,
        title: title ?? this.title,
        text: text ?? this.text,
        error: error ?? this.error,
        covered: covered ?? this.covered,
      );
}

/// The summary of the recording in progress (one at a time, like the Kotlin app).
final liveSummaryProvider = NotifierProvider<LiveSummaryNotifier, LiveSummaryState>(LiveSummaryNotifier.new);

class LiveSummaryNotifier extends Notifier<LiveSummaryState> {
  @override
  LiveSummaryState build() => const LiveSummaryState();

  /// The request being written now, so a stop can wait for it instead of being skipped.
  Future<void>? _inFlight;

  void reset() => state = const LiveSummaryState();

  /// Summarizes what has been said so far, sending only the captions the current summary does not cover yet.
  Future<void> summarizeNow(List<Caption> captions) {
    final busy = _inFlight;
    if (busy != null) return busy;
    return _inFlight = _summarize(captions).whenComplete(() => _inFlight = null);
  }

  Future<void> _summarize(List<Caption> captions) async {
    final ai = await ref.read(aiSettingsProvider.future);
    if (!ai.ready) {
      state = state.copyWith(error: 'Add an API key in Settings, AI summaries, to summarize.');
      return;
    }
    final said = [
      for (final c in captions)
        if (c.text.isNotEmpty) c.text,
    ];
    if (said.length <= state.covered) {
      if (state.text.isEmpty) state = state.copyWith(error: 'Nothing to summarize yet. Wait for a few captions.');
      return;
    }
    state = state.copyWith(running: true, error: '');
    try {
      final reply = await ref
          .read(aiClientOf(ai.provider))
          .generate(
            apiKey: ai.apiKey,
            model: ai.model,
            system: summarySystemPrompt(ai.language),
            user: summaryRequest(transcript: said.skip(state.covered).join('\n'), previous: state.text),
          );
      final s = parseSummary(reply);
      state = LiveSummaryState(title: s.title, text: s.text, covered: said.length);
    } on AiException catch (e) {
      state = state.copyWith(running: false, error: e.message);
    }
  }

  /// When a recording stops: bring the summary up to date (if auto-summary is on) and save it with the recording, so
  /// History shows its title.
  Future<void> finishRecording(String sessionId, List<Caption> captions) async {
    final ai = await ref.read(aiSettingsProvider.future);
    // A summary tapped just before Stop covers only part of the recording: let it finish, then update it.
    await _inFlight;
    if (ai.ready && ai.autoSummary) await summarizeNow(captions);
    if (state.text.isEmpty) return;
    final store = await ref.read(sessionStoreProvider.future);
    await store.saveSummary(sessionId, title: state.title, summary: state.text, coveredCaptions: state.covered);
    ref
      ..invalidate(historyProvider)
      ..invalidate(sessionDetailProvider(sessionId));
  }
}

/// Summarizes a saved recording (all of it, or only what its saved summary does not cover) and saves the result.
Future<void> summarizeSaved(WidgetRef ref, SessionDetail d) async {
  final ai = await ref.read(aiSettingsProvider.future);
  if (!ai.ready) throw AiException('Add an API key in Settings, AI summaries, first.');
  final said = [for (final c in d.captions) c.ru];
  final fresh = d.summary == null || d.summaryCovers <= 0 || d.summaryCovers > said.length;
  final reply = await ref
      .read(aiClientOf(ai.provider))
      .generate(
        apiKey: ai.apiKey,
        model: ai.model,
        system: summarySystemPrompt(ai.language),
        user: summaryRequest(
          transcript: said.skip(fresh ? 0 : d.summaryCovers).join('\n'),
          previous: fresh ? null : d.summary,
        ),
      );
  final s = parseSummary(reply);
  final store = await ref.read(sessionStoreProvider.future);
  await store.saveSummary(d.info.id, title: s.title, summary: s.text, coveredCaptions: said.length);
  ref
    ..invalidate(historyProvider)
    ..invalidate(sessionDetailProvider(d.info.id));
}

/// "✦ Summary" in the recorder card.
class SummaryButton extends ConsumerWidget {
  const SummaryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(liveSummaryProvider.select((s) => s.running));
    return PillButton(
      label: running ? 'Summarizing' : 'Summary',
      icon: AppIcon.sparkle.fill,
      style: PillButtonStyle.accent,
      onPressed: running
          ? null
          : () =>
                ref.read(liveSummaryProvider.notifier).summarizeNow(ref.read(recordingSessionProvider).captions.value),
    );
  }
}

/// The running summary, under the newest caption.
class LiveSummaryCard extends ConsumerWidget {
  const LiveSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(liveSummaryProvider);
    if (!s.visible) return const SizedBox.shrink();
    return SummaryPanel(title: s.title, text: s.text, running: s.running, error: s.error);
  }
}

/// A summary as it is shown everywhere: sparkles, title, bullets, and a line for progress or trouble.
class SummaryPanel extends StatelessWidget {
  const SummaryPanel({
    super.key,
    required this.title,
    required this.text,
    this.running = false,
    this.error = '',
    this.action,
  });

  final String title;
  final String text;
  final bool running;
  final String error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return BentoCard(
      surface: BentoSurface.glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Illustration('sparkles', size: 36),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(title.isEmpty ? 'Summary' : title, style: t.body.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (text.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            for (final line in text.split('\n').where((l) => l.trim().isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (line.trimLeft().startsWith(RegExp(r'[-*•]'))) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 10),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        line.trimLeft().replaceFirst(RegExp(r'^[-*•]\s*'), '').replaceAll('**', ''),
                        style: t.body,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (running) ...[
            const SizedBox(height: AppSpace.s8),
            Text(text.isEmpty ? 'Writing the summary…' : 'Updating the summary…', style: t.bodyMuted),
          ],
          if (error.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(AppIcon.warning.regular, size: 18, color: c.recording),
                const SizedBox(width: AppSpace.s8),
                Expanded(child: Text(error, style: t.bodyMuted)),
              ],
            ),
          ],
          if (action != null) ...[const SizedBox(height: AppSpace.s16), action!],
        ],
      ),
    );
  }
}
