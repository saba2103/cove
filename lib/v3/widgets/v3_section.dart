import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Section header with a `1dp` top hairline rule, uppercase [label], and an
/// optional right [readout] or custom [trailing] widget.
class V3Section extends StatelessWidget {
  final String label;
  final String? readout;
  final Widget? trailing;
  final VoidCallback? onReadoutTap;
  final bool strongRule;

  const V3Section({
    super.key,
    required this.label,
    this.readout,
    this.trailing,
    this.onReadoutTap,
    this.strongRule = false,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final labelWidget = Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
      ),
    );

    Widget? rightWidget = trailing;
    if (rightWidget == null && readout != null) {
      final readoutText = Text(
        readout!,
        style: V3Text.monoSmall.copyWith(color: V3Colors.graphite),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: V3Size.hairline,
          color: strongRule ? V3Colors.ink : V3Colors.line,
        ),
        const SizedBox(height: V3Space.gridGap),
        if (rightWidget == null)
          labelWidget
        else if (textScale > 1.5)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xs,
            children: [
              labelWidget,
              rightWidget,
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: labelWidget),
              const SizedBox(width: V3Space.sm),
              rightWidget,
            ],
          ),
      ],
    );
  }
}
