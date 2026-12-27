import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Section header matching Figma `486:7987` (`Section header`):
/// - `1dp` solid [V3Colors.ink] top rule (`strongRule == true` by default).
/// - `44dp` ([V3Size.sectionHeight]) row height below the rule.
/// - Sentence-case Bold `17dp` ([V3Text.cardTitle] w700, snapped from Figma `16`)
///   [label] on the left (or uppercase `12dp` [V3Text.widgetCaps] when [uppercase] is `true`).
/// - Optional right [readout] (`SpaceMonoCove` Regular `13dp` graphite) or custom [trailing].
class V3Section extends StatelessWidget {
  final String label;
  final String? readout;
  final Widget? trailing;
  final VoidCallback? onReadoutTap;
  final bool strongRule;
  final bool uppercase;
  final bool showRule;

  /// Draws [label] with its digits in mono ("You · 2", `V3.15h`), at the
  /// label's own weight so "28" in "Sat, 28 Dec" reads as heavy as the words
  /// (`V3.21w`).
  final bool monoDigits;

  const V3Section({
    super.key,
    required this.label,
    this.readout,
    this.trailing,
    this.onReadoutTap,
    this.strongRule = true,
    this.uppercase = false,
    this.showRule = true,
    this.monoDigits = false,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final displayText = uppercase ? label.toUpperCase() : label;
    final labelStyle = uppercase
        ? V3Text.widgetCaps.copyWith(color: V3Colors.graphite)
        : V3Text.cardTitle.copyWith(
            fontWeight: FontWeight.w700,
            color: V3Colors.ink,
          );

    final labelWidget = Semantics(
      header: true,
      child: monoDigits
          ? V3InlineMonoText(
              text: displayText,
              proseStyle: labelStyle,
              monoStyle: V3Text.monoAmount.copyWith(
                color: labelStyle.color,
                fontWeight: labelStyle.fontWeight,
              ),
            )
          : Text(displayText, style: labelStyle),
    );

    Widget? rightWidget = trailing;
    if (rightWidget == null && readout != null) {
      final readoutText = Text(
        readout!,
        style: V3Text.monoSmall.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        ),
      );
      if (onReadoutTap != null) {
        final shape = CoveShape.border(
          V3Radius.pill,
          smoothing: V3Radius.smoothing,
        );
        rightWidget = Semantics(
          button: true,
          enabled: true,
          onTap: onReadoutTap,
          label: readout,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: shape,
              onTap: onReadoutTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: V3Size.minTapTarget,
                  minHeight: V3Size.minTapTarget,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
                    child: readoutText,
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        rightWidget = readoutText;
      }
    }

    final headerBody = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.sectionHeight),
      child: Align(
        alignment: Alignment.centerLeft,
        child: rightWidget == null
            ? labelWidget
            : (textScale > 1.5
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: V3Space.sm,
                      runSpacing: V3Space.xs,
                      children: [
                        labelWidget,
                        rightWidget,
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, c) => Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: labelWidget),
                        const SizedBox(width: V3Space.sm),
                        // A long readout wraps instead of overflowing on a
                        // narrow phone (V3.13g); it never takes the label's
                        // last third.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: c.maxWidth.isFinite
                                ? c.maxWidth * 2 / 3
                                : double.infinity,
                          ),
                          child: rightWidget,
                        ),
                      ],
                    ),
                  )),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showRule)
          Container(
            height: V3Size.hairline,
            color: strongRule ? V3Colors.ink : V3Colors.line,
          ),
        headerBody,
      ],
    );
  }
}
