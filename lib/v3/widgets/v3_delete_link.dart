import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_discard_guard.dart';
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

  /// The ink links above Delete (change 49: Stop this bill, Close this goal)
  /// drop the bin and read in ink; see [V3ConfirmLink].
  final bool _ink;

  /// Optional words with mono digits (Stop the ₹15,000 a month).
  final Widget? child;

  const V3DeleteLink({
    super.key,
    this.buttonKey,
    required this.label,
    required this.onPressed,
  }) : _ink = false,
       child = null;

  const V3DeleteLink._ink({
    super.key,
    this.buttonKey,
    required this.label,
    required this.onPressed,
    this.child,
  }) : _ink = true;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    // V3.14j: Delete, Stop, Cancel and Close ask first; that tap is not an
    // edit, so backing out of the confirm leaves the form untouched.
    final VoidCallback? tap = onPressed == null
        ? null
        : () {
            V3DiscardGuard.maybeOf(context)?.ignoreTap();
            onPressed!();
          };
    final shape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );
    final color = _ink ? V3Colors.ink : V3Colors.burnt;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_ink) ...[
          V3Icons.of(
            V3IconKey.trash,
            size: V3Size.deleteLinkIcon,
            color: color,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Size.deleteLinkGap),
        ],
        Flexible(
          child:
              child ??
              Text(
                label,
                textAlign: TextAlign.center,
                style: V3Text.rowTitle
                    .copyWith(color: color)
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
      onTap: tap,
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
            onTap: tap,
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

/// The ink SemiBold text link above the burnt Delete (change 49; prototype
/// `.conf-link`): **Stop this bill**, **Cancel this subscription**, **Stop the
/// ₹… a month**, **Close this goal**. Same row and hit target as
/// [V3DeleteLink], no bin. Each one opens its confirm.
class V3ConfirmLink extends V3DeleteLink {
  const V3ConfirmLink({
    super.key,
    super.buttonKey,
    required super.label,
    required super.onPressed,
    super.child,
  }) : super._ink();
}
