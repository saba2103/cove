import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Visual hierarchy variants for [V3Button].
enum V3ButtonVariant {
  /// Burnt fill (`V3Colors.burnt`), white text, pill (`54dp` regular height; one per screen).
  primary,

  /// White floating pill (`V3Colors.paper`, or outlined on white cards when [V3Button.outlined] is `true`), ink text.
  secondary,

  /// Text-only quiet action or link (`V3Colors.midText` `15dp` SemiBold per `486:8135` `See all →`, pill ripple).
  quiet,

  /// Ink fill (`V3Colors.ink`), white text: a strong action that is not
  /// burnt (the clash card's `Ask Ancy`, `486:31067`).
  ink,
}

/// Height presets for [V3Button] measured from Figma:
/// - [regular]: `54dp` (`V3Size.buttonHeight`, `r27`, e.g. `486:14126` `Save changes`).
/// - [compact]: `48dp` (`V3Size.buttonCompactHeight`, `r24`, e.g. `486:14144` side-by-side sheet buttons).
/// - [small]: `36dp` (`V3Size.buttonSmallHeight`, `r18` visual pill inside a `48dp` hit target, e.g. `486:11710` card actions).
enum V3ButtonSize {
  regular,
  compact,
  small,
}

/// Pill action button for Cove v3 ("Ancy's Cove").
///
/// Primary defaults to [V3Size.buttonHeight] (`54dp` >= `48dp`, radius `27dp`),
/// and every size enforces at least [V3Size.minTapTarget] (`48×48dp`).
class V3Button extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final V3ButtonVariant variant;
  final V3ButtonSize size;
  final bool outlined;
  final Widget? leading;
  final Widget? trailing;
  final Color? foregroundColor;
  final bool expand;
  final bool monoFigures;
  final String? semanticLabel;

  /// Takes keyboard focus when it first shows (a pop-up's first button);
  /// Enter or Space then presses it.
  final bool autofocus;

  /// Opacity when [onPressed] is `null` (a confirm's typed-word Yes uses
  /// 0.4, prototype `.btn[disabled]`).
  final double disabledOpacity;

  /// A secondary button's fill when it sits on a white card (`V3Colors.bg`
  /// on the goal-reached card, 692:33167). Null keeps the default.
  final Color? fill;

  const V3Button({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = V3ButtonVariant.primary,
    this.size = V3ButtonSize.regular,
    this.outlined = false,
    this.leading,
    this.trailing,
    this.foregroundColor,
    this.expand = false,
    this.monoFigures = false,
    this.semanticLabel,
    this.autofocus = false,
    this.disabledOpacity = 0.35,
  }) : fill = null;

  const V3Button.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = V3ButtonSize.regular,
    this.leading,
    this.trailing,
    this.expand = false,
    this.monoFigures = false,
    this.semanticLabel,
    this.autofocus = false,
    this.disabledOpacity = 0.35,
  })  : variant = V3ButtonVariant.primary,
        outlined = false,
        foregroundColor = null,
        fill = null;

  const V3Button.ink({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = V3ButtonSize.small,
    this.leading,
    this.trailing,
    this.expand = false,
    this.monoFigures = false,
    this.semanticLabel,
    this.autofocus = false,
    this.disabledOpacity = 0.35,
  })  : variant = V3ButtonVariant.ink,
        outlined = false,
        foregroundColor = null,
        fill = null;

  const V3Button.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = V3ButtonSize.regular,
    this.outlined = false,
    this.leading,
    this.trailing,
    this.expand = false,
    this.monoFigures = false,
    this.semanticLabel,
    this.autofocus = false,
    this.disabledOpacity = 0.35,
    this.fill,
  })  : variant = V3ButtonVariant.secondary,
        foregroundColor = null;

  const V3Button.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = V3ButtonSize.compact,
    this.leading,
    this.trailing,
    this.foregroundColor,
    this.expand = false,
    this.monoFigures = false,
    this.semanticLabel,
    this.autofocus = false,
    this.disabledOpacity = 0.35,
  })  : variant = V3ButtonVariant.quiet,
        outlined = false,
        fill = null;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    final visualHeight = switch (variant) {
      V3ButtonVariant.quiet => V3Size.minTapTarget,
      V3ButtonVariant.primary ||
      V3ButtonVariant.secondary ||
      V3ButtonVariant.ink =>
        switch (size) {
          V3ButtonSize.regular => V3Size.buttonHeight,
          V3ButtonSize.compact => V3Size.buttonCompactHeight,
          V3ButtonSize.small => V3Size.buttonSmallHeight,
        },
    };

    final radius = switch (size) {
      V3ButtonSize.regular => V3Radius.button,
      V3ButtonSize.compact => V3Radius.sheet,
      V3ButtonSize.small => V3Radius.chip,
    };

    final fillColor = switch (variant) {
      V3ButtonVariant.primary => V3Colors.burnt,
      V3ButtonVariant.ink => V3Colors.ink,
      V3ButtonVariant.secondary =>
        outlined ? Colors.transparent : (fill ?? V3Colors.paper),
      V3ButtonVariant.quiet => Colors.transparent,
    };

    final textColor = foregroundColor ??
        switch (variant) {
          V3ButtonVariant.primary || V3ButtonVariant.ink => V3Colors.paper,
          V3ButtonVariant.secondary => V3Colors.ink,
          V3ButtonVariant.quiet => V3Colors.midText,
        };

    final side = variant == V3ButtonVariant.secondary && outlined
        ? const BorderSide(color: V3Colors.midMark, width: V3Size.hairline)
        : BorderSide.none;

    final textStyle = (size == V3ButtonSize.small ||
                variant == V3ButtonVariant.quiet
            ? V3Text.pill
            : V3Text.rowTitle)
        .copyWith(color: textColor);

    final horizontalPad = size == V3ButtonSize.small
        ? V3Space.md
        : (variant == V3ButtonVariant.quiet ? V3Space.sm : V3Space.pageMargin);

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
          child: monoFigures
              ? V3InlineMonoText(
                  text: label,
                  textAlign: TextAlign.center,
                  proseStyle: textStyle,
                  monoStyle: textStyle.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              : Text(
                  label,
                  textAlign: TextAlign.center,
                  style: textStyle,
                ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: V3Space.xs),
          IconTheme.merge(
            data: IconThemeData(color: textColor, size: V3Size.linkArrow),
            child: trailing!,
          ),
        ],
      ],
    );

    final shape = CoveShape.border(
      radius,
      side: side,
      smoothing: V3Radius.smoothing,
    );

    final paddedLabel = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPad,
        vertical: size == V3ButtonSize.small ? V3Space.sm : V3Space.gridGap,
      ),
      child: labelRow,
    );

    Widget buttonVisual = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: expand ? double.infinity : V3Size.minTapTarget,
        minHeight: visualHeight,
      ),
      child: Material(
        color: fillColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: visualHeight < V3Size.minTapTarget
            ? paddedLabel
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onPressed,
                child: paddedLabel,
              ),
      ),
    );

    if (visualHeight < V3Size.minTapTarget) {
      buttonVisual = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: expand ? double.infinity : V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: expand ? null : 1.0,
            heightFactor: 1.0,
            child: buttonVisual,
          ),
        ),
      );
    }

    final Widget result = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      onTap: onPressed,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: enabled
          ? buttonVisual
          : Opacity(
              opacity: disabledOpacity,
              child: buttonVisual,
            ),
    );
    if (!autofocus) return result;
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        final key = event.logicalKey;
        if (event is KeyDownEvent &&
            onPressed != null &&
            (key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.space ||
                key == LogicalKeyboardKey.numpadEnter)) {
          onPressed!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: result,
    );
  }
}
