import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_max_width.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Bottom sheet surface for Cove v3 ("Ancy's Cove", Figma `486:11901` & `486:14076`).
///
/// - Top corners: [V3Radius.sheet] (`24dp` squircle via [CoveShape]).
/// - Grabber: `36×4dp` ([V3Size.sheetGrabberWidth] × [V3Size.sheetGrabberHeight])
///   positioned `10dp` from the top with `14dp` below (`28dp` visual zone), backed
///   by a centred `48dp`-tall accessible tap target.
/// - Scrim: [V3Colors.scrim] (`42%` ink dim).
/// - Drag to dismiss: translates with downward drag and calls [onDismiss] once
///   the drag exceeds [V3Size.minTapTarget] (`48dp`) or velocity `> 200 px/s`.
/// - Keyboard-aware: pads the bottom by `MediaQuery.viewInsetsOf(context).bottom`
///   so open keyboards lift the sheet without hiding inputs or buttons.
class V3Sheet extends StatefulWidget {
  static final Set<Object> _mountedModals = <Object>{};

  /// `true` whenever at least one modal [V3Sheet.show] dialog or
  /// [V3Popup.show] pop-up is mounted on screen (including the `+` Add flow, filter sheet, budget setup, etc.).
  static bool get hasOpenModalSheet => _mountedModals.isNotEmpty;

  /// Resets modal tracking state between isolated widget tests.
  static void resetTestState() {
    _mountedModals.clear();
  }

  final String? capsLabel;
  final String? title;
  final Widget? topBar;
  final Widget child;
  final bool showGrabber;
  final VoidCallback? onDismiss;
  final Color backgroundColor;
  final ScrollController? scrollController;

  /// Horizontal inset applied around [child] (`V3Space.pageMargin` `20dp` by
  /// default; set to `0` when [child] contains full-bleed horizontal scroll
  /// strips such as Step 1's category chips).
  final double childHorizontalPadding;

  /// Gap under the grabber ([V3Space.cardPadding] by default). The item sheet
  /// (V3.14c) uses [V3Space.navPadding] so its 40dp top row circles sit 24dp
  /// from the top (692:16547).
  final double grabberBottomGap;

  /// Tall sheet (change 44): always [V3Size.sheetTopClearance] (54dp) from the
  /// top, content scrolling inside, instead of as tall as its content.
  final bool fillHeight;

  /// Labels the sheet as a dialog for screen readers (V3.14c item 6).
  final String? semanticLabel;

  const V3Sheet({
    super.key,
    this.capsLabel,
    this.title,
    this.topBar,
    required this.child,
    this.showGrabber = true,
    this.onDismiss,
    this.backgroundColor = V3Colors.bg,
    this.scrollController,
    this.childHorizontalPadding = V3Space.pageMargin,
    this.grabberBottomGap = V3Space.cardPadding,
    this.fillHeight = false,
    this.semanticLabel,
  });

  /// Presents a modal [V3Sheet] over [V3Colors.scrim] respecting Reduce Motion.
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    String barrierLabel = 'Dismiss sheet',
  }) {
    final duration = V3Motion.resolve(context, V3Motion.sheet);

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
      barrierColor: V3Colors.scrim,
      transitionDuration: duration,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return V3ModalTracker(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(dialogContext),
              child: RepaintBoundary(
                child: Material(
                  type: MaterialType.transparency,
                  child: builder(dialogContext),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        if (duration == Duration.zero) return child;
        return _V3SheetSlideTransition(
          animation: animation,
          child: child,
        );
      },
    );
  }

  @override
  State<V3Sheet> createState() => _V3SheetState();
}

/// Counts a mounted modal in [V3Sheet.hasOpenModalSheet] while it is on
/// screen. Every [V3Sheet.show] and every [V3Popup.show] wraps its page in one,
/// so the nav and the one-bar guard see a pop-up the same as a sheet.
class V3ModalTracker extends StatefulWidget {
  final Widget child;

  const V3ModalTracker({super.key, required this.child});

  @override
  State<V3ModalTracker> createState() => V3ModalTrackerState();
}

class V3ModalTrackerState extends State<V3ModalTracker> {
  @override
  void initState() {
    super.initState();
    V3Sheet._mountedModals.add(this);
  }

  @override
  void dispose() {
    V3Sheet._mountedModals.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _V3SheetSlideTransition extends StatefulWidget {
  final Animation<double> animation;
  final Widget child;

  const _V3SheetSlideTransition({
    required this.animation,
    required this.child,
  });

  @override
  State<_V3SheetSlideTransition> createState() =>
      _V3SheetSlideTransitionState();
}

class _V3SheetSlideTransitionState extends State<_V3SheetSlideTransition> {
  late CurvedAnimation _curved;
  late Animation<Offset> _position;

  @override
  void initState() {
    super.initState();
    _initAnimation();
  }

  @override
  void didUpdateWidget(covariant _V3SheetSlideTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      _curved.dispose();
      _initAnimation();
    }
  }

  void _initAnimation() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: V3Motion.easing,
      reverseCurve: V3Motion.easing.flipped,
    );
    _position = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _position,
      child: widget.child,
    );
  }
}

class _V3SheetState extends State<V3Sheet> {
  double _dragOffset = 0.0;
  bool _dragging = false;

  static const double _kFlingVelocityThreshold = 200.0;

  void _handleDragStart(DragStartDetails _) {
    if (widget.onDismiss == null) return;
    setState(() => _dragging = true);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (widget.onDismiss == null) return;
    final next = (_dragOffset + (details.primaryDelta ?? 0.0)).clamp(
      0.0,
      double.infinity,
    );
    setState(() => _dragOffset = next);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (widget.onDismiss == null) return;
    final velocity = details.primaryVelocity ?? 0.0;
    final shouldDismiss = _dragOffset >= V3Size.minTapTarget ||
        velocity > _kFlingVelocityThreshold;
    setState(() {
      _dragging = false;
      _dragOffset = 0.0;
    });
    if (shouldDismiss) {
      widget.onDismiss?.call();
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (widget.onDismiss == null ||
        notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is OverscrollNotification &&
        notification.metrics.pixels <= 0.0 &&
        notification.overscroll < 0.0) {
      setState(() {
        _dragging = true;
        _dragOffset = (_dragOffset - notification.overscroll).clamp(
          0.0,
          double.infinity,
        );
      });
      return false;
    }

    if (notification is ScrollEndNotification && _dragging) {
      _handleDragEnd(notification.dragDetails ?? DragEndDetails());
      return false;
    }

    return false;
  }

  BoxConstraints fillHeightConstraints(double maxSheetHeight) =>
      widget.fillHeight
          ? BoxConstraints.tightFor(height: maxSheetHeight)
          : BoxConstraints(maxHeight: maxSheetHeight);

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxSheetHeight = screenHeight > V3Size.sheetTopClearance * 2
        ? screenHeight - V3Size.sheetTopClearance
        : screenHeight;

    Widget sheetSurface = ConstrainedBox(
      constraints: fillHeightConstraints(maxSheetHeight),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.only(bottom: keyboardInset),
        decoration: CoveShape.topDecoration(
          V3Radius.sheet,
          color: widget.backgroundColor,
          smoothing: V3Radius.smoothing,
        ),
        child: Stack(
                children: [
                  Column(
                    mainAxisSize: widget.fillHeight
                        ? MainAxisSize.max
                        : MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.showGrabber)
                        Padding(
                          padding: EdgeInsets.only(
                            top: V3Space.sheetTopPadding,
                            bottom: widget.grabberBottomGap,
                          ),
                          child: Center(
                            child: Container(
                              width: V3Size.sheetGrabberWidth,
                              height: V3Size.sheetGrabberHeight,
                              decoration: CoveShape.decoration(
                                V3Radius.pill,
                                color: V3Colors.midMark,
                                smoothing: V3Radius.smoothing,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: V3Space.md),
                      Flexible(
                        fit: widget.fillHeight
                            ? FlexFit.tight
                            : FlexFit.loose,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _handleScrollNotification,
                          child: SingleChildScrollView(
                            controller: widget.scrollController,
                            physics: const ClampingScrollPhysics(),
                            padding: EdgeInsets.only(
                              bottom: V3Space.sheetBottom + safeBottom,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (widget.topBar != null) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: V3Space.pageMargin,
                                    ),
                                    child: widget.topBar!,
                                  ),
                                  const SizedBox(height: V3Space.gridGap),
                                ],
                                if (widget.capsLabel != null) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: V3Space.pageMargin,
                                    ),
                                    child: Text(
                                      widget.capsLabel!.toUpperCase(),
                                      style: V3Text.widgetCaps.copyWith(
                                        color: V3Colors.graphite,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: V3Space.sm),
                                ],
                                if (widget.title != null) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: V3Space.pageMargin,
                                    ),
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        widget.title!,
                                        style: V3Text.sheetTitle.copyWith(
                                          color: V3Colors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: V3Space.md),
                                ],
                                if (widget.childHorizontalPadding > 0.0)
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: widget.childHorizontalPadding,
                                    ),
                                    child: widget.child,
                                  )
                                else
                                  widget.child,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.showGrabber)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Semantics(
                          container: true,
                          button: widget.onDismiss != null,
                          label: widget.onDismiss != null ? 'Close sheet' : null,
                          child: GestureDetector(
                            key: const ValueKey('v3_sheet_grabber'),
                            behavior: HitTestBehavior.translucent,
                            onTap: widget.onDismiss,
                            child: const SizedBox(
                              width: V3Space.navClearance,
                              height: V3Size.minTapTarget,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );

    if (widget.semanticLabel != null) {
      sheetSurface = Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: widget.semanticLabel,
        child: sheetSurface,
      );
    }

    if (Material.maybeOf(context) == null) {
      sheetSurface = Material(
        type: MaterialType.transparency,
        child: sheetSurface,
      );
    }

    // Always a translate (a pure offset adds no layer), so a drag that starts
    // in the scroll view keeps the same subtree and is not cut off.
    final Widget sheetContainer = Transform.translate(
      offset: Offset(0, _dragOffset),
      child: sheetSurface,
    );

    if (widget.onDismiss == null) {
      return sheetContainer;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: _handleDragStart,
      onVerticalDragUpdate: _handleDragUpdate,
      onVerticalDragEnd: _handleDragEnd,
      child: sheetContainer,
    );
  }
}

/// Deterministic composition of a [V3Sheet] over [V3Colors.scrim] and a
/// [background] widget (used by goldens and inline sheet previews).
class V3SheetBackdrop extends StatelessWidget {
  final Widget background;
  final V3Sheet sheet;
  final VoidCallback? onScrimTap;

  const V3SheetBackdrop({
    super.key,
    required this.background,
    required this.sheet,
    this.onScrimTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        Semantics(
          button: onScrimTap != null,
          label: onScrimTap != null ? 'Dismiss sheet' : null,
          child: GestureDetector(
            key: const ValueKey('v3_sheet_scrim'),
            behavior: HitTestBehavior.opaque,
            onTap: onScrimTap,
            child: const ColoredBox(color: V3Colors.scrim),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: sheet,
          ),
        ),
      ],
    );
  }
}
