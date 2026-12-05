import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// List row for Cove v3 ("Ancy's Cove", Figma `486:7981` & `486:11961`):
/// - [title] (`V3Text.rowTitle` `17` SemiBold), optional [subLine] (`V3Text.secondary`
///   `15` Medium graphite), and optional [trailing] (`V3Text.monoAmount` `17` Regular for amounts).
/// - `1dp` [V3Colors.line] hairline separator ([showTopSeparator] for standalone rows
///   like `486:7981`, [showSeparator] for bottom dividers between list items).
/// - Optional `40×40dp` white rounded-square (`12dp` squircle) icon plate ([leadingIcon])
///   or custom [leading] (e.g. `28dp` [V3AvatarStack]).
class V3Row extends StatelessWidget {
  final String title;
  final Widget? titleWidget;
  final String? subLine;
  final Widget? subLineWidget;
  final Widget? trailing;
  final Widget? leadingIcon;
  final Widget? leading;
  final Color iconPlateColor;
  final bool showTopSeparator;
  final Color topSeparatorColor;
  final bool showSeparator;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool excludeSemanticsWhenLabeled;

  /// Keeps the title and sub-line out of the screen reader when
  /// [semanticLabel] already says them, while the trailing controls stay
  /// reachable (`V3.10i`: the Categories rows read their name once).
  final bool excludeTextWhenLabeled;

  /// Named screen-reader actions on the row (`V3.10g`: "Rename Books").
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;

  const V3Row({
    super.key,
    required this.title,
    this.titleWidget,
    this.subLine,
    this.subLineWidget,
    this.trailing,
    this.leadingIcon,
    this.leading,
    this.iconPlateColor = V3Colors.paper,
    this.showTopSeparator = false,
    this.topSeparatorColor = V3Colors.line,
    this.showSeparator = true,
    this.onTap,
    this.semanticLabel,
    this.excludeSemanticsWhenLabeled = false,
    this.excludeTextWhenLabeled = false,
    this.customSemanticsActions,
  }) : assert(
         leadingIcon == null || leading == null,
         'Pass either leadingIcon (for the 40dp icon plate) or leading, not both.',
       );

  Widget? _buildLeading() {
    if (leading != null) return leading;
    if (leadingIcon == null) return null;
    return Container(
      key: const ValueKey('v3_row_icon_plate'),
      width: V3Size.iconPlate,
      height: V3Size.iconPlate,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: iconPlateColor,
        smoothing: V3Radius.smoothing,
      ),
      child: IconTheme.merge(
        data: const IconThemeData(
          color: V3Colors.ink,
          size: V3Space.pageMargin,
        ),
        child: Center(child: leadingIcon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isScaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.0;
    final hasSubLine = subLine != null || subLineWidget != null;
    final minHeight = hasSubLine ? V3Size.rowHeight : V3Size.rowMinHeight;

    final Widget bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleWidget ??
            Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        if (hasSubLine) ...[
          const SizedBox(height: V3Space.xxs),
          subLineWidget ??
              Text(
                subLine!,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
        ],
      ],
    );

    final body = excludeTextWhenLabeled && semanticLabel != null
        ? ExcludeSemantics(child: bodyColumn)
        : bodyColumn;

    final leadingBuilt = _buildLeading();
    final Widget rowLayout = isScaled
        ? CoveReflowRow(
            leading: leadingBuilt,
            leadingGap: V3Space.gridGap,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: body,
            trailing: trailing,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leadingBuilt != null) ...[
                leadingBuilt,
                const SizedBox(width: V3Space.gridGap),
              ],
              Expanded(child: body),
              if (trailing != null) ...[
                const SizedBox(width: V3Space.gridGap),
                trailing!,
              ],
            ],
          );

    final rowInner = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Align(alignment: Alignment.centerLeft, child: rowLayout),
      ),
    );

    final contentWithDivider = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopSeparator)
          Container(
            key: const ValueKey('v3_row_top_separator'),
            height: V3Size.hairline,
            color: topSeparatorColor,
          ),
        rowInner,
        if (showSeparator)
          Container(
            key: const ValueKey('v3_row_separator'),
            height: V3Size.hairline,
            color: V3Colors.line,
          ),
      ],
    );

    if (onTap == null) {
      if (excludeSemanticsWhenLabeled && semanticLabel != null) {
        return Semantics(
          container: true,
          label: semanticLabel,
          excludeSemantics: true,
          child: contentWithDivider,
        );
      }
      return contentWithDivider;
    }

    final mergeExclusive = excludeSemanticsWhenLabeled && semanticLabel != null;

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: mergeExclusive ? onTap : null,
      customSemanticsActions: customSemanticsActions,
      label: semanticLabel,
      excludeSemantics: mergeExclusive,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: contentWithDivider,
      ),
    );
  }
}
