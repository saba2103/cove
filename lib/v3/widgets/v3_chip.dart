import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Visual styles for [V3Chip] measured from Figma (`486:14073` & `486:13469`)
/// and the handoff spec (`02-design/components.md`):
/// - [choice]: filter and sheet-selection pills (`WHOSE`, `PAID WITH`).
///   Off = transparent + `1dp` [V3Colors.midMark] border + graphite `15` Medium;
///   On = white [V3Colors.paper] fill + `1.5dp` [V3Colors.ink] inside border + ink `15` SemiBold.
/// - [solid]: list and category sub-tabs (`486:13504`, `.chip.inkon`).
///   Off = [V3Colors.mist] fill + ink `15` SemiBold;
///   On = [V3Colors.ink] fill + white `15` SemiBold.
enum V3ChipVariant {
  choice,
  solid,

  /// Filter pills with a count (Routines `486:31291`, `.chip` / `.chip.inkon`).
  /// Off = transparent + `1dp` [V3Colors.midMark] border + ink `15` Medium;
  /// On = [V3Colors.ink] fill + white `15` SemiBold.
  filter,
}

/// Selectable `36dp` squircle pill chip (`18dp` radius) for Cove v3 ("Ancy's Cove"),
/// wrapped in a `48×48dp` ([V3Size.minTapTarget]) accessible hit area.
class V3Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final V3ChipVariant variant;
  final Widget? leading;
  final bool hasLeadingAvatar;
  final bool monoFigures;
  final int? count;
  final String? semanticLabel;

  const V3Chip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.variant = V3ChipVariant.choice,
    this.leading,
    this.hasLeadingAvatar = false,
    this.monoFigures = false,
    this.count,
    this.semanticLabel,
  });

  const V3Chip.solid({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.leading,
    this.monoFigures = false,
    this.count,
    this.semanticLabel,
  }) : variant = V3ChipVariant.solid,
       hasLeadingAvatar = false;

  @override
  Widget build(BuildContext context) {
    final enabled = onSelected != null;

    final Color fillColor;
    final Color textColor;
    final Color countColor;
    final BorderSide side;
    final TextStyle labelStyle;

    switch (variant) {
      case V3ChipVariant.choice:
        fillColor = selected ? V3Colors.paper : Colors.transparent;
        textColor = selected ? V3Colors.ink : V3Colors.graphite;
        countColor = V3Colors.graphite;
        side = selected
            ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
            : const BorderSide(color: V3Colors.midMark, width: V3Size.hairline);
        labelStyle = (selected ? V3Text.pill : V3Text.secondary).copyWith(
          color: textColor,
        );
      case V3ChipVariant.solid:
        fillColor = selected ? V3Colors.ink : V3Colors.mist;
        textColor = selected ? V3Colors.paper : V3Colors.ink;
        countColor = selected ? V3Colors.paper : V3Colors.graphite;
        side = BorderSide.none;
        labelStyle = V3Text.pill.copyWith(color: textColor);
      case V3ChipVariant.filter:
        fillColor = selected ? V3Colors.ink : Colors.transparent;
        textColor = selected ? V3Colors.paper : V3Colors.ink;
        countColor = selected ? V3Colors.paper : V3Colors.graphite;
        side = selected
            ? BorderSide.none
            : const BorderSide(color: V3Colors.midMark, width: V3Size.hairline);
        labelStyle = V3Text.pill.copyWith(
          color: textColor,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        );
    }

    final radius = hasLeadingAvatar ? V3Radius.menuItem : V3Radius.chip;
    final handleTap = enabled ? () => onSelected!(!selected) : null;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      onTap: handleTap,
      label: semanticLabel ?? (count != null ? '$label, $count' : label),
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: CoveShape.border(
              radius,
              smoothing: V3Radius.smoothing,
            ),
            onTap: handleTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: V3Size.minTapTarget,
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                widthFactor: 1.0,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: CoveShape.decoration(
                    radius,
                    color: fillColor,
                    side: side,
                    smoothing: V3Radius.smoothing,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.chipHeight,
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: hasLeadingAvatar
                            ? V3Space.xs
                            : V3Space.cardPadding,
                        right: V3Space.cardPadding,
                        top: V3Space.xs,
                        bottom: V3Space.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (leading != null) ...[
                            IconTheme.merge(
                              data: IconThemeData(
                                color: textColor,
                                size: V3Space.md,
                              ),
                              child: leading!,
                            ),
                            const SizedBox(width: V3Space.navPadding),
                          ],
                          Flexible(
                            child: monoFigures
                                ? V3InlineMonoText(
                                    text: label,
                                    proseStyle: labelStyle,
                                    monoStyle: labelStyle.copyWith(
                                      fontFamily: V3Text.monoFamily,
                                      fontWeight: FontWeight.w400,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  )
                                : Text(label, style: labelStyle),
                          ),
                          if (count != null) ...[
                            const SizedBox(width: V3Space.navPadding),
                            Text(
                              '$count',
                              style: V3Text.monoSmall.copyWith(
                                color: countColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
