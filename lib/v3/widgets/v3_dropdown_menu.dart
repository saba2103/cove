import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';

/// One drop-down menu open at a time (`V3.13d`, change 45: "opening the month
/// closes the view switch, and the other way round").
///
/// Every header drop-down opens through [show]; opening one closes the one
/// already open. The month menu uses it now; the view switch (Phase 15)
/// plugs in the same way.
abstract final class V3MenuHost {
  static Route<Object?>? _open;

  /// Whether a drop-down is open.
  static bool get isOpen => _open != null;

  /// Closes the open drop-down, if any, with no result.
  static void close() {
    final route = _open;
    _open = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  /// Opens [builder]'s menu under [anchor] (the pill's global rect) and
  /// returns what the menu popped, or null when it was closed.
  static Future<T?> show<T>({
    required BuildContext context,
    required Rect anchor,
    required double width,
    required WidgetBuilder builder,
    String barrierLabel = 'Close menu',
    Duration duration = V3Motion.chart,
  }) async {
    close();
    // The anchor in the navigator's own box, so the card lines up when the
    // navigator does not start at the screen's corner.
    final nav = Navigator.of(context);
    final box = nav.overlay?.context.findRenderObject();
    final local = box is RenderBox && box.hasSize
        ? Rect.fromPoints(
            box.globalToLocal(anchor.topLeft),
            box.globalToLocal(anchor.bottomRight),
          )
        : anchor;
    final route = V3DropdownRoute<T>(
      anchor: local,
      width: width,
      builder: builder,
      label: barrierLabel,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      duration: duration,
    );
    _open = route;
    final result = await nav.push(route);
    if (identical(_open, route)) _open = null;
    return result;
  }
}

/// The drop-down's route: no dim, the page stays in view. A tap or a drag
/// anywhere outside the card closes it and goes nowhere else; Back closes it.
/// The page does not scroll under it, so the card never has to follow the
/// pill (`V3.13d` item 4).
class V3DropdownRoute<T> extends PopupRoute<T> {
  final Rect anchor;
  final double width;
  final WidgetBuilder builder;
  final String label;
  final bool reduceMotion;

  /// How long the card takes to drop in (the month menu 220 ms, the view
  /// switch 180 ms).
  final Duration duration;

  V3DropdownRoute({
    required this.anchor,
    required this.width,
    required this.builder,
    required this.label,
    required this.reduceMotion,
    this.duration = V3Motion.chart,
  });

  /// Gap between the pill's bottom and the card (`.mo-menu` top: 100% + 8).
  static const double gap = V3Space.sm;

  /// The card never runs closer than this to the screen's edges.
  static const double edge = V3Space.sm;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => label;

  @override
  Duration get transitionDuration =>
      reduceMotion ? V3Motion.quick : duration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return LayoutBuilder(
      builder: (context, box) => _page(context, box.biggest),
    );
  }

  Widget _page(BuildContext context, Size size) {
    final padding = MediaQuery.paddingOf(context);
    final cardWidth = width.clamp(0.0, size.width - 2 * edge);
    final right = (size.width - anchor.right).clamp(
      edge,
      size.width - cardWidth - edge,
    );
    final top = anchor.bottom + gap;
    final maxHeight = (size.height - padding.bottom - edge - top).clamp(
      0.0,
      double.infinity,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => Navigator.of(context).pop(),
            onPanStart: (_) => Navigator.of(context).pop(),
          ),
        ),
        Positioned(
          top: top,
          right: right,
          width: cardWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: V3DropdownCard(child: builder(context)),
          ),
        ),
      ],
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: V3Motion.flowOut);
    // Reduce Motion: a short fade, no slide.
    if (reduceMotion) return FadeTransition(opacity: curved, child: child);
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -V3Space.xs * (1 - curved.value)),
          child: child,
        ),
      ),
    );
  }
}

/// The drop-down card: `paper`, radius 20, padding 6, two soft shadows
/// (`.mo-menu` / `.vw-menu`).
class V3DropdownCard extends StatelessWidget {
  final Widget child;
  const V3DropdownCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.dropdown,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
          shadows: V3Shadow.dropdown,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.navPadding),
          child: child,
        ),
      ),
    );
  }
}
