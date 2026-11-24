import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

///Selectable squircle pill chip for Cove v3 ("Ancy's Cove").
///
/// - Selected (`selected == true`): [V3Colors.ink] fill with white text.
/// - Unselected (`selected == false`): [V3Colors.paper] fill with a `1dp`
///   [V3Colors.midMark] outline and ink text.
/// - Visual pill height is at least [V3Size.chipHeight] (`36dp`), wrapped in a
///   `48×48dp` ([V3Size.minTapTarget]) hit area with `Semantics(selected: ...)`.
class V3Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? leading;
  final int? count;
  final String? semanticLabel;

  const V3Chip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.leading,
    this.count,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onSelected != null;
    final fillColor = selected ? V3Colors.ink : V3Colors.paper;
    final textColor = selected ? V3Colors.paper : V3Colors.ink;
    final countColor = selected ? V3Colors.paper : V3Colors.graphite;
    final side = selected
        ? BorderSide.none
        : const BorderSide(color: V3Colors.midMark, width: V3Size.hairline);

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
              V3Radius.pill,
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
                    V3Radius.pill,
                    color: fillColor,
                    side: side,
                    smoothing: V3Radius.smoothing,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.chipHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: V3Space.md,
                        vertical: V3Space.navPadding,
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
                          Text(
                            label,
                            style: V3Text.pill.copyWith(color: textColor),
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
