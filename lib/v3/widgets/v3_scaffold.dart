import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../core/widgets/cove_max_width.dart';
import '../theme/v3_tokens.dart';
import 'v3_pinned_header.dart';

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
  final Widget? body;
  final List<Widget>? bodySlivers;
  final Widget? bottomBar;
  final ScrollController? controller;
  final bool scrollable;
  final bool hasBottomNav;
  final double headerGap;
  final double? topPadding;
  final Color backgroundColor;

  /// Pull down to try again (`V3.17i`); null keeps the page as it was.
  final RefreshCallback? onRefresh;

  /// The header's top row (its [V3Pinned] parts: back, title, controls)
  /// stays put while the page scrolls (`V3.21d`). Home sets it false.
  final bool pinTopRow;

  const V3Scaffold({
    super.key,
    this.header,
    required Widget this.body,
    this.bottomBar,
    this.controller,
    this.scrollable = true,
    this.hasBottomNav = true,
    this.headerGap = V3Space.md,
    this.topPadding,
    this.backgroundColor = V3Colors.bg,
    this.onRefresh,
    this.pinTopRow = true,
  }) : bodySlivers = null;

  /// Sliver-backed [CustomScrollView] variant of [V3Scaffold] so long lists
  /// (such as the Spends `All` tab) build lazily inside the single page scroll
  /// viewport while preserving identical safe-area insets and `420dp` wide
  /// centring (`[CoveMaxWidth]`).
  const V3Scaffold.slivers({
    super.key,
    this.header,
    required List<Widget> this.bodySlivers,
    this.bottomBar,
    this.controller,
    this.hasBottomNav = true,
    this.headerGap = V3Space.md,
    this.topPadding,
    this.backgroundColor = V3Colors.bg,
    this.pinTopRow = true,
  }) : body = null,
       scrollable = true,
       onRefresh = null;

  /// Safe-area-aware top offset: at least [V3Space.headerTop] (`64dp`) from the
  /// top of the screen, and at least `MediaQuery.paddingOf(context).top + V3Space.md`
  /// when a tall cutout exceeds `48dp`.
  static double topPaddingFor(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return math.max(V3Space.headerTop, topInset + V3Space.md);
  }

  /// Top offset for a page whose header starts with the Back row (Bills
  /// `486:16727`): the Back row sits higher than a bare title, at least
  /// [V3Size.sheetTopClearance] (`54dp`) from the top (`V3.10i`).
  static double backHeaderTopPaddingFor(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return math.max(V3Size.sheetTopClearance, topInset + V3Space.md);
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

  /// Horizontal page margin matching `[V3Space.pageMargin]` (`20dp`) on compact
  /// viewports and centring `[V3Size.maxContent]` (`420dp`) on wide viewports
  /// (`>= [CoveMaxWidth.kWideViewportThreshold]`).
  static double horizontalMarginFor(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= CoveMaxWidth.kWideViewportThreshold) {
      return math.max(V3Space.pageMargin, (width - V3Size.maxContent) / 2.0);
    }
    return V3Space.pageMargin;
  }

  @override
  Widget build(BuildContext context) {
    final topPad = topPadding ?? topPaddingFor(context);
    final bottomPad = bottomClearanceFor(context, hasBottomNav: hasBottomNav);

    Widget content;
    if (bodySlivers != null) {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final availW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          final maxContentW = CoveMaxWidth.maxWidthFor(context);
          final innerAvail = math.max(0.0, availW - V3Space.pageMargin * 2);
          final targetW = math.min(innerAvail, maxContentW);
          final hPad = math.max(V3Space.pageMargin, (availW - targetW) / 2.0);
          return CustomScrollView(
            controller: controller,
            slivers: [
              if (header != null && pinTopRow)
                V3PinnedHeaderSliver(
                  color: backgroundColor,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: hPad,
                      right: hPad,
                      top: topPad,
                      bottom: headerGap,
                    ),
                    child: header,
                  ),
                )
              else if (header != null)
                SliverPadding(
                  padding: EdgeInsets.only(
                    left: hPad,
                    right: hPad,
                    top: topPad,
                    bottom: headerGap,
                  ),
                  sliver: SliverToBoxAdapter(child: header),
                )
              else
                SliverToBoxAdapter(child: SizedBox(height: topPad)),
              for (final sliver in bodySlivers!)
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  sliver: sliver,
                ),
              SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
            ],
          );
        },
      );
    } else if (scrollable && header != null && pinTopRow) {
      // Same layout as the plain scroll view below, as two slivers so the
      // header's top row can stay put (V3.21d).
      content = CustomScrollView(
        controller: controller,
        // A plain ScrollPhysics keeps the platform's physics, as the scroll
        // view below has: null would make a primary CustomScrollView always
        // scrollable, and a page that fits would take drags from its body.
        physics: onRefresh == null
            ? const ScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        // The body is one box, built whole either way; a whole-page cache
        // keeps all of it in the screen reader's tree, as the plain scroll
        // view did.
        scrollCacheExtent: const ScrollCacheExtent.pixels(_kWholePageCache),
        slivers: [
          V3PinnedHeaderSliver(
            color: backgroundColor,
            child: Padding(
              padding: EdgeInsets.only(
                left: V3Space.pageMargin,
                right: V3Space.pageMargin,
                top: topPad,
                bottom: headerGap,
              ),
              child: CoveMaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header!],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.only(
              left: V3Space.pageMargin,
              right: V3Space.pageMargin,
              bottom: bottomPad,
            ),
            sliver: SliverToBoxAdapter(
              child: CoveMaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [body!],
                ),
              ),
            ),
          ),
        ],
      );
      if (onRefresh != null) {
        content = RefreshIndicator(
          color: V3Colors.ink,
          backgroundColor: V3Colors.paper,
          edgeOffset: topPad,
          onRefresh: onRefresh!,
          child: content,
        );
      }
    } else if (scrollable) {
      content = SingleChildScrollView(
        controller: controller,
        physics: onRefresh == null
            ? null
            : const AlwaysScrollableScrollPhysics(),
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
              if (header != null) ...[header!, SizedBox(height: headerGap)],
              body!,
            ],
          ),
        ),
      );
      if (onRefresh != null) {
        content = RefreshIndicator(
          color: V3Colors.ink,
          backgroundColor: V3Colors.paper,
          edgeOffset: topPad,
          onRefresh: onRefresh!,
          child: content,
        );
      }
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
              if (header != null) ...[header!, SizedBox(height: headerGap)],
              Expanded(child: body!),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: V3StatusBarBackdrop(
        color: backgroundColor,
        child: bottomBar == null
            ? content
            : Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(child: RepaintBoundary(child: content)),
                  Positioned(left: 0, right: 0, bottom: 0, child: bottomBar!),
                ],
              ),
      ),
    );
  }
}

/// How far past the screen a pinned box page keeps its body in the
/// semantics tree: further than any page is long.
const double _kWholePageCache = 100000.0;

/// Fills the strip behind the phone's status bar with the page's own
/// background, above the scrolling content (V3.10a, finding 3), so a
/// scrolled page never shows through the clock and icons. Every v3 page
/// gets it through [V3Scaffold]; a page with its own `Scaffold` wraps its
/// body in it. The strip is as tall as the top inset (0 with none), takes
/// the taps meant for what it hides and is not read out; the header below it does not move.
class V3StatusBarBackdrop extends StatelessWidget {
  static const ValueKey<String> stripKey = ValueKey<String>(
    'v3_status_bar_backdrop',
  );

  final Color color;
  final Widget child;

  const V3StatusBarBackdrop({
    super.key,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: top,
          // Hidden content under the strip cannot be tapped.
          child: AbsorbPointer(
            child: ColoredBox(key: stripKey, color: color),
          ),
        ),
      ],
    );
  }
}
