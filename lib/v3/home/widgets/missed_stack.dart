import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../bills/v3_bills_page.dart';
import '../../loans/v3_loan_page.dart';
import '../../savings/v3_did_you_put_it_in_sheet.dart';
import '../../savings/v3_goal_page.dart';
import '../../savings/v3_savings_page.dart';
import '../../savings/v3_savings_page_sections.dart' show V3SavingTickCircle;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_missed_stack_data.dart';
import 'missed_payment_card.dart' show V3DashedBurntCirclePainter;

/// Home's missed payments as a stack (`V3.12k`, change 19, `692:12931`).
///
/// - One card on top; each other missed payment peeks out under it: the
///   first [kPeek1] down at 95% width, the next [kPeek2] down at 90% width
///   and 70% opacity. Three layers at most.
/// - Tap the peeking edge (hit area [kPeekZoneHit] tall) to bring the next
///   card up: the top drops and fades in [kDropDuration], the next rises in
///   [kRiseDuration]. Reduce Motion: a [kReducedFade] cross-fade.
/// - Tap the card to open the payment where it lives (Bills scrolled to the
///   bill, the loan, the goal). Each action clears its card; the next rises.
/// - The Bills, Loans and Savings pages keep their own single missed cards.
// NO-FRAME: missed stack of 2, and of 4 or more (only the stack of 3 has a
// frame, 692:12931); built from the same geometry, three layers at most.
class V3MissedStack extends ConsumerStatefulWidget {
  static const ValueKey<String> stackKey = ValueKey<String>('v3_missed_stack');
  static const ValueKey<String> topCardKey =
      ValueKey<String>('v3_missed_stack_top');
  static const ValueKey<String> peek1Key =
      ValueKey<String>('v3_missed_stack_peek_1');
  static const ValueKey<String> peek2Key =
      ValueKey<String>('v3_missed_stack_peek_2');
  static const ValueKey<String> peekHitKey =
      ValueKey<String>('v3_missed_stack_peek_hit');
  static const ValueKey<String> chevronKey =
      ValueKey<String>('v3_missed_stack_chevron');
  static const ValueKey<String> primaryButtonKey =
      ValueKey<String>('v3_missed_stack_primary');
  static const ValueKey<String> secondaryButtonKey =
      ValueKey<String>('v3_missed_stack_secondary');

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

  static const Duration kDropDuration = Duration(milliseconds: 160);
  static const Duration kRiseDuration = Duration(milliseconds: 260);
  static const Duration kReducedFade = Duration(milliseconds: 150);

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
    final position = count > 1 ? 'Missed payment ${index + 1} of $count' : 'Missed payment';
    return '$position, $what, ₹${formatCoveAmount(item.amount)}';
  }

  @override
  ConsumerState<V3MissedStack> createState() => _V3MissedStackState();
}

class _V3MissedStackState extends ConsumerState<V3MissedStack>
    with TickerProviderStateMixin {
  late final AnimationController _drop;
  late final AnimationController _rise;

  String? _topId;
  int _topIndex = 0;

  @override
  void initState() {
    super.initState();
    _drop = AnimationController(
      vsync: this,
      duration: V3MissedStack.kDropDuration,
    );
    _rise = AnimationController(
      vsync: this,
      duration: V3MissedStack.kRiseDuration,
      value: 1.0,
    );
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
      return;
    }
    // The top card cleared (paid, put in, skipped): the next one rises.
    _topIndex = _topIndex.clamp(0, items.length - 1);
    _topId = items[_topIndex].id;
    if (!_reduceMotion) _rise.forward(from: 0.0);
  }

  @override
  void dispose() {
    _drop.dispose();
    _rise.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  bool get _animating => _drop.isAnimating || _rise.isAnimating;

  Future<void> _showNext() async {
    final items = widget.items;
    if (items.length < 2 || _animating) return;
    void advance() {
      setState(() {
        _topIndex = (_topIndex + 1) % items.length;
        _topId = items[_topIndex].id;
      });
    }

    if (_reduceMotion) {
      advance();
      return;
    }
    await _drop.forward(from: 0.0);
    if (!mounted) return;
    advance();
    _drop.value = 0.0;
    unawaited(_rise.forward(from: 0.0));
  }

  int get _safeIndex {
    final at = widget.items.indexWhere((i) => i.id == _topId);
    return at >= 0 ? at : _topIndex.clamp(0, widget.items.length - 1);
  }

  void _open(V3MissedStackItem item) {
    if (widget.onOpen != null) {
      widget.onOpen!(item);
      return;
    }
    switch (item.kind) {
      case V3MissedStackKind.bill:
        unawaited(
          V3BillsPage.push(
            context,
            hasBottomNav: false,
            focusSubscriptionId: item.subscription!.id,
          ),
        );
      case V3MissedStackKind.emi:
        unawaited(
          V3LoanPage.push(
            context,
            subscriptionId: item.subscription!.id,
            fallbackSubscription: item.subscription,
            hasBottomNav: false,
          ),
        );
      case V3MissedStackKind.saving:
        final goalId = item.saving!.goalId;
        unawaited(
          goalId == null
              ? V3SavingsPage.push(context, hasBottomNav: false)
              : V3GoalPage.push(context, goalId: goalId, hasBottomNav: false),
        );
    }
  }

  int get _otherCommitments => widget.items
      .where((i) => i.kind != V3MissedStackKind.saving)
      .length - 1;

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

  void _secondary(V3MissedStackItem item) {
    if (widget.onSecondary != null) {
      widget.onSecondary!(item);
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

  Widget _animatedTop(Widget card) {
    if (_reduceMotion) {
      return AnimatedSwitcher(
        duration: V3MissedStack.kReducedFade,
        child: card,
      );
    }
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_drop, _rise]),
      child: card,
      builder: (context, child) {
        final double dy;
        final double scale;
        final double opacity;
        if (_drop.value > 0.0) {
          final t = Curves.easeIn.transform(_drop.value);
          dy = 10.0 * t;
          scale = 1.0 - 0.03 * t;
          opacity = 1.0 - t;
        } else if (_rise.value < 1.0) {
          final u = V3Motion.flowOut.transform(_rise.value);
          dy = 8.0 * (1.0 - u);
          scale = 0.96 + 0.04 * u;
          opacity = 0.4 + 0.6 * u;
        } else {
          // At rest: no layer at all (an Opacity(1) wrapper shifts goldens).
          return child!;
        }
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0.0, dy),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
    );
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

    final top = _MissedStackCard(
      key: ValueKey<String>('v3_missed_stack_card_${item.id}'),
      item: item,
      semanticLabel: V3MissedStack.semanticLabelFor(
        item,
        index: index,
        count: n,
      ),
      onOpen: () => _open(item),
      onNext: n > 1 ? () => unawaited(_showNext()) : null,
      onPrimary: () => _primary(item),
      onSecondary: item.kind == V3MissedStackKind.bill
          ? null
          : () => _secondary(item),
    );

    return LayoutBuilder(
      key: V3MissedStack.stackKey,
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        Widget behind(double down, double widthFactor, Key key) => Positioned(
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
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (layers >= 3)
              behind(
                V3MissedStack.kPeek2,
                V3MissedStack.kPeek2WidthFactor,
                V3MissedStack.peek2Key,
              ),
            if (layers >= 2)
              behind(
                V3MissedStack.kPeek1,
                V3MissedStack.kPeek1WidthFactor,
                V3MissedStack.peek1Key,
              ),
            if (layers >= 2)
              Positioned(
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
                    onTap: () => unawaited(_showNext()),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.only(bottom: under),
              child: KeyedSubtree(
                key: V3MissedStack.topCardKey,
                child: _animatedTop(top),
              ),
            ),
          ],
        );
      },
    );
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
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;

  const _MissedStackCard({
    super.key,
    required this.item,
    required this.semanticLabel,
    required this.onOpen,
    required this.onNext,
    required this.onPrimary,
    required this.onSecondary,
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

  String get _secondaryLabel => item.kind == V3MissedStackKind.saving
      ? 'Skip this month'
      : 'Remind me tonight';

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
            shadows: _kTopShadow,
          ),
          child: Padding(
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
                      const V3Icon(
                        key: V3MissedStack.chevronKey,
                        icon: V3IconKey.chevronRight,
                        size: V3Size.chevron,
                        color: V3Colors.mid,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: V3Space.cardPadding - _overhang),
                // A bill shows Mark as paid only for now; Skip this month
                // (change 21, Phase 16) slots in beside it on the same line.
                Padding(
                  padding: EdgeInsets.only(left: indent),
                  child: Wrap(
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xxs,
                    children: [
                      V3Button.primary(
                        key: V3MissedStack.primaryButtonKey,
                        label: _primaryLabel,
                        size: V3ButtonSize.small,
                        semanticLabel: '$_primaryLabel, ${item.name}',
                        onPressed: onPrimary,
                      ),
                      if (onSecondary != null)
                        V3Button.secondary(
                          key: V3MissedStack.secondaryButtonKey,
                          label: _secondaryLabel,
                          size: V3ButtonSize.small,
                          outlined: true,
                          semanticLabel: '$_secondaryLabel, ${item.name}',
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
    );
  }
}
