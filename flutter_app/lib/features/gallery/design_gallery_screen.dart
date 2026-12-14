import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/floating_nav_bar.dart';
import '../../core/theme/pill_button.dart';
import '../../core/theme/pill_chip.dart';
import '../../core/theme/theme_mode.dart';
import '../live/widgets/amplitude_bars.dart';
import '../live/widgets/caption_bubble.dart';

/// Hidden `/design-gallery` route: every core widget in every state, so the
/// look can be checked before any audio code exists.
class DesignGalleryScreen extends ConsumerStatefulWidget {
  const DesignGalleryScreen({super.key});

  static const route = '/design-gallery';

  @override
  ConsumerState<DesignGalleryScreen> createState() => _DesignGalleryScreenState();
}

class _DesignGalleryScreenState extends ConsumerState<DesignGalleryScreen> {
  int _tab = 0;
  bool _en = true;
  bool _id = true;
  int _model = 0;
  bool _final = false;

  static final _levels = List<double>.generate(
    12,
    (i) => 0.18 + 0.82 * (0.5 + 0.5 * math.sin(i * 0.9) * math.cos(i * 0.31)).abs(),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;

    return AuraScaffold(
      floatingBar: FloatingNavBar(currentIndex: _tab, onChanged: (i) => setState(() => _tab = i)),
      body: ListView(
        padding: const EdgeInsets.only(top: AppSpace.s24, bottom: 128),
        children: [
          // ── Hero title: mixed weights ────────────────────────────────
          Text('Ready to', style: t.heroLight),
          Text('listen?', style: t.heroBold),
          const SizedBox(height: AppSpace.s8),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: c.offlineReady, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpace.s8),
              Flexible(child: Text('Offline ready · GigaAM v3', style: t.bodyMuted, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: AppSpace.s24),

          // ── Theme switch ─────────────────────────────────────────────
          const _Label('APPEARANCE'),
          Row(
            children: [
              for (final m in AppThemeMode.values) ...[
                PillChip(
                  label: switch (m) {
                    AppThemeMode.system => 'System',
                    AppThemeMode.light => 'Light',
                    AppThemeMode.dark => 'Dark',
                  },
                  selected: ref.watch(themeModeProvider) == m,
                  onTap: () => ref.read(themeModeProvider.notifier).set(m),
                ),
                const SizedBox(width: AppSpace.s8),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s24),
          // ── Pill selectors ───────────────────────────────────────────
          const _Label('PILL SELECTORS'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const PillChip(label: 'RU', selected: true),
                const SizedBox(width: AppSpace.s8),
                PillChip(label: 'EN', selected: _en, onTap: () => setState(() => _en = !_en)),
                const SizedBox(width: AppSpace.s8),
                PillChip(label: 'ID', selected: _id, onTap: () => setState(() => _id = !_id)),
                const SizedBox(width: AppSpace.s16),
                for (final (i, m) in const ['GigaAM v3', 'CTC', 'Zipformer'].indexed) ...[
                  PillChip(label: m, selected: _model == i, onTap: () => setState(() => _model = i)),
                  const SizedBox(width: AppSpace.s8),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s24),

          // ── Dark hero card ───────────────────────────────────────────
          const _Label('LIVE HERO CARD'),
          BentoCard(
            surface: BentoSurface.obsidian,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: c.recording, shape: BoxShape.circle),
                    )
                        .animate(onPlay: (ctl) => ctl.repeat(reverse: true))
                        .fade(begin: 1, end: 0.35, duration: 900.ms, curve: Curves.easeInOut),
                    const SizedBox(width: AppSpace.s8),
                    Text('Recording', style: t.label.copyWith(color: c.onObsidianMuted)),
                    const Spacer(),
                    Text(
                      'queue 1',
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
                        child: Text('00:42:17', style: t.metricLarge.copyWith(color: c.onObsidian)),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s16),
                    AmplitudeBars(levels: _levels, color: c.accent),
                  ],
                ),
                const SizedBox(height: AppSpace.s24),
                Row(
                  children: [
                    Expanded(
                      child: PillButton(
                        label: 'Stop',
                        icon: AppIcon.stop.fill,
                        style: PillButtonStyle.light,
                        onPressed: () {},
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: PillButton(
                        label: 'Summary',
                        icon: AppIcon.sparkle.fill,
                        style: PillButtonStyle.accent,
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),

          // ── Stat tiles ───────────────────────────────────────────────
          const _Label('BENTO STAT TILES'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Decode speed',
                  value: '0.17',
                  unit: '× RT',
                  icon: AppIcon.lightning.regular,
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              Expanded(
                child: _StatTile(
                  label: 'Median delay',
                  value: '6.8',
                  unit: 's',
                  icon: AppIcon.timer.regular,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: _StatTile(
                  label: 'Resident RAM',
                  value: '512',
                  unit: 'MB',
                  icon: AppIcon.memory.regular,
                  glass: true,
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              Expanded(
                flex: 1,
                child: _StatTile(label: 'Queue', value: '2', unit: '', icon: AppIcon.stack.regular),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s24),

          // ── Caption bubbles ──────────────────────────────────────────
          Row(
            children: [
              const Expanded(child: _Label('CAPTION STATES')),
              PillChip(
                label: _final ? 'Make tentative' : 'Finalize',
                onTap: () => setState(() => _final = !_final),
              ),
            ],
          ),
          const CaptionBubble(
            russian: 'Сегодня мы разберём, как работает градиентный спуск.',
            translations: [
              (lang: 'EN', text: "Today we'll look at how gradient descent works."),
              (lang: 'ID', text: 'Hari ini kita akan membahas cara kerja penurunan gradien.'),
            ],
            timestamp: '00:41',
          ),
          const SizedBox(height: AppSpace.s8),
          CaptionBubble(
            russian: 'Шаг обучения нельзя выбирать слишком большим, иначе',
            translations: const [
              (lang: 'EN', text: 'The learning rate must not be too large, otherwise'),
            ],
            tentative: !_final,
            timestamp: '00:47',
          ),
          const SizedBox(height: AppSpace.s24),

          // ── Glass over aura ──────────────────────────────────────────
          const _Label('GLASS SURFACE'),
          BentoCard(
            surface: BentoSurface.glass,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Lecture 4 · Optimisation', style: t.title),
                      const SizedBox(height: AppSpace.s4),
                      Text('3 Nov · 01:12:40 · 214 captions', style: t.bodyMuted),
                    ],
                  ),
                ),
                Icon(AppIcon.caretRight.regular, size: 20, color: c.ink),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s24),

          // ── Palette ──────────────────────────────────────────────────
          const _Label('TOKENS'),
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              _Swatch('canvas', c.canvas),
              _Swatch('lavender', c.auraLavender),
              _Swatch('peach', c.auraPeach),
              _Swatch('mint', c.auraMint),
              _Swatch('ink', c.ink),
              _Swatch('muted', c.inkMuted),
              _Swatch('tentative', c.inkTentative),
              _Swatch('accent', c.accent),
              _Swatch('rec', c.recording),
              _Swatch('ready', c.offlineReady),
            ],
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s8, top: AppSpace.s4),
        child: Text(text, style: context.type.label),
      );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    this.glass = false,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return BentoCard(
      surface: glass ? BentoSurface.glass : BentoSurface.solid,
      padding: const EdgeInsets.all(AppSpace.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Icon(icon, size: 18, color: context.colors.inkMuted),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: t.metric),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(unit, style: t.metricSmall),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color);
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Container(
      width: 72,
      height: 56,
      padding: const EdgeInsets.all(8),
      alignment: Alignment.bottomLeft,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.inner - 8),
        border: Border.all(color: context.colors.hairline),
      ),
      child: Text(
        name,
        style: t.metricSmall.copyWith(
          fontSize: 10,
          color: color.computeLuminance() < 0.4 ? const Color(0xFFFFFFFF) : const Color(0xFF141416),
        ),
      ),
    );
  }
}
