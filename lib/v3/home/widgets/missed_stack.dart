import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../bills/v3_bill_item_sheet.dart';
import '../../bills/v3_bill_sheets.dart' show skipBillMonthWithToast;
import '../../spends/spend_maths.dart' show fullSpendMonthName;
import '../../loans/v3_loan_view.dart';
import '../../savings/v3_did_you_put_it_in_sheet.dart';
import '../../savings/v3_goal_view.dart';
import '../../savings/v3_savings_page.dart';
import '../../savings/v3_savings_page_sections.dart' show V3SavingTickCircle;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../home_headline.dart' show HomeNowWidgetRef;
import '../v3_home_actions.dart';
import '../v3_home_missed_stack_data.dart';
import 'missed_payment_card.dart' show V3DashedBurntCirclePainter;

/// Home's missed payments as a stack (`V3.12k`, change 19, `692:12931`).
///
/// - One card on top; each other missed payment peeks out under it: the
///   first [kPeek1] down at 95% width, the next [kPeek2] down at 90% width
///   and 70% opacity. Three layers at most.
/// - Swipe the stack up for the next card, down for the previous (`V3.12o`,
///   PROPOSED direction). The top card follows the finger and the cards
///   behind slide forward one slot as it goes; on release it commits or
///   springs back ([kSpring]). The order loops both ways.
/// - Tapping the peeking edge (hit area [kPeekZoneHit] tall) and the "Show
///   next missed payment" action run the same spring as an up swipe.
///   Reduce Motion: no follow and no spring, a [kReducedFade] cross-fade.
/// - Tap the card to open the payment where it lives (Bills scrolled to the
///   bill, the loan, the goal). Each action clears its card; the next rises
///   in [kRiseDuration].
/// - The Bills, Loans and Savings pages keep their own single missed cards.
// NO-FRAME: missed stack of 2, and of 4 or more (only the stack of 3 has a
// frame, 692:12931); built from the same geometry, three layers at most.
class V3MissedStack extends ConsumerStatefulWidget {
  static const ValueKey<String> stackKey = ValueKey<String>('v3_missed_stack');
  static const ValueKey<String> topCardKey = ValueKey<String>(
    'v3_missed_stack_top',
  );
  static const ValueKey<String> peek1Key = ValueKey<String>(
    'v3_missed_stack_peek_1',
  );
  static const ValueKey<String> peek2Key = ValueKey<String>(
    'v3_missed_stack_peek_2',
  );
  static const ValueKey<String> peekHitKey = ValueKey<String>(
    'v3_missed_stack_peek_hit',
  );
  static const ValueKey<String> chevronKey = ValueKey<String>(
    'v3_missed_stack_chevron',
  );
  static const ValueKey<String> primaryButtonKey = ValueKey<String>(
    'v3_missed_stack_primary',
  );
  static const ValueKey<String> secondaryButtonKey = ValueKey<String>(
    'v3_missed_stack_secondary',
  );

  /// A missed EMI's Skip this month (`V3.16b`), between Mark it paid and
  /// Remind me tonight.
  static const ValueKey<String> skipEmiButtonKey = ValueKey<String>(
    'v3_missed_stack_skip_emi',
  );

  /// A moving layer `k` slots behind the top (`-1` is the previous card
  /// dropping in on a down swipe).
  static ValueKey<String> layerKey(int k) =>
      ValueKey<String>('v3_missed_stack_layer_$k');

  static const double kPeek1 = 9.0;
  static const double kPeek2 = 18.0;
  static const double kPeek1WidthFactor = 0.95;
  static const double kPeek2WidthFactor = 0.90;
  static const double kPeek2Opacity = 0.7;

  /// Space under the top card that holds the peeks (`692:12931`: frame 194,
  /// card 164). With two cards it is two less so the hit area still reaches
  /// [kPeekZoneHit] with the gap below.
  static const double kPeekZone3 = 30.0;
  static const double kPeekZone2 = 28.0;

  /// The peeking edge's tap target: zone plus the gap under the stack.
  static const double kPeekZoneHit = V3Size.minTapTarget;

  /// Mark as paid: the next card rises in this time (`flowOut`).
  static const Duration kRiseDuration = Duration(milliseconds: 260);
  static const Duration kReducedFade = Duration(milliseconds: 150);

  // V3.12o swipe. One card of drag is [kSwipeLift] px.
  static const double kSwipeLift = 150.0;
  static const double kSwipeDropFrom = 70.0;
  static const double kSwipeAwayScale = 0.97;
  static const double kCommitFraction = 0.30;
  static const double kFlingFraction = 0.05;

  /// Fling speed that commits, px per second (0.5 px per ms).
  static const double kFlingVelocity = 500.0;
  static const double kFlingCarry = 0.6;

  /// A stack of one moves this far at most, then springs back.
  static const double kLoneNudge = 8.0;
  static const SpringDescription kSpring = SpringDescription(
    mass: 1.0,
    stiffness: 520.0,
    damping: 36.0,
  );

  /// Resting place of layer [k] in a stack of [layers] layers; a slot past
  /// the last is the last one, unseen.
  static V3StackPose slot(int k, int layers) {
    if (k <= 0) return kV3StackRest;
    if (k >= layers) {
      final last = slot(layers - 1, layers);
      return (dy: last.dy, scale: last.scale, opacity: 0.0);
    }
    return k == 1
        ? (dy: kPeek1, scale: kPeek1WidthFactor, opacity: 1.0)
        : (dy: kPeek2, scale: kPeek2WidthFactor, opacity: kPeek2Opacity);
  }

  /// Where layer [k] is at drag progress [p] (`+1` one card up, `-1` one
  /// card down) in a stack of [count]. Layer `-1` is the previous card.
  static V3StackPose poseAt(int k, double p, int count) {
    final layers = count >= 3 ? 3 : count;
    if (count <= 1) {
      return k == 0
          ? (dy: -kSwipeLift * p, scale: 1.0, opacity: 1.0)
          : kV3StackHidden;
    }
    if (p >= 0.0) {
      if (k < 0) return kV3StackHidden;
      if (k == 0) {
        return (
          dy: -kSwipeLift * p,
          scale: 1.0 - (1.0 - kSwipeAwayScale) * p,
          opacity: 1.0 - p,
        );
      }
      return _lerp(slot(k, layers), slot(k - 1, layers), p);
    }
    final q = -p;
    if (k < 0) {
      return (
        dy: -kSwipeDropFrom * (1.0 - q),
        scale: kSwipeAwayScale + (1.0 - kSwipeAwayScale) * q,
        opacity: q,
      );
    }
    return _lerp(slot(k, layers), slot(k + 1, layers), q);
  }

  static V3StackPose _lerp(V3StackPose a, V3StackPose b, double t) => (
    dy: a.dy + (b.dy - a.dy) * t,
    scale: a.scale + (b.scale - a.scale) * t,
    opacity: a.opacity + (b.opacity - a.opacity) * t,
  );

  final List<V3MissedStackItem> items;

  /// Gap under the stack (the Home slot's bottom spacing); it belongs to the
  /// stack so the peeking edge's hit area can use it.
  final double bottomGap;

  /// Test and snapshot overrides; `null` runs the live action.
  final ValueChanged<V3MissedStackItem>? onOpen;
  final ValueChanged<V3MissedStackItem>? onPrimary;
  final ValueChanged<V3MissedStackItem>? onSecondary;

  const V3MissedStack({
    super.key,
    required this.items,
    this.bottomGap = V3Space.md,
    this.onOpen,
    this.onPrimary,
    this.onSecondary,
  });

  /// The headline-style spoken label of one card.
  static String semanticLabelFor(
    V3MissedStackItem item, {
    required int index,
    required int count,
  }) {
    final what = switch (item.kind) {
      V3MissedStackKind.emi => '${item.name} EMI',
      V3MissedStackKind.bill => '${item.name} bill',
      V3MissedStackKind.saving => '${item.name} saving',
    };
    final position = count > 1
        ? 'Missed payment ${index + 1} of $count'
        : 'Missed payment';
    return '$position, $what, ₹${formatCoveAmount(item.amount)}';
  }

  @override
  ConsumerState<V3MissedStack> createState() => _V3MissedStackState();
}

/// Offset down, scale (about the bottom centre) and opacity of one layer.
typedef V3StackPose = ({double dy, double scale, double opacity});

const V3StackPose kV3StackRest = (dy: 0.0, scale: 1.0, opacity: 1.0);
const V3StackPose kV3StackHidden = (dy: 0.0, scale: 1.0, opacity: 0.0);

class _V3MissedStackState extends ConsumerState<V3MissedStack>
    with TickerProviderStateMixin {
  late final AnimationController _rise;

  /// Drag progress: `+1` is one card up (next), `-1` one card down.
  late final AnimationController _p;

  String? _topId;
  int _topIndex = 0;

  /// The moving tree (real cards behind) is on while a drag or spring runs.
  bool _moving = false;
  bool _dragging = false;

  /// A touch stopped a spring; it settles again if no drag takes over.
  bool _held = false;

  /// Finger travel in px, up positive, after the rubber band.
  double _drag = 0.0;
  double _target = 0.0;
  int _gen = 0;

  /// The side (`1` next, `-1` previous) a spring back comes from, so the
  /// stack's height does not cross to the other card when the spring passes
  /// zero by a hair (V3.21v).
  double _side = 0.0;

  /// How far the height has eased in this spring; it only goes one way, so
  /// the page below never wobbles back as the spring settles (V3.21v).
  double _heightT = 0.0;

  @override
  void initState() {
    super.initState();
    _rise = AnimationController(
      vsync: this,
      duration: V3MissedStack.kRiseDuration,
      value: 1.0,
    );
    _p = AnimationController.unbounded(vsync: this);
    _topId = widget.items.isEmpty ? null : widget.items.first.id;
  }

  @override
  void didUpdateWidget(covariant V3MissedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final items = widget.items;
    if (items.isEmpty) return;
    final at = items.indexWhere((i) => i.id == _topId);
    if (at >= 0) {
      _topIndex = at;
      if (items.length != oldWidget.items.length) _stopMoving();
      return;
    }
    // The top card cleared (paid, put in, skipped): the next one rises.
    _stopMoving();
    _topIndex = _topIndex.clamp(0, items.length - 1);
    _topId = items[_topIndex].id;
    if (!_reduceMotion) _rise.forward(from: 0.0);
  }

  void _stopMoving() {
    _gen++;
    _p.stop();
    _p.value = 0.0;
    _drag = 0.0;
    _held = false;
    _moving = false;
    _side = 0.0;
  }

  @override
  void dispose() {
    _rise.dispose();
    _p.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  int get _count => widget.items.length;

  int get _safeIndex {
    final at = widget.items.indexWhere((i) => i.id == _topId);
    return at >= 0 ? at : _topIndex.clamp(0, widget.items.length - 1);
  }

  // ---- Changing the card: one path for swipe, tap, chevron and actions.

  /// Next ([dir] `1`) or previous (`-1`), as an up or down swipe would.
  void _go(int dir) {
    if (_count < 2) return;
    if (_reduceMotion) {
      _commit(dir);
      return;
    }
    if (_p.isAnimating && _target == dir) return;
    _springTo(dir.toDouble(), 0.0);
  }

  void _showNext() => _go(1);
  void _showPrevious() => _go(-1);

  void _commit(int dir) {
    final n = _count;
    if (n < 2) return;
    HapticFeedback.selectionClick();
    setState(() {
      _topIndex = (_safeIndex + dir) % n;
      _topId = widget.items[_topIndex].id;
      _stopMoving();
    });
  }

  void _springTo(double target, double velocity) {
    final gen = ++_gen;
    _target = target;
    _side = target == 0.0 ? _p.value.sign : target.sign;
    _heightT = _p.value.abs().clamp(0.0, 1.0);
    _rise.value = 1.0;
    if (!_moving) setState(() => _moving = true);
    final sim = SpringSimulation(
      V3MissedStack.kSpring,
      _p.value,
      target,
      velocity,
    );
    _p.animateWith(_ClampedSimulation(sim)).then((_) {
      if (!mounted || gen != _gen) return;
      if (target == 0.0) {
        setState(_stopMoving);
      } else {
        _commit(target.sign.toInt());
      }
    });
  }

  // ---- The drag.

  double _pFromDrag(double drag) => _count <= 1
      ? (drag / 2.0).clamp(
              -V3MissedStack.kLoneNudge,
              V3MissedStack.kLoneNudge,
            ) /
            V3MissedStack.kSwipeLift
      : (drag / V3MissedStack.kSwipeLift).clamp(-1.0, 1.0);

  double _dragFromP(double p) =>
      p * V3MissedStack.kSwipeLift * (_count <= 1 ? 2.0 : 1.0);

  /// A drag already moving Home is not taken over.
  bool _mayClaim() {
    final scroll = context.findAncestorStateOfType<ScrollableState>();
    return !(scroll?.position.isScrollingNotifier.value ?? false);
  }

  void _onPointerDown(PointerDownEvent _) {
    if (!_p.isAnimating) return;
    _gen++;
    _p.stop();
    _held = true;
  }

  void _onPointerUp(PointerEvent _) {
    if (!_held || _dragging) return;
    _held = false;
    _drag = _dragFromP(_p.value);
    _release(0.0);
  }

  void _onDragStart(DragStartDetails _) {
    _gen++;
    _p.stop();
    _held = false;
    _dragging = true;
    _rise.value = 1.0;
    _drag = _dragFromP(_p.value);
    if (!_reduceMotion && !_moving) setState(() => _moving = true);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    final delta = -(d.primaryDelta ?? 0.0);
    // Past one card the finger's resistance doubles.
    _drag += _drag.abs() >= V3MissedStack.kSwipeLift ? delta / 2.0 : delta;
    if (!_reduceMotion) _p.value = _pFromDrag(_drag);
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    _release(-(d.primaryVelocity ?? 0.0));
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _release(0.0);
  }

  /// [velocity] in px per second, up positive.
  void _release(double velocity) {
    final dir = _drag > 0.0 ? 1 : (_drag < 0.0 ? -1 : 0);
    final dist = _drag.abs();
    const lift = V3MissedStack.kSwipeLift;
    final commit =
        _count >= 2 &&
        dir != 0 &&
        (dist > V3MissedStack.kCommitFraction * lift ||
            (velocity * dir > V3MissedStack.kFlingVelocity &&
                dist > V3MissedStack.kFlingFraction * lift));
    _drag = 0.0;
    if (_reduceMotion) {
      if (commit) _commit(dir);
      return;
    }
    final carry = _count >= 2
        ? V3MissedStack.kFlingCarry * velocity / lift
        : 0.0;
    _springTo(commit ? dir.toDouble() : 0.0, carry);
  }

  // ---- Actions.

  void _open(V3MissedStackItem item) {
    if (widget.onOpen != null) {
      widget.onOpen!(item);
      return;
    }
    switch (item.kind) {
      // V3.14d (PROPOSED 1): a missed bill or EMI opens its sheet over Home.
      case V3MissedStackKind.bill:
        unawaited(
          V3BillItem.open(
            context,
            item.subscription!.id,
            fallback: item.subscription,
          ),
        );
      case V3MissedStackKind.emi:
        unawaited(
          V3LoanItem.open(
            context,
            item.subscription!.id,
            fallback: item.subscription,
          ),
        );
      case V3MissedStackKind.saving:
        final goalId = item.saving!.goalId;
        unawaited(
          goalId == null
              ? V3SavingsPage.push(context, hasBottomNav: false)
              : V3GoalItem.open(context, goalId),
        );
    }
  }

  int get _otherCommitments =>
      widget.items.where((i) => i.kind != V3MissedStackKind.saving).length - 1;

  void _primary(V3MissedStackItem item) {
    if (widget.onPrimary != null) {
      widget.onPrimary!(item);
      return;
    }
    if (item.kind == V3MissedStackKind.saving) {
      unawaited(
        openDidYouPutItInSheet(
          context,
          item: item.saving!,
          toastHost: V3ToastHost.maybeOf(context),
        ),
      );
      return;
    }
    unawaited(
      markV3CommitmentPaidWithUndo(
        context,
        ref,
        item.subscription!,
        dueOn: item.dueOn,
        additionalCount: _otherCommitments.clamp(0, 999),
      ),
    );
  }

  /// V3.16b: a missed EMI's Skip this month (the bill's skip and toast).
  void _skipEmi(V3MissedStackItem item) {
    unawaited(
      skipBillMonthWithToast(
        context,
        ref,
        subscription: item.subscription!,
        now: ref.homeNow(),
        dueOn: item.dueOn,
      ),
    );
  }

  void _secondary(V3MissedStackItem item) {
    if (widget.onSecondary != null) {
      widget.onSecondary!(item);
      return;
    }
    if (item.kind == V3MissedStackKind.bill) {
      // V3.16a (change 21): a missed bill's Skip this month.
      unawaited(
        skipBillMonthWithToast(
          context,
          ref,
          subscription: item.subscription!,
          now: ref.homeNow(),
          dueOn: item.dueOn,
        ),
      );
      return;
    }
    if (item.kind == V3MissedStackKind.saving) {
      unawaited(
        skipSavingInstalment(
          ref: ref,
          context: context,
          item: item.saving!,
          toastHost: V3ToastHost.maybeOf(context),
        ),
      );
      return;
    }
    unawaited(
      remindV3MissedPaymentTonight(
        context,
        ref,
        item.subscription!,
        additionalCount: _otherCommitments.clamp(0, 999),
      ),
    );
  }

  // ---- Build.

  /// The top card's pose: the drag, or the rise after Mark as paid.
  V3StackPose _topPose(double p) {
    if (_moving) return V3MissedStack.poseAt(0, _signed(p), _count);
    if (_rise.value < 1.0) {
      final u = V3Motion.flowOut.transform(_rise.value);
      return (
        dy: 8.0 * (1.0 - u),
        scale: 0.96 + 0.04 * u,
        opacity: 0.4 + 0.6 * u,
      );
    }
    return kV3StackRest;
  }

  /// A spring back can pass zero by a hair; keep the pose on its side.
  double _signed(double p) {
    if (_dragging) return p;
    if (_target > 0.0) return p.clamp(0.0, 1.0);
    if (_target < 0.0) return p.clamp(-1.0, 0.0);
    return p;
  }

  // NO-FRAME: the stack's height easing from card to card while it moves
  // (V3.21v, PROPOSED 1; comment added by V3.21ad, which found it missing).
  /// The signed progress the stack's height follows (V3.21v): the drag, or
  /// the spring kept on the side it came from, so the height never passes
  /// the next card's or comes back past the top card's.
  double _heightProgress(double p) {
    if (_dragging || _side == 0.0) return p;
    final t = (p * _side).clamp(0.0, 1.0);
    _heightT = _target == 0.0
        ? (t < _heightT ? t : _heightT)
        : (t > _heightT ? t : _heightT);
    return _side * _heightT;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final n = items.length;
    final index = _safeIndex;
    final item = items[index];
    final layers = n >= 3 ? 3 : n;
    final zone = switch (layers) {
      3 => V3MissedStack.kPeekZone3,
      2 => V3MissedStack.kPeekZone2,
      _ => 0.0,
    };
    final under = zone + widget.bottomGap;
    final reduce = _reduceMotion;
    final moving = _moving && !reduce;

    final Widget topCard = _MissedStackCard(
      key: ValueKey<String>('v3_missed_stack_card_${item.id}'),
      item: item,
      semanticLabel: V3MissedStack.semanticLabelFor(
        item,
        index: index,
        count: n,
      ),
      onOpen: () => _open(item),
      onNext: n > 1 ? _showNext : null,
      onPrevious: n > 1 ? _showPrevious : null,
      onPrimary: () => _primary(item),
      onSecondary: () => _secondary(item),
      onSkipEmi: () => _skipEmi(item),
    );
    final Widget top = RepaintBoundary(
      child: reduce
          ? AnimatedSwitcher(
              duration: V3MissedStack.kReducedFade,
              child: topCard,
            )
          : topCard,
    );

    // While moving, the next and the previous card are real cards (scaled,
    // so their words do not reflow) at the stack's eased height (V3.21v);
    // the layers that only peek are plain peeks, as at rest.
    final ghosts = <int, Widget>{};
    if (moving && n > 1) {
      for (final k in <int>[
        layers,
        for (var j = layers - 1; j >= 1; j--) j,
        -1,
        0,
      ]) {
        if (k > 1) {
          ghosts[k] = const RepaintBoundary(child: _PeekCard());
          continue;
        }
        final it = items[(index + k) % n];
        ghosts[k] = RepaintBoundary(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: _MissedStackCard(
                item: it,
                semanticLabel: '',
                fillHeight: true,
                shadows: k == 0 ? _kTopShadow : _kPeekShadow,
                onOpen: _noop,
                onNext: null,
                onPrevious: null,
                onPrimary: _noop,
                onSecondary: _noop,
                onSkipEmi: _noop,
              ),
            ),
          ),
        );
      }
    }

    // V3.21v: while moving, the next and the previous card are laid out (not
    // painted) at their own height, so the stack's height can follow the drag
    // from the top card's height to theirs.
    Widget? measure(int k) => moving && n > 1
        ? _MissedStackCard(
            item: items[(index + k) % n],
            semanticLabel: '',
            measureOnly: true,
            onOpen: _noop,
            onNext: null,
            onPrevious: null,
            onPrimary: _noop,
            onSecondary: _noop,
            onSkipEmi: _noop,
          )
        : null;
    final nextCard = measure(1);
    final previousCard = measure(-1);

    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerUp,
      child: RawGestureDetector(
        gestures: <Type, GestureRecognizerFactory>{
          _StackDragRecognizer:
              GestureRecognizerFactoryWithHandlers<_StackDragRecognizer>(
                () =>
                    _StackDragRecognizer(debugOwner: this, mayClaim: _mayClaim),
                // V3.21f: the phone's touch slop, as Home's scroll uses. A
                // RawGestureDetector does not pass it on, so the stack kept
                // the 18 px default while Home took a drag at about 8 dp.
                (r) => r
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..dragStartBehavior = DragStartBehavior.down
                  ..onStart = _onDragStart
                  ..onUpdate = _onDragUpdate
                  ..onEnd = _onDragEnd
                  ..onCancel = _onDragCancel,
              ),
        },
        child: LayoutBuilder(
          key: V3MissedStack.stackKey,
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            Widget peek(double down, double widthFactor, Key key) => Positioned(
              key: key,
              top: down,
              bottom: under - down,
              left: w * (1.0 - widthFactor) / 2.0,
              right: w * (1.0 - widthFactor) / 2.0,
              child: widthFactor == V3MissedStack.kPeek2WidthFactor
                  ? const Opacity(
                      opacity: V3MissedStack.kPeek2Opacity,
                      child: _PeekCard(),
                    )
                  : const _PeekCard(),
            );
            final hit = Positioned(
              key: V3MissedStack.peekHitKey,
              left: 0.0,
              right: 0.0,
              bottom: 0.0,
              height: under < V3MissedStack.kPeekZoneHit
                  ? V3MissedStack.kPeekZoneHit
                  : under,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showNext,
                ),
              ),
            );
            return AnimatedBuilder(
              animation: Listenable.merge(<Listenable>[_p, _rise]),
              builder: (context, _) {
                final p = _signed(_p.value);
                // V3.21v: going back, the top card slides to the first peek
                // at the stack's eased height, so it lands as the peek.
                final goingBack = moving && p < 0.0 && ghosts.containsKey(0);
                // V3.21v: only the card coming to the top shows its words; a
                // layer that only peeks is a plain peek, as at rest, so a
                // taller card's words never show in its edge.
                Widget ghost(int k) => Positioned(
                  key: V3MissedStack.layerKey(k),
                  top: 0.0,
                  bottom: under,
                  left: 0.0,
                  right: 0.0,
                  child: V3StackSlot(
                    pose: V3MissedStack.poseAt(k, p, n),
                    child: k == 1 && p <= 0.0
                        ? const RepaintBoundary(child: _PeekCard())
                        : ghosts[k]!,
                  ),
                );
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (moving)
                      for (final k in ghosts.keys.where((k) => k > 0)) ghost(k)
                    else ...[
                      if (layers >= 3)
                        peek(
                          V3MissedStack.kPeek2,
                          V3MissedStack.kPeek2WidthFactor,
                          V3MissedStack.peek2Key,
                        ),
                      if (layers >= 2)
                        peek(
                          V3MissedStack.kPeek1,
                          V3MissedStack.kPeek1WidthFactor,
                          V3MissedStack.peek1Key,
                        ),
                    ],
                    if (layers >= 2) hit,
                    Padding(
                      key: const ValueKey<String>('v3_missed_stack_top_slot'),
                      padding: EdgeInsets.only(bottom: under),
                      child: _EasedHeight(
                        progress: moving ? _heightProgress(p) : 0.0,
                        // Going back, the top card is drawn by layer 0 at the
                        // stack's eased height; this one keeps its taps.
                        paintTop: !goingBack,
                        top: KeyedSubtree(
                          key: V3MissedStack.topCardKey,
                          child: V3StackSlot(pose: _topPose(p), child: top),
                        ),
                        next: nextCard,
                        previous: previousCard,
                      ),
                    ),
                    if (goingBack) ghost(0),
                    if (moving && ghosts.containsKey(-1)) ghost(-1),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

void _noop() {}

/// Claims a vertical drag that starts on the stack, when it is at least
/// twice as vertical as horizontal and Home is not already scrolling.
class _StackDragRecognizer extends VerticalDragGestureRecognizer {
  final bool Function() mayClaim;
  Offset? _from;
  Offset _to = Offset.zero;

  _StackDragRecognizer({super.debugOwner, required this.mayClaim});

  @override
  bool isPointerAllowed(PointerEvent event) =>
      mayClaim() && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _from = event.position;
    _to = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _to = event.position;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    if (!super.hasSufficientGlobalDistanceToAccept(
      pointerDeviceKind,
      deviceTouchSlop,
    )) {
      return false;
    }
    final d = _to - (_from ?? _to);
    return d.dy.abs() >= 2.0 * d.dx.abs();
  }
}

/// A moving card's words at the layer's height (V3.21v): laid out at their
/// own height from the top. When the layer is shorter than the words, they
/// are cut [_kBlank] above its bottom, so the edge that peeks out under the
/// card in front is blank paper, as a resting peek is.
class _GhostWords extends SingleChildRenderObjectWidget {
  /// The card's own space under its buttons (padding and the button's
  /// overhang).
  static const double _kBlank = V3Space.md;

  const _GhostWords({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGhostWords();
}

class _RenderGhostWords extends RenderProxyBox {
  final LayerHandle<ClipRectLayer> _clip = LayerHandle<ClipRectLayer>();

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      constraints.biggest;

  @override
  void performLayout() {
    child?.layout(
      BoxConstraints(
        minWidth: constraints.minWidth,
        maxWidth: constraints.maxWidth,
      ),
      parentUsesSize: true,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (child.size.height <= size.height) {
      _clip.layer = null;
      context.paintChild(child, offset);
      return;
    }
    final h = (size.height - _GhostWords._kBlank).clamp(0.0, size.height);
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & Size(size.width, h),
      super.paint,
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

enum _EasedSlot { top, next, previous }

/// The top card at a height eased toward the next card's (V3.21v).
///
/// Lays out [top] and, while the stack moves, the [next] and [previous]
/// cards at their own height (never painted). Its height is the top card's
/// eased to the next card's by [progress] (`> 0`) or to the previous card's
/// (`< 0`), so the page below follows the finger and nothing jumps at the
/// commit. At rest ([progress] `0`) it is the top card's height exactly.
class _EasedHeight
    extends SlottedMultiChildRenderObjectWidget<_EasedSlot, RenderBox> {
  final double progress;
  final bool paintTop;
  final Widget top;
  final Widget? next;
  final Widget? previous;

  const _EasedHeight({
    required this.progress,
    this.paintTop = true,
    required this.top,
    this.next,
    this.previous,
  });

  @override
  Iterable<_EasedSlot> get slots => _EasedSlot.values;

  @override
  Widget? childForSlot(_EasedSlot slot) => switch (slot) {
    _EasedSlot.top => top,
    _EasedSlot.next => next,
    _EasedSlot.previous => previous,
  };

  @override
  _RenderEasedHeight createRenderObject(BuildContext context) =>
      _RenderEasedHeight(progress, paintTop);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderEasedHeight renderObject,
  ) {
    renderObject
      ..progress = progress
      ..paintTop = paintTop;
  }
}

class _RenderEasedHeight extends RenderBox
    with SlottedContainerRenderObjectMixin<_EasedSlot, RenderBox> {
  _RenderEasedHeight(this._progress, this._paintTop);

  bool _paintTop;
  set paintTop(bool v) {
    if (v == _paintTop) return;
    _paintTop = v;
    markNeedsPaint();
  }

  double _progress;
  set progress(double v) {
    if (v == _progress) return;
    _progress = v;
    markNeedsLayout();
  }

  RenderBox? get _top => childForSlot(_EasedSlot.top);

  @override
  double computeMinIntrinsicWidth(double height) =>
      _top?.getMinIntrinsicWidth(height) ?? 0.0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _top?.getMaxIntrinsicWidth(height) ?? 0.0;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _top?.getMinIntrinsicHeight(width) ?? 0.0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _top?.getMaxIntrinsicHeight(width) ?? 0.0;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _top?.getDryLayout(constraints) ?? constraints.smallest;

  @override
  void performLayout() {
    final top = _top;
    if (top == null) {
      size = constraints.smallest;
      return;
    }
    top.layout(constraints, parentUsesSize: true);
    final next = childForSlot(_EasedSlot.next);
    final previous = childForSlot(_EasedSlot.previous);
    next?.layout(constraints, parentUsesSize: true);
    previous?.layout(constraints, parentUsesSize: true);
    final from = top.size.height;
    final to = _progress > 0.0
        ? next?.size.height
        : (_progress < 0.0 ? previous?.size.height : null);
    final t = _progress.abs().clamp(0.0, 1.0);
    final height = to == null ? from : from + (to - from) * t;
    size = constraints.constrain(Size(top.size.width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final top = _top;
    if (top != null && _paintTop) context.paintChild(top, offset);
  }

  /// The top card is hit where it is drawn, even past an eased height that
  /// is shorter than it (its buttons work while the stack settles).
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _top?.hitTest(result, position: position) ?? false;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {}

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final top = _top;
    if (top != null) visitor(top);
  }
}

/// Keeps a spring inside one card either way: no visible overshoot.
class _ClampedSimulation extends Simulation {
  final Simulation inner;
  _ClampedSimulation(this.inner) : super(tolerance: inner.tolerance);

  @override
  double x(double time) => inner.x(time).clamp(-1.0, 1.0);

  @override
  double dx(double time) => inner.dx(time);

  @override
  bool isDone(double time) => inner.isDone(time);
}

/// One layer of the stack: moved down [V3StackPose.dy], scaled about its
/// bottom centre and faded. At rest it paints straight through, with no
/// layer (an `Opacity(1)` or a `Transform` wrapper shifts goldens).
class V3StackSlot extends SingleChildRenderObjectWidget {
  final V3StackPose pose;

  const V3StackSlot({super.key, required this.pose, required super.child});

  bool get isRest => pose.dy == 0.0 && pose.scale == 1.0 && pose.opacity >= 1.0;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStackSlot(pose);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderStackSlot).pose = pose;
  }
}

class _RenderStackSlot extends RenderProxyBox {
  _RenderStackSlot(this._pose);

  V3StackPose _pose;
  set pose(V3StackPose v) {
    if (v == _pose) return;
    final wasLayer = alwaysNeedsCompositing;
    final wasHidden = _alpha == 0;
    _pose = v;
    if (wasLayer != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
    if (wasHidden != (_alpha == 0)) markNeedsSemanticsUpdate();
    markNeedsPaint();
  }

  int get _alpha => (_pose.opacity.clamp(0.0, 1.0) * 255).round();

  bool get _identity => _pose.dy == 0.0 && _pose.scale == 1.0;

  Matrix4 get _transform {
    final w = size.width / 2.0;
    final h = size.height;
    return Matrix4.identity()
      ..translateByDouble(w, h + _pose.dy, 0.0, 1.0)
      ..scaleByDouble(_pose.scale, _pose.scale, 1.0, 1.0)
      ..translateByDouble(-w, -h, 0.0, 1.0);
  }

  @override
  bool get alwaysNeedsCompositing =>
      child != null && _alpha > 0 && _alpha < 255;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _alpha == 0) {
      layer = null;
      return;
    }
    void faded(PaintingContext c, Offset o) {
      if (_alpha == 255) {
        c.paintChild(child, o);
      } else {
        c.pushOpacity(o, _alpha, (cc, oo) => cc.paintChild(child, oo));
      }
    }

    if (_identity) {
      if (_alpha == 255) {
        layer = null;
        context.paintChild(child, offset);
      } else {
        layer = context.pushOpacity(
          offset,
          _alpha,
          (c, o) => c.paintChild(child, o),
          oldLayer: layer as OpacityLayer?,
        );
      }
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      faded,
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  /// A moved card is hit where it is drawn, not where it was laid out.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (_alpha == 0) return false;
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    if (_identity) return child.hitTest(result, position: position);
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (r, p) => child.hitTest(r, position: p),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (!_identity) transform.multiply(_transform);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_alpha > 0) super.visitChildrenForSemantics(visitor);
  }
}

/// A card behind the top one: `paper`, radius 14, a soft shadow so the edge
/// reads on the grey.
class _PeekCard extends StatelessWidget {
  const _PeekCard();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
          shadows: _kPeekShadow,
        ),
      ),
    );
  }
}

final List<BoxShadow> _kTopShadow = <BoxShadow>[
  BoxShadow(
    offset: const Offset(0.0, 1.0),
    blurRadius: 2.0,
    color: V3Colors.ink.withValues(alpha: 0.05),
  ),
  BoxShadow(
    offset: const Offset(0.0, 8.0),
    blurRadius: 18.0,
    color: V3Colors.ink.withValues(alpha: 0.06),
  ),
];

final List<BoxShadow> _kPeekShadow = <BoxShadow>[
  BoxShadow(
    offset: const Offset(0.0, 1.0),
    blurRadius: 2.0,
    color: V3Colors.ink.withValues(alpha: 0.06),
  ),
  BoxShadow(
    offset: const Offset(0.0, 6.0),
    blurRadius: 14.0,
    color: V3Colors.ink.withValues(alpha: 0.05),
  ),
];

// NO-FRAME: the bill and saving cards on Home's stack (only the EMI card has a
// frame); built from the prototype's missedList() words and today's actions.
class _MissedStackCard extends StatelessWidget {
  /// Visual top/bottom overhang of [V3ButtonSize.small] (`(48 - 36) / 2`).
  static const double _overhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3MissedStackItem item;
  final String semanticLabel;
  final VoidCallback onOpen;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;

  // NO-FRAME: a third button on the missed EMI card (V3.16b).
  /// A missed EMI's Skip this month (`V3.16b`); unused for bills and savings.
  final VoidCallback? onSkipEmi;

  /// A card behind the top while the stack moves: it takes the top card's
  /// height and clips its words to it.
  final bool fillHeight;
  final List<BoxShadow>? shadows;

  /// Laid out only, to read its height (V3.21v): no keys, never painted.
  final bool measureOnly;

  bool get _unkeyed => fillHeight || measureOnly;

  const _MissedStackCard({
    super.key,
    required this.item,
    required this.semanticLabel,
    required this.onOpen,
    required this.onNext,
    required this.onPrevious,
    required this.onPrimary,
    required this.onSecondary,
    this.onSkipEmi,
    this.fillHeight = false,
    this.shadows,
    this.measureOnly = false,
  });

  String get _title =>
      'Missed ₹${formatCoveAmount(item.amount)} for ${item.name}';

  String get _line => switch (item.kind) {
    V3MissedStackKind.emi =>
      'Due ${item.dueLabel}. Pay it today, then mark it paid.',
    V3MissedStackKind.bill =>
      'Due ${item.dueLabel}. Pay it, then mark it paid.',
    V3MissedStackKind.saving =>
      'Due ${item.dueLabel}. Put it in now, or skip this month.',
  };

  String get _primaryLabel => switch (item.kind) {
    V3MissedStackKind.emi => 'Mark it paid',
    V3MissedStackKind.bill => 'Mark as paid',
    V3MissedStackKind.saving => 'Put it in',
  };

  String get _secondaryLabel => item.kind == V3MissedStackKind.emi
      ? 'Remind me tonight'
      : 'Skip this month';

  // NO-FRAME: the spoken "Skip <bill> for <Month>" (V3.16a, PROPOSED).
  /// A bill's Skip names the bill and the month (V3.16a).
  String get _secondarySemantic => item.kind == V3MissedStackKind.bill
      ? 'Skip ${item.name} for '
            '${fullSpendMonthName(item.dueDate.month)}'
      : '$_secondaryLabel, ${item.name}';

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final indent = scale < 1.35 ? V3Size.avatarSmall + V3Space.gridGap : 0.0;
    final leading = item.kind == V3MissedStackKind.saving
        ? const V3SavingTickCircle(missed: true)
        : const SizedBox(
            width: V3Size.avatarSmall,
            height: V3Size.avatarSmall,
            child: CustomPaint(painter: V3DashedBurntCirclePainter()),
          );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onOpen,
        child: DecoratedBox(
          decoration: CoveShape.decoration(
            V3Radius.card,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
            shadows: shadows ?? _kTopShadow,
          ),
          child: _clip(
            Padding(
              padding: const EdgeInsets.fromLTRB(
                V3Space.md,
                V3Space.md,
                V3Space.md,
                V3Space.md - _overhang,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    container: true,
                    button: true,
                    label: semanticLabel,
                    onTap: onOpen,
                    customSemanticsActions: onNext == null
                        ? null
                        : <CustomSemanticsAction, VoidCallback>{
                            const CustomSemanticsAction(
                              label: 'Show next missed payment',
                            ): onNext!,
                            // NO-FRAME: PROPOSED copy (V3.12o), Saba to confirm.
                            const CustomSemanticsAction(
                              label: 'Show previous missed payment',
                            ): ?onPrevious,
                          },
                    excludeSemantics: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: V3Space.xxs),
                          child: leading,
                        ),
                        const SizedBox(width: V3Space.gridGap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              V3InlineMonoText(
                                text: _title,
                                proseStyle: V3Text.rowTitle
                                    .copyWith(color: V3Colors.ink)
                                    .withBoldText(boldText),
                                monoStyle: V3Text.monoAmount
                                    .copyWith(color: V3Colors.ink)
                                    .withBoldText(boldText),
                              ),
                              const SizedBox(height: V3Space.xs),
                              V3InlineMonoText(
                                text: _line,
                                proseStyle: V3Text.secondary
                                    .copyWith(color: V3Colors.graphite)
                                    .withBoldText(boldText),
                                monoStyle: V3Text.monoRow
                                    .copyWith(
                                      fontWeight: FontWeight.w400,
                                      color: V3Colors.graphite,
                                    )
                                    .withBoldText(boldText),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: V3Space.gridGap),
                        V3Icon(
                          key: _unkeyed ? null : V3MissedStack.chevronKey,
                          icon: V3IconKey.chevronRight,
                          size: V3Size.chevron,
                          color: V3Colors.mid,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.cardPadding - _overhang),
                  // A bill: Mark as paid and Skip this month (change 21,
                  // V3.16a) on the same line; an EMI: Mark it paid, Skip
                  // this month (V3.16b) and Remind me tonight.
                  Padding(
                    padding: EdgeInsets.only(left: indent),
                    child: Wrap(
                      spacing: V3Space.sm,
                      runSpacing: V3Space.xxs,
                      children: [
                        V3Button.primary(
                          key: _unkeyed ? null : V3MissedStack.primaryButtonKey,
                          label: _primaryLabel,
                          size: V3ButtonSize.small,
                          semanticLabel: '$_primaryLabel, ${item.name}',
                          onPressed: onPrimary,
                        ),
                        if (item.kind == V3MissedStackKind.emi &&
                            onSkipEmi != null)
                          V3Button.secondary(
                            key: _unkeyed
                                ? null
                                : V3MissedStack.skipEmiButtonKey,
                            label: 'Skip this month',
                            size: V3ButtonSize.small,
                            outlined: true,
                            semanticLabel:
                                'Skip ${item.name} for '
                                '${fullSpendMonthName(item.dueDate.month)}',
                            onPressed: onSkipEmi,
                          ),
                        if (onSecondary != null)
                          V3Button.secondary(
                            key: _unkeyed
                                ? null
                                : V3MissedStack.secondaryButtonKey,
                            label: _secondaryLabel,
                            size: V3ButtonSize.small,
                            outlined: true,
                            semanticLabel: _secondarySemantic,
                            onPressed: onSecondary,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _clip(Widget child) => fillHeight ? _GhostWords(child: child) : child;
}
