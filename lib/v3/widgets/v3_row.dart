import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// List row for Cove v3 ("Ancy's Cove"): [title], optional [subLine], optional
/// [trailing], optional bottom `1dp` hairline separator, and an optional
/// `40×40dp` white rounded-square icon plate ([leadingIcon]) or custom [leading].
class V3Row extends StatelessWidget {
  final String title;
  final String? subLine;
  final Widget? trailing;
  final Widget? leadingIcon;
  final Widget? leading;
  final Color iconPlateColor;
  final bool showSeparator;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const V3Row({
    super.key,
    required this.title,
    this.subLine,
    this.trailing,
    this.leadingIcon,
    this.leading,
    this.iconPlateColor = V3Colors.paper,
    this.showSeparator = true,
    this.onTap,
    this.semanticLabel,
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

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
        if (subLine != null) ...[
          const SizedBox(height: V3Space.xxs),
          Text(
            subLine!,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ],
    );

    final rowInner = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: CoveReflowRow(
          leading: _buildLeading(),
          leadingGap: V3Space.gridGap,
          trailingGap: V3Space.gridGap,
          stackGap: V3Space.xs,
          allowStack: isScaled,
          body: bodyColumn,
          trailing: trailing,
        ),
      ),
    );

    final contentWithDivider = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
      return contentWithDivider;
    }

    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: CoveShape.border(
            V3Radius.iconPlate,
            smoothing: V3Radius.smoothing,
          ),
          onTap: onTap,
          child: contentWithDivider,
        ),
      ),
    );
  }
}
