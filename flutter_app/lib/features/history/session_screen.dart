import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/ai/ai_client.dart';
import '../../core/audio/audio_recorder_service.dart';
import '../../core/audio/audio_format.dart';
import '../../core/history/session_store.dart';
import '../../core/live/live_providers.dart';
import '../../core/settings/translation_targets.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';
import '../../core/theme/pill_chip.dart';
import '../live/widgets/caption_bubble.dart';
import '../summary/live_summary.dart';
import 'history_screen.dart' show sessionHeading;

/// One saved recording: its summary, the whole transcript, and what you can do with it.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  bool _summarizing = false;
  bool _transcribing = false;

  /// Runs the saved audio through recognition, as fast as the phone can, into this recording's transcript.
  Future<void> _transcribe(SessionDetail d) async {
    final session = ref.read(recordingSessionProvider);
    if (session.recorder.status.value != RecorderStatus.idle || session.replaying.value) {
      showToast(context, 'Finish the recording or the speed test first.');
      return;
    }
    // Kept so the result still lands in History if this page is closed meanwhile.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _transcribing = true);
    var message = 'Transcript ready';
    try {
      final dir = Directory('${(await ref.read(sessionStoreProvider.future)).root.path}/${d.info.id}');
      await session.startReplay(File('${dir.path}/audio.wav'), realTime: false, saveTo: dir);
    } catch (e) {
      message = 'Transcription stopped: $e';
    }
    container
      ..invalidate(sessionDetailProvider(d.info.id))
      ..invalidate(historyProvider);
    if (!mounted) return;
    setState(() => _transcribing = false);
    showToast(context, message);
  }

  String _summaryError = '';

  /// Saved translations to show; all of them by default.
  Set<String>? _shown;

  Future<void> _summarize(SessionDetail d) async {
    setState(() {
      _summarizing = true;
      _summaryError = '';
    });
    try {
      await summarizeSaved(ref, d);
    } on AiException catch (e) {
      _summaryError = e.message;
    }
    if (mounted) setState(() => _summarizing = false);
  }

  Future<void> _copyAll(SessionDetail d, Set<String> langs) async {
    await Clipboard.setData(
      ClipboardData(text: exportText(d, languages: [...kTranslationLanguages.keys.where(langs.contains)])),
    );
    if (mounted) showToast(context, 'Transcript copied');
  }

  Future<void> _share(SessionDetail d, Set<String> langs, {required bool json}) async {
    final body = json ? exportJson(d) : exportText(d, languages: [...kTranslationLanguages.keys.where(langs.contains)]);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode(body), mimeType: json ? 'application/json' : 'text/plain')],
        fileNameOverrides: ['arislushai-${d.info.id}.${json ? 'json' : 'txt'}'],
        subject: d.info.title ?? 'Lecture transcript',
      ),
    );
  }

  Future<void> _delete(SessionDetail d) async {
    // The recorder is still writing into this folder.
    // sessionDir outlives the stop (Live links to the saved recording), so also ask the recorder.
    final session = ref.read(recordingSessionProvider);
    final live = session.sessionDir;
    if (session.recorder.status.value != RecorderStatus.idle &&
        live != null &&
        live.uri.pathSegments.where((s) => s.isNotEmpty).last == d.info.id) {
      showToast(context, 'Stop the recording before deleting it.');
      return;
    }
    final ok = await confirm(
      context,
      title: 'Delete this recording?',
      body: 'Its audio, transcript and summary are removed from this phone. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    await (await ref.read(sessionStoreProvider.future)).delete(d.info.id);
    ref.invalidate(historyProvider);
    if (mounted) {
      showToast(context, 'Recording deleted');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final detail = ref.watch(sessionDetailProvider(widget.id));
    final aiReady = ref.watch(aiSettingsProvider).value?.ready ?? false;
    return AuraScaffold(
      body: switch (detail) {
        AsyncData(value: final d) => Builder(
          builder: (context) {
            final saved = {for (final c in d.captions) ...c.translations.keys};
            final shown = _shown ?? saved;
            final hasSummary = d.summary != null && d.summary!.trim().isNotEmpty;
            final newSince = d.captions.length - d.summaryCovers;
            return ListView(
              padding: const EdgeInsets.only(top: AppSpace.s8, bottom: AppSpace.s48),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: BackLink(label: 'History', icon: AppIcon.caretLeft.regular),
                ),
                const SizedBox(height: AppSpace.s8),
                Text(sessionHeading(d.info), style: t.heroBold),
                const SizedBox(height: 4),
                Text(
                  '${formatDateTime(d.info.startedAt)}, ${formatLength(d.info.durationSec)}, ${d.captions.length} captions',
                  style: t.bodyMuted,
                ),
                const SizedBox(height: AppSpace.s16),
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  children: [
                    // Nothing to copy or share until there is a transcript.
                    if (d.captions.isNotEmpty) ...[
                      PillChip(
                        label: 'Copy all',
                        leading: Icon(AppIcon.copy.regular, size: 16),
                        onTap: () => _copyAll(d, shown),
                      ),
                      PillChip(
                        label: 'Share text',
                        leading: Icon(AppIcon.share.regular, size: 16),
                        onTap: () => _share(d, shown, json: false),
                      ),
                      PillChip(
                        label: 'Share JSON',
                        leading: Icon(AppIcon.fileText.regular, size: 16),
                        onTap: () => _share(d, shown, json: true),
                      ),
                    ],
                    PillChip(label: 'Delete', leading: Icon(AppIcon.trash.regular, size: 16), onTap: () => _delete(d)),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                if (!d.info.transcribed) ...[
                  _TranscribeCard(detail: d, running: _transcribing, onStart: () => _transcribe(d)),
                  const SizedBox(height: AppSpace.s16),
                ],
                if (d.captions.isNotEmpty)
                  SummaryPanel(
                    title: hasSummary ? 'Summary' : 'No summary yet',
                    text: hasSummary ? d.summary! : '',
                    running: _summarizing,
                    error: _summaryError.isNotEmpty
                        ? _summaryError
                        : (!aiReady && !hasSummary
                              ? 'Add an API key in Settings, AI summaries, to summarize recordings.'
                              : ''),
                    action: aiReady && !_summarizing && (!hasSummary || newSince > 0)
                        ? PillButton(
                            label: hasSummary ? 'Update summary' : 'Summarize',
                            icon: AppIcon.sparkle.fill,
                            onPressed: () => _summarize(d),
                          )
                        : null,
                  ),
                if (saved.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s16),
                  Row(
                    children: [
                      Text('Show', style: t.bodyMuted),
                      const SizedBox(width: AppSpace.s8),
                      for (final code in kTranslationLanguages.keys.where(saved.contains)) ...[
                        PillChip(
                          label: kTranslationLanguages[code]!,
                          selected: shown.contains(code),
                          onTap: () => setState(
                            () => _shown = shown.contains(code) ? ({...shown}..remove(code)) : {...shown, code},
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.s16),
                if (d.captions.isEmpty && d.info.transcribed)
                  Text('No speech was recognised in this recording.', style: t.bodyMuted)
                else
                  for (final c in d.captions) ...[
                    GestureDetector(
                      onLongPress: () async {
                        await Clipboard.setData(ClipboardData(text: c.ru));
                        HapticFeedback.selectionClick();
                        if (context.mounted) showToast(context, 'Caption copied');
                      },
                      child: CaptionBubble(
                        russian: c.ru,
                        timestamp: formatClock(c.startMs),
                        translations: [
                          for (final code in kTranslationLanguages.keys)
                            if (shown.contains(code) && c.translations[code] != null)
                              (lang: code.toUpperCase(), text: c.translations[code]!),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                  ],
              ],
            );
          },
        ),
        AsyncError(:final error) => Center(
          child: Text('This recording could not be opened: $error', style: t.bodyMuted),
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// For audio saved before transcripts were kept (the 2.0 preview): offers to transcribe it now and shows progress.
class _TranscribeCard extends ConsumerWidget {
  const _TranscribeCard({required this.detail, required this.running, required this.onStart});

  final SessionDetail detail;
  final bool running;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    // Measured on a Galaxy A54: 0.04-0.09× the audio's length; slower phones get some headroom.
    final seconds = detail.info.durationSec * 0.15;
    final eta = seconds < 60 ? 'under a minute' : 'about ${(seconds / 60).ceil()} minutes';
    return BentoCard(
      surface: BentoSurface.glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Illustration('studio_microphone', size: 40),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text('Audio only', style: t.body.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          if (!running)
            Text(
              'This recording was made before transcripts were saved. Its audio is still here: transcribe it now, on '
              'this phone, in $eta.',
              style: t.bodyMuted,
            )
          else
            ValueListenableBuilder(
              valueListenable: ref.read(recordingSessionProvider).captions,
              builder: (context, captions, _) {
                final heard = captions.isEmpty
                    ? 0.0
                    : (captions.last.startSample + captions.last.lengthSamples) / kSampleRate;
                final pct = detail.info.durationSec <= 0
                    ? 0
                    : (heard / detail.info.durationSec * 100).clamp(0, 99).floor();
                return Text(
                  'Transcribing… $pct%, ${captions.length} captions so far. Keep the app open.',
                  style: t.bodyMuted,
                );
              },
            ),
          if (!running) ...[
            const SizedBox(height: AppSpace.s16),
            PillButton(
              label: 'Transcribe',
              icon: AppIcon.microphone.regular,
              style: PillButtonStyle.accent,
              onPressed: onStart,
            ),
          ],
        ],
      ),
    );
  }
}
