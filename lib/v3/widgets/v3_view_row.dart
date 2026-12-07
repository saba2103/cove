import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_row.dart';

/// One read-only row of an item's view (change 27; Figma `692:39607`,
/// `692:14909`): the label left in ink, the value right in graphite, no
/// chevron. An empty value reads "Not added" in `midText`. At large text the
/// value wraps under the label instead of being cut.
class V3ViewRow extends StatelessWidget {
  final String label;
  final String? value;

  /// Draws the value's digits and ₹ in Space Mono Cove.
  final bool mono;

  /// A value colour other than graphite (burnt for "Missed · due …").
  final Color? valueColor;

  /// Shown before the value (the Who pays photos).
  final Widget? valueLeading;
  final bool last;

  const V3ViewRow({
    super.key,
    required this.label,
    required this.value,
    this.mono = false,
    this.valueColor,
    this.valueLeading,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasValue = value != null && value!.trim().isNotEmpty;
    final shown = hasValue ? value!.trim() : 'Not added';
    final align = textScale > 1.0 ? TextAlign.left : TextAlign.right;
    final color = hasValue
        ? (valueColor ?? V3Colors.graphite)
        : V3Colors.midText;
    final prose = V3Text.cardTitle.copyWith(
      fontWeight: FontWeight.w500,
      color: color,
    );
    Widget valueWidget = hasValue && mono
        ? V3InlineMonoText(
            text: shown,
            proseStyle: prose,
            monoStyle: V3Text.monoAmount.copyWith(color: color),
            textAlign: align,
          )
        : Text(shown, textAlign: align, style: prose);
    if (valueLeading != null) {
      valueWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          valueLeading!,
          const SizedBox(width: V3Space.xs),
          Flexible(child: valueWidget),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => V3Row(
        title: label,
        titleWidget: Text(
          label,
          style: V3Text.cardTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          ),
        ),
        trailing: textScale <= 1.0 && constraints.maxWidth.isFinite
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0.0, constraints.maxWidth * 0.65),
                ),
                child: valueWidget,
              )
            : valueWidget,
        showSeparator: !last,
        semanticLabel: '$label, $shown',
        excludeSemanticsWhenLabeled: true,
      ),
    );
  }
}
