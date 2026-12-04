import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_back_button.dart';

/// Page header with [V3Text.pageTitle] on the left and an optional [trailing]
/// slot (month pill, avatar, `+` round button, settings icon, or a row of them).
///
/// With [onBack] (pages one level under Money, `V3.10b`) it lays out as the
/// Bills header (`486:16727`): a top row with [V3BackButton] at the left and
/// [trailing] at the right, then the title block below it.
class V3PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Shows the shared `<` back button at the top left when set.
  final VoidCallback? onBack;

  /// Key for the back button (tests find it by the page's own key).
  final Key? backButtonKey;

  /// Shrinks a one-word title to one line at large text instead of breaking
  /// it mid-word ("Wednesday" at 200% on 320).
  final bool fitTitle;

  const V3PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.fitTitle = false,
    this.onBack,
    this.backButtonKey,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: fitTitle
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                    maxLines: 1,
                  ),
                )
              : Text(
                  title,
                  style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: V3Space.xs),
          Text(
            subtitle!,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ],
    );

    if (onBack != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailing != null && textScale > 1.4)
            // Large text: the trailing controls drop under Back when the row
            // is too narrow (Spends month pill and search at 320 wide).
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.gridGap,
                runSpacing: V3Space.sm,
                children: [
                  V3BackButton(key: backButtonKey, onTap: onBack!),
                  trailing!,
                ],
              ),
            )
          else
            Row(
              children: [
                V3BackButton(key: backButtonKey, onTap: onBack!),
                if (trailing != null) ...[
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: trailing,
                    ),
                  ),
                ],
              ],
            ),
          const SizedBox(height: V3Space.gridGap),
          titleBlock,
        ],
      );
    }

    if (trailing == null) {
      return titleBlock;
    }

    if (textScale > 1.4) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: V3Space.gridGap,
        runSpacing: V3Space.sm,
        children: [titleBlock, trailing!],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: V3Space.gridGap),
        trailing!,
      ],
    );
  }
}

/// Trailing month picker pill (`"October ⌄"`, Figma `486:13472`) for [V3PageHeader].
///
/// Draws a `38dp` white squircle pill ([V3Radius.monthPill]) centred inside a
/// `48×48dp` minimum accessible hit target.
class V3HeaderMonthPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const V3HeaderMonthPill({
    super.key,
    required this.label,
    this.onTap,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      label: semanticLabel ?? '$label, choose month',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Material(
            color: V3Colors.paper,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.monthPillHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: V3Space.md,
                    right: V3Space.gridGap,
                    top: V3Space.navPadding,
                    bottom: V3Space.navPadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: V3Text.pill.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(width: V3Space.navPadding),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: V3Size.linkArrow,
                        color: V3Colors.graphite,
                      ),
                    ],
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

/// Trailing round icon button (`+` round button `486:8139`, settings `486:11470`,
/// or search `486:13476`) for [V3PageHeader].
///
/// Draws a `36×36dp` (`add`) or `40×40dp` (`iconbtn`) circle centred inside a
/// `48×48dp` ([V3Size.minTapTarget]) hit area.
class V3HeaderIconButton extends StatelessWidget {
  final Widget icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool filled;
  final double circleDiameter;
  final Color? foregroundColor;

  const V3HeaderIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onTap,
    this.filled = true,
    this.circleDiameter = V3Size.iconPlate,
    this.foregroundColor,
  });

  /// Matches Figma `486:8139` (`Button / Add (small)` in `486:7974` Components):
  /// `36×36dp` white circle with a burnt `#B3430F` `14×14dp` (`2dp` stroke) `+`
  /// inside a `48×48dp` hit target.
  factory V3HeaderIconButton.add({
    Key? key,
    required VoidCallback? onTap,
    String semanticLabel = 'Add',
  }) {
    return V3HeaderIconButton(
      key: key,
      semanticLabel: semanticLabel,
      onTap: onTap,
      filled: true,
      circleDiameter: V3Size.menuIconPlate,
      foregroundColor: V3Colors.burnt,
      icon: const _V3SmallPlusGlyph(),
    );
  }

  /// Convenience factory for a settings gear header action (`486:11470`).
  factory V3HeaderIconButton.settings({
    Key? key,
    required VoidCallback? onTap,
    String semanticLabel = 'Settings',
    bool filled = false,
  }) {
    return V3HeaderIconButton(
      key: key,
      semanticLabel: semanticLabel,
      onTap: onTap,
      filled: filled,
      icon: const Icon(
        Icons.settings_outlined,
        size: V3Size.navIcon,
        color: V3Colors.graphite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Center(
              child: Container(
                width: circleDiameter,
                height: circleDiameter,
                decoration: CoveShape.decoration(
                  circleDiameter / 2,
                  color: filled ? V3Colors.paper : Colors.transparent,
                  smoothing: V3Radius.smoothing,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: foregroundColor ?? V3Colors.ink,
                    size: V3Size.navIcon,
                  ),
                  child: Center(child: icon),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3SmallPlusGlyph extends StatelessWidget {
  const _V3SmallPlusGlyph();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: V3Size.linkArrow,
      height: V3Size.linkArrow,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: V3Size.linkArrow,
            height: V3Size.avatarRing,
            decoration: CoveShape.decoration(
              V3Size.hairline,
              color: V3Colors.burnt,
              smoothing: V3Radius.smoothing,
            ),
          ),
          Container(
            width: V3Size.avatarRing,
            height: V3Size.linkArrow,
            decoration: CoveShape.decoration(
              V3Size.hairline,
              color: V3Colors.burnt,
              smoothing: V3Radius.smoothing,
            ),
          ),
        ],
      ),
    );
  }
}
