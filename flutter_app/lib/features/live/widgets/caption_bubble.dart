import 'package:flutter/widgets.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/bento_card.dart';

/// One translation line, e.g. `('EN', 'Hello everyone')`.
typedef Translation = ({String lang, String text});

/// A caption in the live feed. [tentative] captions (speech still in progress)
/// are dimmed and italic; when the chunk is decoded the same widget animates to
/// the final styles, so the swap reads as a settle rather than a flash.
class CaptionBubble extends StatelessWidget {
  const CaptionBubble({
    super.key,
    required this.russian,
    this.translations = const [],
    this.tentative = false,
    this.timestamp,
  });

  final String russian;
  final List<Translation> translations;
  final bool tentative;

  /// Optional elapsed time such as `00:42`, shown in tabular figures.
  final String? timestamp;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final d = AppMotion.of(context);
    return BentoCard(
      surface: tentative ? BentoSurface.glass : BentoSurface.solid,
      radius: AppRadius.inner + 4,
      padding: const EdgeInsets.all(AppSpace.s16),
      semanticLabel: tentative ? 'Tentative caption: $russian' : 'Caption: $russian',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedDefaultTextStyle(
            duration: d,
            curve: AppMotion.curve,
            style: tentative ? t.captionTentative : t.caption,
            child: Text(russian),
          ),
          for (final tr in translations) ...[
            const SizedBox(height: AppSpace.s8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(tr.lang, style: t.metricSmall.copyWith(color: c.inkMuted, fontSize: 11)),
                ),
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: d,
                    curve: AppMotion.curve,
                    style: tentative ? t.translationTentative : t.translation,
                    child: Text(tr.text),
                  ),
                ),
              ],
            ),
          ],
          if (timestamp != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(timestamp!, style: t.metricSmall.copyWith(fontSize: 11)),
          ],
        ],
      ),
    );
  }
}
