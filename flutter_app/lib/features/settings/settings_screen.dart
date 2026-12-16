import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/audio/recording_session.dart';
import '../../core/settings/translation_targets.dart';
import '../../core/telemetry/telemetry.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_chip.dart';
import '../../core/theme/theme_mode.dart';
import '../lab/audio_lab_screen.dart';
import 'ai_settings_screen.dart';
import 'feedback_screen.dart';

const kAppVersion = '2.1.0';

/// The size of everything under `sessions/`, for the storage line.
final _recordingsSizeProvider = FutureProvider.autoDispose<int>((ref) async {
  final dir = Directory('${(await RecordingSession.filesDir()).path}/sessions');
  if (!dir.existsSync()) return 0;
  var total = 0;
  await for (final e in dir.list(recursive: true)) {
    if (e is File) total += await e.length();
  }
  return total;
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    final c = context.colors;
    final targets = ref.watch(translationTargetsProvider);
    final ai = ref.watch(aiSettingsProvider).value;
    final mode = ref.watch(themeModeProvider);
    final size = ref.watch(_recordingsSizeProvider).value;
    final shareDiagnostics = ref.watch(telemetryConsentProvider);

    return ListView(
      padding: const EdgeInsets.only(top: AppSpace.s24, bottom: 120),
      children: [
        Text('Settings', style: t.heroBold),
        const SizedBox(height: AppSpace.s24),
        _Section(
          title: 'Translation',
          body: 'Russian captions are always shown. Each language is a one-time 30 MB download, then works offline.',
          child: Wrap(
            spacing: AppSpace.s8,
            children: [
              for (final MapEntry(key: code, value: name) in kTranslationLanguages.entries)
                PillChip(
                  label: name,
                  selected: targets.contains(code),
                  onTap: () async {
                    final on = !targets.contains(code);
                    await ref.read(translationTargetsProvider.notifier).set(code, on: on);
                    if (!on) return;
                    try {
                      await ref.read(translationServiceProvider).ensurePacks();
                    } catch (_) {
                      if (context.mounted) showToast(context, 'Connect to the internet once to download $name.');
                    }
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        _LinkCard(
          illustration: 'sparkles',
          title: 'AI summaries',
          body: ai == null
              ? ''
              : ai.ready
              ? 'On: ${ai.model.split('/').last} through ${ai.provider.company}. Written in ${ai.language}.'
              : 'Add a free Gemini or NVIDIA API key to get a title and summary for each lecture.',
          onTap: () => Navigator.of(context).push(fadeRoute((_) => const AiSettingsScreen())),
        ),
        const SizedBox(height: AppSpace.s16),
        _Section(
          title: 'Appearance',
          child: Wrap(
            spacing: AppSpace.s8,
            children: [
              for (final (m, label) in [
                (AppThemeMode.system, 'Like the phone'),
                (AppThemeMode.light, 'Light'),
                (AppThemeMode.dark, 'Dark'),
              ])
                PillChip(label: label, selected: mode == m, onTap: () => ref.read(themeModeProvider.notifier).set(m)),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        _LinkCard(
          illustration: 'high_voltage',
          title: 'Speed test',
          body: 'Replay a saved recording to see how fast this phone recognises speech.',
          onTap: () => Navigator.of(context).push(fadeRoute((_) => const AudioLabScreen())),
        ),
        const SizedBox(height: AppSpace.s16),
        _LinkCard(
          illustration: 'speech_balloon',
          title: 'Send feedback',
          body: 'Tell the owner what works, what breaks, or what you need in class.',
          onTap: () => Navigator.of(context).push(fadeRoute((_) => const FeedbackScreen())),
        ),
        const SizedBox(height: AppSpace.s16),
        _Section(
          title: 'Crash reports and usage',
          body:
              'Helps the app\'s owner fix crashes and slow spots: crash details, which screens are used, and how fast '
              'the app starts, with the phone model and Android version. Never audio, transcripts or summaries.',
          child: Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              PillChip(
                label: 'Share',
                selected: shareDiagnostics,
                onTap: () => ref.read(telemetryConsentProvider.notifier).set(true),
              ),
              PillChip(
                label: "Don't share",
                selected: !shareDiagnostics,
                onTap: () => ref.read(telemetryConsentProvider.notifier).set(false),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        _Section(
          title: 'Storage',
          body:
              'Recordings: ${size == null ? '…' : _mb(size)}. Speech models: 232 MB. Everything stays on this phone '
              'until you delete it or uninstall the app.',
        ),
        const SizedBox(height: AppSpace.s16),
        _Section(
          title: 'Арислушай $kAppVersion',
          body:
              'Offline Russian lecture captions with translation, for students.\n\n'
              'Built with sherpa-onnx (Apache 2.0), GigaAM v3 by the GigaChat team (MIT), Silero VAD (MIT), Google ML '
              'Kit translation, Fluent Emoji 3D by Microsoft (MIT), Phosphor icons (MIT), Plus Jakarta Sans and '
              'JetBrains Mono (OFL).',
          child: Row(
            children: [
              Icon(AppIcon.shield.regular, size: 18, color: c.offlineReady),
              const SizedBox(width: AppSpace.s8),
              Expanded(child: Text('Audio never leaves the phone.', style: t.bodyMuted)),
            ],
          ),
        ),
      ],
    );
  }
}

String _mb(int bytes) =>
    bytes < 1 << 20 ? '${(bytes / 1024).round()} KB' : '${(bytes / (1 << 20)).toStringAsFixed(0)} MB';

class _Section extends StatelessWidget {
  const _Section({required this.title, this.body, this.child});

  final String title;
  final String? body;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.body.copyWith(fontWeight: FontWeight.w700)),
          if (body != null) ...[const SizedBox(height: 4), Text(body!, style: t.bodyMuted)],
          if (child != null) ...[const SizedBox(height: AppSpace.s16), child!],
        ],
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.illustration, required this.title, required this.body, required this.onTap});

  final String illustration;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    return BentoCard(
      onTap: onTap,
      semanticLabel: '$title. $body',
      child: Row(
        children: [
          Illustration(illustration, size: 48),
          const SizedBox(width: AppSpace.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.body.copyWith(fontWeight: FontWeight.w700)),
                if (body.isNotEmpty) ...[const SizedBox(height: 2), Text(body, style: t.bodyMuted)],
              ],
            ),
          ),
          Icon(AppIcon.caretRight.regular, size: 20, color: c.inkMuted),
        ],
      ),
    );
  }
}
