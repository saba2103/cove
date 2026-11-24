import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Visual hierarchy variants for [V3Button].
enum V3ButtonVariant {
  /// Burnt fill, white text, pill (`>= 48dp` height; one per screen).
  primary,

  /// Outlined pill (`V3Colors.midMark` border on white/clear plate), ink text.
  secondary,

  /// Text-only quiet action (`V3Colors.ink` text, pill ripple).
  quiet,
}

/// Pill action button for Cove v3 ("Ancy's Cove").
///
/// Primary enforces a minimum height of [V3Size.buttonHeight] (`52dp` >= `48dp`),
/// and secondary/quiet enforce at least [V3Size.minTapTarget] (`48dp`).
class V3Button extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final V3ButtonVariant variant;
  final Widget? leading;
  final bool expand;
  final String? semanticLabel;

  const V3Button({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = V3ButtonVariant.primary,
    this.leading,
    this.expand = false,
    this.semanticLabel,
  });

  const V3Button.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = false,
    this.semanticLabel,
  }) : variant = V3ButtonVariant.primary;

  const V3Button.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = false,
    this.semanticLabel,
  }) : variant = V3ButtonVariant.secondary;

  const V3Button.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = false,
    this.semanticLabel,
  }) : variant = V3ButtonVariant.quiet;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final minHeight = variant == V3ButtonVariant.primary
        ? V3Size.buttonHeight
        : V3Size.minTapTarget;

    final fillColor = switch (variant) {
      V3ButtonVariant.primary => V3Colors.burnt,
      V3ButtonVariant.secondary => V3Colors.paper,
      V3ButtonVariant.quiet => Colors.transparent,
    };

    final textColor = switch (variant) {
      V3ButtonVariant.primary => V3Colors.paper,
      V3ButtonVariant.secondary => V3Colors.ink,
      V3ButtonVariant.quiet => V3Colors.ink,
    };

    final side = variant == V3ButtonVariant.secondary
        ? const BorderSide(color: V3Colors.midMark, width: V3Size.hairline)
        : BorderSide.none;

    final shape = CoveShape.border(
      V3Radius.pill,
      side: side,
      smoothing: V3Radius.smoothing,
    );

    final labelRow = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[
          IconTheme.merge(
            data: IconThemeData(color: textColor, size: V3Space.pageMargin),
            child: leading!,
          ),
          const SizedBox(width: V3Space.sm),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: V3Text.rowTitle.copyWith(color: textColor),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      onTap: onPressed,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: expand ? double.infinity : V3Size.minTapTarget,
            minHeight: minHeight,
          ),
          child: Material(
            color: fillColor,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: V3Space.pageMargin,
                  vertical: V3Space.gridGap,
                ),
                child: labelRow,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
