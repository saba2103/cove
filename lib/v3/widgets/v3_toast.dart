import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_max_width.dart';
import '../../core/widgets/cove_toast.dart' show CoveToast, CoveToastEntry;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

export '../../core/widgets/cove_toast.dart' show CoveToastEntry;

/// Restyled v3 toast / undo bar ("Ancy's Cove"): dark [V3Colors.ink] squircle
/// pill (`22dp` [V3Radius.toast]), white [V3Text.pill] copy, and warm light-orange
/// [V3Colors.toastUndo] (`10.75:1`) Undo action with a `48×48dp` hit target.
///
/// Reuses [CoveToastEntry] and [CoveToast.kAccessibleUndoDuration] (`20s` WCAG
/// 2.2.1 extension + focus pause), with v3's `3.2s` ([V3Motion.toast]) default
/// timeout.
class V3Toast extends StatefulWidget {
  final String message;
  final String undoLabel;
  final VoidCallback? onUndo;
  final ValueChanged<bool>? onFocusChanged;

  const V3Toast({
    super.key,
    required this.message,
    this.undoLabel = 'Undo',
    this.onUndo,
    this.onFocusChanged,
  });

  /// Resolves auto-dismiss duration: pauses (`null`) while Undo is focused,
  /// extends to `20s` ([CoveToast.kAccessibleUndoDuration]) under accessible
  /// navigation, and defaults to [V3Motion.toast] (`3.2s`).
  static Duration? effectiveDurationFor({
    required bool hasUndo,
    required bool accessibleNavigation,
    required bool hasFocus,
  }) {
    if (hasUndo && hasFocus) return null;
    if (hasUndo && accessibleNavigation) {
      return CoveToast.kAccessibleUndoDuration;
    }
    return V3Motion.toast;
  }

  @override
  State<V3Toast> createState() => _V3ToastState();
}

class _V3ToastState extends State<V3Toast> {
  bool _undoPressed = false;

  @override
  Widget build(BuildContext context) {
    final hasUndo = widget.onUndo != null;
    final isScaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.3;

    final pill = Container(
      key: const ValueKey('v3_toast_pill'),
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      padding: EdgeInsets.only(
        left: V3Space.pageMargin,
        right: hasUndo ? V3Space.xs : V3Space.pageMargin,
        top: V3Space.sm,
        bottom: V3Space.sm,
      ),
      decoration: CoveShape.decoration(
        V3Radius.toast,
        color: V3Colors.ink,
        shadows: V3Shadow.bar,
        smoothing: V3Radius.smoothing,
      ),
      child: isScaled && hasUndo
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: V3Space.md),
                  child: Text(
                    widget.message,
                    style: V3Text.pill.copyWith(color: V3Colors.paper),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildUndoButton(),
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.message,
                    style: V3Text.pill.copyWith(color: V3Colors.paper),
                  ),
                ),
                if (hasUndo) ...[
                  const SizedBox(width: V3Space.sm),
                  _buildUndoButton(),
                ],
              ],
            ),
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        type: MaterialType.transparency,
        child: pill,
      ),
    );
  }

  Widget _buildUndoButton() {
    return Focus(
      onFocusChange: widget.onFocusChanged,
      child: Semantics(
        container: true,
        button: true,
        enabled: widget.onUndo != null,
        onTap: widget.onUndo,
        label: widget.undoLabel,
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('v3_toast_undo'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onUndo,
          onTapDown: (_) => setState(() => _undoPressed = true),
          onTapUp: (_) => setState(() => _undoPressed = false),
          onTapCancel: () => setState(() => _undoPressed = false),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.md),
              child: Center(
                child: Opacity(
                  opacity: _undoPressed ? 0.75 : 1.0,
                  child: Text(
                    widget.undoLabel,
                    style: V3Text.pill.copyWith(
                      color: V3Colors.toastUndo,
                    ),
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

/// Overlay host that displays one [V3Toast] at a time above the floating nav
/// bar, replacing any active toast immediately and honouring WCAG 2.2.1 focus
/// pause and accessible-navigation timeout extension.
class V3ToastHost extends StatefulWidget {
  final Widget child;
  final CoveToastEntry? initialToast;
  final bool autoDismiss;
  final bool aboveNavBar;

  const V3ToastHost({
    super.key,
    required this.child,
    this.initialToast,
    this.autoDismiss = true,
    this.aboveNavBar = true,
  });

  static V3ToastHostState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<V3ToastHostState>();
  }

  @override
  State<V3ToastHost> createState() => V3ToastHostState();
}

class V3ToastHostState extends State<V3ToastHost> {
  CoveToastEntry? _active;
  Timer? _timer;
  bool _hasFocus = false;

  CoveToastEntry? get activeToast => _active;

  @override
  void initState() {
    super.initState();
    _active = widget.initialToast;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autoDismiss && _active != null && _timer == null && !_hasFocus) {
      _scheduleAutoDismiss();
    }
  }

  void show(CoveToastEntry entry) {
    _timer?.cancel();
    setState(() {
      _active = entry;
      _hasFocus = false;
    });
    if (widget.autoDismiss) {
      _scheduleAutoDismiss();
    }
  }

  void dismiss() {
    _timer?.cancel();
    _timer = null;
    if (_active != null && mounted) {
      setState(() {
        _active = null;
        _hasFocus = false;
      });
    }
  }

  void _handleFocusChanged(bool focused) {
    if (_hasFocus == focused) return;
    setState(() => _hasFocus = focused);
    if (focused) {
      _timer?.cancel();
      _timer = null;
    } else if (_active != null && widget.autoDismiss) {
      _scheduleAutoDismiss();
    }
  }

  void _scheduleAutoDismiss() {
    _timer?.cancel();
    _timer = null;
    final entry = _active;
    if (entry == null || !mounted || !widget.autoDismiss) return;

    final accessible = MediaQuery.accessibleNavigationOf(context);
    final duration = V3Toast.effectiveDurationFor(
      hasUndo: entry.onUndo != null,
      accessibleNavigation: accessible,
      hasFocus: _hasFocus,
    );
    if (duration != null) {
      _timer = Timer(duration, dismiss);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _active;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottomOffset =
        (widget.aboveNavBar ? V3Space.navClearance : V3Space.lg) + safeBottom;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (entry != null)
          Positioned(
            left: V3Space.pageMargin,
            right: V3Space.pageMargin,
            bottom: bottomOffset,
            child: Center(
              child: ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3Toast(
                    key: ValueKey('v3_active_toast_${entry.message}'),
                    message: entry.message,
                    undoLabel: entry.undoLabel,
                    onUndo: entry.onUndo == null
                        ? null
                        : () {
                            final cb = entry.onUndo!;
                            dismiss();
                            cb();
                          },
                    onFocusChanged: _handleFocusChanged,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
