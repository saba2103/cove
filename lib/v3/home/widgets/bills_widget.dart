import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../bills/v3_bill_sheets.dart';
import '../../commitments/commitment_backfill.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Half-width Home `Bills` widget (`486:11196`, `486:11479`, `486:11727`).
///
/// Covers every state in Figma `486:11196` plus nothing-due and empty-home states:
/// - [V3BillsState.toPay]: `burnt` card (change 46, `Widget/Bills State=To pay`
///   692:12703): white `BILLS` label and receipt, `"₹X left"` white and
///   `"of ₹Y"` at 72%, big due day white and month at 72%, the bill name at
///   72%, and a top-right tap-to-mark-paid tick (white ring at 85%, check at
///   50%; `48×48dp` hit target) wired to [markV3CommitmentPaidWithUndo].
/// - [V3BillsState.paid]: `mist` card, `"All ₹Y paid"`, filled green check.
/// - [V3BillsState.allPaid]: `goodTint` card, `"₹Y paid for <Month>"`,
///   `"All paid!"`, `"Nothing due till <date>"`, and decorative confetti around
///   the green check circle.
/// - [V3BillsState.nothingDue]: `mist` card, `"Bills"`, `"Nothing due in <Month>"`,
///   `"₹0"`, and `"Nothing due till <date>"`.
/// - [V3BillsState.upcoming]: `mist` card, `"Upcoming bills"`, `"From <date>"`,
///   compact total, and `"N BILLS · <FIRST> FIRST"`.
/// - [V3BillsState.empty]: `mist` card, `"Bills"`, `"₹0"`, `"Add your bills"`.
class V3BillsWidget extends ConsumerWidget {
  /// The quiet white on the burnt To pay card ("of ₹1.46L", "Oct", the name):
  /// 72% white, 3.67:1 on burnt (below 4.5:1 for small text; 85% is the
  /// nearest pass at 4.52:1). Kept at the design's 72%, flagged in V3.13f.
  static final Color onBurntQuiet = V3Colors.paper.withValues(alpha: 0.72);

  /// The To pay tick's ring (85% white) and check (50% white).
  static final Color onBurntRing = V3Colors.paper.withValues(alpha: 0.85);
  static final Color onBurntCheck = V3Colors.paper.withValues(alpha: 0.5);

  static const ValueKey<String> cardKey = ValueKey<String>('v3_bills_widget');
  static const ValueKey<String> markPaidButtonKey = ValueKey<String>(
    'v3_bills_mark_paid_button',
  );

  static const double _kCheckCircleDiameter = V3Size.avatarSmall + V3Space.xxs;
  static const double _kInnerMinHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall - V3Space.navPadding;

  final V3BillsWidgetData data;
  final VoidCallback? onTap;
  final VoidCallback? onMarkPaid;

  const V3BillsWidget({
    super.key,
    required this.data,
    this.onTap,
    this.onMarkPaid,
  });

  String _composeSemanticSummary() {
    switch (data.state) {
      case V3BillsState.toPay:
        final leftStr = '₹${formatCoveAmount(data.leftAmount, compact: true)}';
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        final name = data.nextCommitment?.name ?? 'Bill';
        final due = data.dueDate != null
            ? DateFormat('d MMM').format(data.dueDate!)
            : 'soon';
        return 'Bills: $leftStr left of $totStr this month, $name due $due.';
      case V3BillsState.paid:
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        final name = data.nextCommitment?.name ?? 'Bill';
        return 'Bills: All $totStr paid, $name paid.';
      case V3BillsState.allPaid:
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        final mName = data.monthName.isNotEmpty ? ' for ${data.monthName}' : '';
        if (data.dueDate != null) {
          final tillStr = DateFormat('d MMM').format(data.dueDate!);
          return 'Bills: All paid, $totStr paid$mName, nothing due till $tillStr.';
        }
        return 'Bills: All paid, $totStr paid$mName.';
      case V3BillsState.nothingDue:
        final inMonth = data.monthName.isNotEmpty
            ? 'nothing due in ${data.monthName}'
            : 'nothing due this month';
        if (data.dueDate != null) {
          final tillStr = DateFormat('d MMM').format(data.dueDate!);
          return 'Bills: ₹0, $inMonth, nothing due till $tillStr.';
        }
        return 'Bills: ₹0, $inMonth.';
      case V3BillsState.upcoming:
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        final fromStr = data.dueDate != null
            ? DateFormat('d MMM').format(data.dueDate!)
            : 'next month';
        return 'Upcoming bills: $totStr from $fromStr, ${data.upcomingBillCount} ${data.upcomingBillCount == 1 ? 'bill' : 'bills'}.';
      case V3BillsState.empty:
        return 'Bills: ₹0 this month, add your bills.';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAllPaid = data.state == V3BillsState.allPaid;
    final variant = isAllPaid
        ? V3CardVariant.goodTint
        : (data.state == V3BillsState.toPay
              ? V3CardVariant.burnt
              : V3CardVariant.mist);
    final VoidCallback handleOpenBills =
        onTap ??
        () {
          if (data.state == V3BillsState.empty) {
            unawaited(openAddBill(context, kind: CommitmentKind.bill));
            return;
          }
          openV3Bills(context);
        };
    final summary = _composeSemanticSummary();

    final hasMarkPaidAction =
        data.state == V3BillsState.toPay &&
        (onMarkPaid != null || data.nextCommitment != null);

    if (!hasMarkPaidAction) {
      return V3WidgetCard(
        key: cardKey,
        variant: variant,
        semanticLabel: summary,
        onTap: handleOpenBills,
        child: ExcludeSemantics(child: _buildCardBody(context)),
      );
    }

    final nextSub = data.nextCommitment;
    final billLabel = nextSub?.name ?? 'bill';
    void handleMarkPaid() {
      if (onMarkPaid != null) {
        onMarkPaid!();
        return;
      }
      if (nextSub != null) {
        markV3CommitmentPaidWithUndo(context, ref, nextSub);
      }
    }

    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      key: cardKey,
      container: true,
      button: true,
      label: summary,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        CustomSemanticsAction(label: 'Mark $billLabel paid'): handleMarkPaid,
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.card,
                  color: V3Colors.burnt,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ),
          ),
          Material(
            color: V3Colors.burnt,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: handleOpenBills,
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.all(V3Space.cardPadding),
                  child: _buildCardBody(context),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: ExcludeSemantics(
              child: _MarkPaidCheckButton(
                key: markPaidButtonKey,
                onTap: handleMarkPaid,
                ringColor: onBurntRing,
                checkColor: onBurntCheck,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardBody(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _kInnerMinHeight),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (data.state == V3BillsState.paid)
            const Positioned(
              top: -V3Space.xs,
              right: 0,
              child: _FilledPaidCheckCircle(showConfetti: false),
            ),
          if (data.state == V3BillsState.allPaid)
            const Positioned(
              top: -V3Space.xs,
              right: 0,
              child: _FilledPaidCheckCircle(showConfetti: true),
            ),
          if (data.state == V3BillsState.upcoming)
            Positioned(
              top: 0,
              right: 0,
              child: V3Icons.of(
                V3IconKey.doc,
                size: V3Size.chevron,
                color: V3Colors.burnt,
                excludeFromSemantics: true,
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildTopSection(boldText: boldText),
              const SizedBox(height: V3Space.sm),
              _buildMiddleSection(boldText: boldText),
              const SizedBox(height: V3Space.sm),
              _buildBottomSection(boldText: boldText),
            ],
          ),
        ],
      ),
    );
  }

  bool get _isToPay => data.state == V3BillsState.toPay;

  Widget _buildTopSection({required bool boldText}) {
    final reserveRight =
        data.state == V3BillsState.empty ||
            data.state == V3BillsState.nothingDue
        ? 0.0
        : _kCheckCircleDiameter + V3Space.sm;

    final title = data.state == V3BillsState.upcoming
        ? 'Upcoming bills'
        : 'Bills';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(right: reserveRight),
          child: V3WidgetCapsLabel(
            title: title,
            icon: V3IconKey.receipt,
            color: _isToPay ? V3Colors.paper : null,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        _buildSubtitleLine(boldText: boldText),
      ],
    );
  }

  Widget _buildSubtitleLine({required bool boldText}) {
    switch (data.state) {
      case V3BillsState.toPay:
        final leftStr = '₹${formatCoveAmount(data.leftAmount, compact: true)}';
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: leftStr,
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.paper)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' left ',
                style: V3Text.small
                    .copyWith(color: V3Colors.paper)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: 'of ',
                style: V3Text.small
                    .copyWith(color: onBurntQuiet)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: totStr,
                style: V3Text.monoSmall
                    .copyWith(color: onBurntQuiet)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.paid:
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'All ',
                style: V3Text.small
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: totStr,
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' paid',
                style: V3Text.small
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.allPaid:
        final totStr =
            '₹${formatCoveAmount(data.totalMonthAmount, compact: true)}';
        final suffix = data.monthName.isNotEmpty
            ? ' paid for ${data.monthName}'
            : ' paid';
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: totStr,
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: suffix,
                style: V3Text.small
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.nothingDue:
        final text = data.monthName.isNotEmpty
            ? 'Nothing due in ${data.monthName}'
            : 'Nothing due this month';
        return Text(
          text,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        );
      case V3BillsState.upcoming:
        final date = data.dueDate;
        if (date == null) {
          return Text(
            'Next month',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          );
        }
        final weekday = DateFormat('EEE').format(date);
        final mon = DateFormat('MMM').format(date);
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'From $weekday, ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: '${date.day}',
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $mon',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.empty:
        return const SizedBox.shrink();
    }
  }

  Widget _buildMiddleSection({required bool boldText}) {
    switch (data.state) {
      case V3BillsState.toPay:
      case V3BillsState.paid:
        final date = data.dueDate;
        final dayText = date != null ? '${date.day}' : '1';
        final monText = date != null
            ? ' ${DateFormat('MMM').format(date)}'
            : '';
        return V3MonoFloorBox(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: dayText,
                  style: V3Text.monoBig
                      .copyWith(color: _isToPay ? V3Colors.paper : V3Colors.ink)
                      .withBoldText(boldText),
                ),
                TextSpan(
                  text: monText,
                  style: V3Text.small
                      .copyWith(
                        fontWeight: FontWeight.w600,
                        color: _isToPay ? onBurntQuiet : V3Colors.graphite,
                      )
                      .withBoldText(boldText),
                ),
              ],
            ),
          ),
        );
      case V3BillsState.allPaid:
        return V3MonoFloorBox(
          child: Text(
            'All paid!',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        );
      case V3BillsState.upcoming:
        return V3MonoFloorBox.figureOnly(
          child: CoveAmount(
            amount: data.totalMonthAmount,
            compact: true,
            style: V3Text.monoHero,
            color: V3Colors.ink,
          ),
        );
      case V3BillsState.nothingDue:
      case V3BillsState.empty:
        return CoveAmount(
          amount: 0,
          compact: true,
          style: V3Text.monoWidget,
          color: V3Colors.ink,
        );
    }
  }

  Widget _buildBottomSection({required bool boldText}) {
    switch (data.state) {
      case V3BillsState.toPay:
      case V3BillsState.paid:
        final name = (data.nextCommitment?.name ?? '').toUpperCase();
        return Text(
          name,
          style: V3Text.tinyCaps.copyWith(
            color: _isToPay ? onBurntQuiet : V3Colors.midText,
          ),
        );
      case V3BillsState.allPaid:
        final date = data.dueDate;
        if (date == null) {
          return const SizedBox.shrink();
        }
        final mon = DateFormat('MMM').format(date);
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Nothing due till ',
                style: V3Text.small
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: '${date.day}',
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $mon',
                style: V3Text.small
                    .copyWith(color: V3Colors.goodText)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.nothingDue:
        final date = data.dueDate;
        if (date == null) {
          return const SizedBox.shrink();
        }
        final mon = DateFormat('MMM').format(date);
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Nothing due till ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: '${date.day}',
                style: V3Text.monoSmall
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $mon',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.upcoming:
        final first = (data.firstUpcomingBillName ?? 'RENT').toUpperCase();
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${data.upcomingBillCount}',
                style: V3Text.monoCaps
                    .copyWith(color: V3Colors.midText)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: data.upcomingBillCount == 1
                    ? ' BILL · $first FIRST'
                    : ' BILLS · $first FIRST',
                style: V3Text.tinyCaps
                    .copyWith(color: V3Colors.midText)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      case V3BillsState.empty:
        return Text(
          'Add your bills',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        );
    }
  }
}

class _MarkPaidCheckButton extends StatelessWidget {
  final VoidCallback onTap;
  final Color ringColor;
  final Color checkColor;

  const _MarkPaidCheckButton({
    super.key,
    required this.onTap,
    required this.ringColor,
    required this.checkColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: V3Size.minTapTarget,
          height: V3Size.minTapTarget,
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(
                top: V3Space.sheetTopPadding,
                right: V3Space.cardPadding,
              ),
              child: Container(
                width: V3BillsWidget._kCheckCircleDiameter,
                height: V3BillsWidget._kCheckCircleDiameter,
                decoration: ShapeDecoration(
                  shape: CircleBorder(
                    side: BorderSide(
                      color: ringColor,
                      width: V3Size.iconStroke,
                    ),
                  ),
                ),
                alignment: Alignment.center,
                // The tick's stroke matches the ring's (V3.21w).
                child: V3Icons.of(
                  V3IconKey.tick,
                  size: V3Size.linkArrow,
                  color: checkColor,
                  excludeFromSemantics: true,
                  strokeWidth: V3Size.iconStroke,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilledPaidCheckCircle extends StatelessWidget {
  final bool showConfetti;

  const _FilledPaidCheckCircle({required this.showConfetti});

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: V3BillsWidget._kCheckCircleDiameter,
      height: V3BillsWidget._kCheckCircleDiameter,
      decoration: const ShapeDecoration(
        color: V3Colors.good,
        shape: CircleBorder(),
      ),
      alignment: Alignment.center,
      // Same tick stroke as the To pay ring (V3.21w).
      child: V3Icons.of(
        V3IconKey.tick,
        size: V3Size.linkArrow,
        color: V3Colors.paper,
        excludeFromSemantics: true,
        strokeWidth: V3Size.iconStroke,
      ),
    );

    if (!showConfetti) return circle;

    return SizedBox(
      width: V3BillsWidget._kCheckCircleDiameter,
      height: V3BillsWidget._kCheckCircleDiameter,
      child: CustomPaint(
        painter: const _ConfettiSpecksPainter(),
        child: circle,
      ),
    );
  }
}

class _ConfettiSpecksPainter extends CustomPainter {
  const _ConfettiSpecksPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const specs = <(double, double, double, Color)>[
      (-6.0, 14.0, 30.0, V3Colors.burnt),
      (4.0, -3.0, -20.0, V3Colors.good),
      (15.0, -4.0, 50.0, V3Colors.mid),
      (30.0, 6.0, -40.0, V3Colors.burnt),
      (-12.0, 26.0, 70.0, V3Colors.good),
      (31.0, 24.0, 15.0, V3Colors.mid),
    ];

    for (final (dx, dy, deg, col) in specs) {
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(deg * math.pi / 180.0);
      final paint = Paint()
        ..color = col
        ..style = PaintingStyle.fill;
      final rect = const Rect.fromLTWH(
        -V3Size.iconStroke,
        -V3Size.candleWidth / 2,
        V3Size.ringStroke,
        V3Size.candleWidth,
      );
      canvas.drawPath(
        smoothCornerPath(
          rect,
          radius: V3Radius.growthBar,
          smoothing: V3Radius.smoothing,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiSpecksPainter oldDelegate) => false;
}
