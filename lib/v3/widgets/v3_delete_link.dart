import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_icons.dart';

/// The one "Delete this …" link on every Edit form (change 46, Figma
/// `textlink · Delete this bill` 692:20196): an 18 burnt bin, 6 from the
/// words (SemiBold 17, burnt), centred as a group on a full-width row with a
/// 48 hit target. The screen reader reads [label] only, never the bin.
///
/// The confirm sheets' own Delete buttons are buttons, not this link.
class V3DeleteLink extends StatelessWidget {
  /// Key on the tappable ink (the key each form already had).
  final Key? buttonKey;
  final String label;
  final VoidCallback? onPressed;

  const V3DeleteLink({
    super.key,
    this.buttonKey,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final shape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Icons.of(
          V3IconKey.trash,
          size: V3Size.deleteLinkIcon,
          color: V3Colors.burnt,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: V3Size.deleteLinkGap),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: V3Text.rowTitle
                .copyWith(color: V3Colors.burnt)
                .resolveBold(context),
          ),
        ),
      ],
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: _dimWhenOff(
        enabled,
        Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            customBorder: shape,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: V3Space.md),
                  child: row,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // No Opacity layer at rest: Opacity(1) still composites (see goldens).
  static Widget _dimWhenOff(bool enabled, Widget child) =>
      enabled ? child : Opacity(opacity: 0.45, child: child);
}
