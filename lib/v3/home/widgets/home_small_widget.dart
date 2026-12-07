import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';

/// The small Home widget build shared by Mood, Documents, Routines and Free
/// together (change 18,
/// Figma 692:12910 / 692:12911, 171 × 164): the caps title (change 70) with
/// an 18 icon top right (or a 14 icon before it, [iconLeads]), one line (12 Medium), one big thing, a caps label. Same
/// build as Big days.
///
/// While the data loads ([line] null) only the title and icon show
/// (NO-FRAME: loading).
class V3HomeSmallWidget extends StatelessWidget {
  /// Icon top right (Figma `icon2/*`, 18 × 18 at (139, 13)).
  static const double iconSize = 18;

  static const double _kInnerMinHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall - V3Space.navPadding;

  final String title;
  final V3IconKey icon;

  /// The 14 [icon] sits before the caps title (Routines, 692:12912) instead of
  /// 18 top right (Mood, Documents, Free together).
  final bool iconLeads;

  /// Replaces [icon] top right (the Routines owner photo, 692:12912).
  final Widget? trailing;
  final InlineSpan? line;
  final Widget? big;
  final String? label;
  final String semanticLabel;
  final VoidCallback onTap;

  const V3HomeSmallWidget({
    super.key,
    required this.title,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.iconLeads = false,
    this.trailing,
    this.line,
    this.big,
    this.label,
  });

  /// [text] in [words], with every run of digits in [digits] (rule 4).
  static TextSpan monoDigits(String text, TextStyle words, TextStyle digits) {
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'\d+'),
      onMatch: (m) {
        spans.add(TextSpan(text: m[0], style: digits));
        return '';
      },
      onNonMatch: (s) {
        if (s.isNotEmpty) spans.add(TextSpan(text: s, style: words));
        return '';
      },
    );
    return TextSpan(children: spans);
  }

  static bool _scaled(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1.0) > 1.0;

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      semanticLabel: semanticLabel,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _kInnerMinHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: V3WidgetCapsLabel(
                            title: title,
                            icon: iconLeads ? icon : null,
                          ),
                        ),
                      ),
                      if (trailing != null)
                        trailing!
                      else if (!iconLeads)
                        V3Icons.of(
                          icon,
                          size: iconSize,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                    ],
                  ),
                  if (line != null) ...[
                    const SizedBox(height: V3Space.xs),
                    Text.rich(line!),
                  ],
                ],
              ),
              // Minimum gaps only: the column spreads the four parts over
              // the card (Figma: big thing at 46.5, label at 124), and a
              // two-line label still fits 164.
              if (big != null) ...[
                const SizedBox(height: V3Space.xs),
                big!,
              ],
              if (label != null) ...[
                const SizedBox(height: V3Space.xs),
                // Two lines at most at 1x (the frame); with larger text the
                // label wraps in full, never cut short (V3.12l, WCAG 1.4.4).
                Text(
                  label!.toUpperCase(),
                  maxLines: _scaled(context) ? null : 2,
                  overflow: _scaled(context) ? null : TextOverflow.ellipsis,
                  style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
