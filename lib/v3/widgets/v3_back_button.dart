import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart' show AppShell;
import '../theme/v3_tokens.dart';
import 'v3_icons.dart';
import 'v3_pinned_header.dart';

/// The page `<` back button (Figma `486:16728` on Bills): a `40×40dp` visual
/// slot with the `24dp` ink `chevron-left`, left-aligned inside a
/// [V3Size.minTapTarget] square, announced as "Back".
///
/// Shared by every page reached from a tab, always beside the title through
/// `V3PageHeader(onBack:)` (`V3.13c`).
class V3BackButton extends StatelessWidget {
  final VoidCallback onTap;

  /// "Close" and a light icon on the full-screen photo (`V3.10f`).
  final String label;
  final Color color;

  const V3BackButton({
    super.key,
    required this.onTap,
    this.label = 'Back',
    this.color = V3Colors.ink,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    // Stays put while the page scrolls (V3.21d).
    return V3Pinned(child: Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: label,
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
                    color: color,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

/// Back from Spends, Bills, Loans, Savings or Income (change log 14): returns
/// to whatever opened the page; with nothing under it, goes to Money.
void v3BackOrMoney(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.maybePop();
    return;
  }
  AppShell.maybeNavigateTo(context, 'money');
}
