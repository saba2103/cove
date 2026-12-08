import 'dart:async';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import 'v3_popup.dart';

/// "Discard this?" (change 49; Figma `692:19283`, prototype `CONF.discard`).
abstract final class V3DiscardPopup {
  static const ValueKey<String> popupKey = ValueKey<String>('v3_discard_popup');
  static const ValueKey<String> discardButtonKey =
      ValueKey<String>('v3_discard_confirm_discard');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_discard_confirm_keep');

  static const String question = 'Discard this?';
  static const String title = 'Your changes';
  static const String line = 'What you typed goes. Nothing is saved.';

  /// Resolves to `true` on Discard; Keep editing, the dim and back give
  /// `false`.
  static Future<bool> ask(BuildContext context) => V3ConfirmPopup.ask(
    context,
    key: popupKey,
    question: question,
    title: title,
    line: line,
    yesLabel: 'Discard',
    noLabel: 'Keep editing',
    yesKey: discardButtonKey,
    noKey: keepButtonKey,
  );
}

/// The one place an add or edit form asks "Discard this?" (change 49).
///
/// Wrap a form's sheet in it. The form counts as changed once the person
/// taps anything inside it or types in it ([isChanged] covers text that
/// arrives without a tap). Then Close, Cancel ([requestClose]), a tap on the
/// dim and Android back (both reach the [PopScope] through
/// `Navigator.maybePop`) open the Discard pop-up; an untouched form closes
/// silently. The tap that asks to close never counts as a change.
class V3DiscardGuard extends StatefulWidget {
  final Widget child;

  /// The form's own sense of a change (text set without a tap, a picked
  /// value). Or-ed with the tap mark.
  final bool Function()? isChanged;

  /// Runs once leaving is allowed; `Navigator.pop(result)` when `null`.
  final VoidCallback? onClose;

  /// Routes the dim and Android back through [requestClose]. Turn off when
  /// the form already has its own [PopScope] that calls [requestClose].
  final bool interceptBack;

  const V3DiscardGuard({
    super.key,
    required this.child,
    this.isChanged,
    this.onClose,
    this.interceptBack = true,
  });

  static V3DiscardGuardState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<V3DiscardGuardState>();

  @override
  State<V3DiscardGuard> createState() => V3DiscardGuardState();
}

class V3DiscardGuardState extends State<V3DiscardGuard> {
  bool _tapped = false;
  bool _pendingTap = false;
  bool _asking = false;
  final Map<int, Offset> _downs = {};

  /// Whether leaving needs a confirm.
  bool get changed => _tapped || (widget.isChanged?.call() ?? false);

  /// Marks the form changed (a value picked in a pop-up over the form).
  void markChanged() => _tapped = true;

  /// The tap being handled is not an edit (a Delete or Stop link that asks
  /// first): it does not mark the form changed.
  void ignoreTap() => _pendingTap = false;

  void _onDown(PointerDownEvent e) => _downs[e.pointer] = e.position;

  void _onUp(PointerUpEvent e) {
    final down = _downs.remove(e.pointer);
    if (down == null || (e.position - down).distance > kTouchSlop) return;
    // The tap's own handler runs in this same event; it may be the close
    // that asks. Commit the mark after it, unless that close took it.
    _pendingTap = true;
    scheduleMicrotask(() {
      if (_pendingTap) _tapped = true;
      _pendingTap = false;
    });
  }

  /// `true` when the form may close: untouched, or Discard was chosen.
  Future<bool> confirmLeave() async {
    _pendingTap = false;
    if (!changed) return true;
    if (_asking) return false;
    _asking = true;
    final ok = await V3DiscardPopup.ask(context);
    _asking = false;
    return ok;
  }

  /// Close, Cancel or the dim: asks first when the form changed.
  Future<void> requestClose<T>([T? result]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!await confirmLeave() || !mounted) return;
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget child = widget.child;
    if (widget.interceptBack) {
      child = PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(requestClose());
        },
        child: child,
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerUp: _onUp,
      onPointerCancel: (e) => _downs.remove(e.pointer),
      child: child,
    );
  }
}
