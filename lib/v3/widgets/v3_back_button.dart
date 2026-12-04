import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import 'v3_icons.dart';

/// The page `<` back button (Figma `486:16728` on Bills): a `40×40dp` visual
/// slot with the `24dp` ink `chevron-left`, left-aligned inside a
/// [V3Size.minTapTarget] square, announced as "Back".
///
/// Shared by every page one level under Money (Bills, Spends, Income, Loans,
/// Savings) and Accounts and cards (`V3.10b`).
class V3BackButton extends StatelessWidget {
  final VoidCallback onTap;

  const V3BackButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Back',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                child: Center(
                  child: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.fabIcon,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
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
