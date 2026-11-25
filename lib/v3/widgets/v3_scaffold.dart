import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/cove_max_width.dart';
import '../theme/v3_tokens.dart';

/// Light-only page scaffold for Cove v3 ("Ancy's Cove").
///
/// - Canvas: [V3Colors.bg] (`#E8E8E8`).
/// - Side margin: [V3Space.pageMargin] (`20dp`).
/// - Header slot: starts [V3Space.headerTop] (`64dp`) from the top of the
///   viewport on standard status bars and expands safely (`topInset + V3Space.md`)
///   on deep camera cutouts.
/// - Bottom clearance: [V3Space.navClearance] + `MediaQuery.paddingOf(context).bottom`
///   when [hasBottomNav] is `true`, keeping scroll content clear of the floating nav.
/// - Wide viewports (`>= 600dp`): centres content within [CoveMaxWidth] (`420dp`).
class V3Scaffold extends StatelessWidget {
  final Widget? header;
  final Widget body;
  final Widget? bottomBar;
  final ScrollController? controller;
  final bool scrollable;
  final bool hasBottomNav;
  final double headerGap;
  final double? topPadding;
  final Color backgroundColor;

  const V3Scaffold({
    super.key,
    this.header,
    required this.body,
    this.bottomBar,
    this.controller,
    this.scrollable = true,
    this.hasBottomNav = true,
    this.headerGap = V3Space.md,
    this.topPadding,
    this.backgroundColor = V3Colors.bg,
  });

  /// Safe-area-aware top offset: at least [V3Space.headerTop] (`64dp`) from the
  /// top of the screen, and at least `MediaQuery.paddingOf(context).top + V3Space.md`
  /// when a tall cutout exceeds `48dp`.
  static double topPaddingFor(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return math.max(V3Space.headerTop, topInset + V3Space.md);
  }

  /// Bottom scroll padding clearing the floating nav bar (or standard bottom
  /// inset when [hasBottomNav] is `false`).
  static double bottomClearanceFor(
    BuildContext context, {
    bool hasBottomNav = true,
  }) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return (hasBottomNav ? V3Space.navClearance : V3Space.lg) + bottomInset;
  }

  @override
  Widget build(BuildContext context) {
    final topPad = topPadding ?? topPaddingFor(context);
    final bottomPad = bottomClearanceFor(context, hasBottomNav: hasBottomNav);

    Widget content;
    if (scrollable) {
      content = SingleChildScrollView(
        controller: controller,
        padding: EdgeInsets.only(
          left: V3Space.pageMargin,
          right: V3Space.pageMargin,
          top: topPad,
          bottom: bottomPad,
        ),
        child: CoveMaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (header != null) ...[
                header!,
                SizedBox(height: headerGap),
              ],
              body,
            ],
          ),
        ),
      );
    } else {
      content = Padding(
        padding: EdgeInsets.only(
          left: V3Space.pageMargin,
          right: V3Space.pageMargin,
          top: topPad,
          bottom: bottomPad,
        ),
        child: CoveMaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (header != null) ...[
                header!,
                SizedBox(height: headerGap),
              ],
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: bottomBar == null
          ? content
          : Stack(
              fit: StackFit.expand,
              children: [
                content,
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: bottomBar!,
                ),
              ],
            ),
    );
  }
}
