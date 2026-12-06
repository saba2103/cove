import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../commitments/commitment_backfill.dart' show formatCommitmentDateKey;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Pinned Home state card for slipped payments/EMIs (`486:11689`, `V3.1b` rule 1).
///
/// - White `paper` `r14` squircle card pinned above `V3HomeGrid` whenever at
///   least one active commitment's due date has passed without being marked paid.
/// - Leading `24×24dp` circle with a `1.5dp` dashed `V3Colors.burnt` border.
/// - Title: `"Missed ₹<amount> for <name>"` (with `" · +<n> more"` when several
///   payments have slipped, ordered oldest due date first).
/// - Subtitle: `"Due <weekday> <day> <month>. Pay it today, then mark it paid."`
/// - Actions: `"Mark it paid"` (primary burnt pill, wired to
///   [markV3CommitmentPaidWithUndo]) and `"Remind me tonight"` (outlined
///   secondary pill, scheduling one calm `21:00` (`9:00 PM`) local reminder via
///   [remindV3MissedPaymentTonight]).
class V3MissedPaymentCard extends ConsumerWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_missed_payment_card');
  static const ValueKey<String> dashedCircleKey =
      ValueKey<String>('v3_missed_payment_dashed_circle');
  static const ValueKey<String> markPaidButtonKey =
      ValueKey<String>('v3_missed_payment_mark_paid_button');
  static const ValueKey<String> remindTonightButtonKey =
      ValueKey<String>('v3_missed_payment_remind_tonight_button');

  /// Minimum inner card width at `< 1.35x` text scale for left-indenting the
  /// button row beneath the text column (`24dp` circle + `12dp` gap = `36dp`).
  static const double _kIndentWidthFloor =
      V3Size.contentDesignWidth - V3Space.xl - V3Space.pageMargin;

  /// Visual top/bottom overhang of [V3ButtonSize.small] (`(48 - 36) / 2 = 6dp`).
  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3MissedPaymentCardData data;
  final VoidCallback? onMarkPaid;
  final VoidCallback? onRemindTonight;

  const V3MissedPaymentCard({
    super.key,
    required this.data,
    this.onMarkPaid,
    this.onRemindTonight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = data.oldestCommitment;
    final amountStr = '₹${formatCoveAmount(item.amount)}';
    final due = data.dueDate;
    final weekday = DateFormat('EEE').format(due);
    final monthShort = DateFormat('MMM').format(due);
    final extra = data.additionalCount;
    final boldText = MediaQuery.boldTextOf(context);
    final summaryLabel = extra > 0
        ? 'Missed $amountStr for ${item.name}, plus $extra more. Due $weekday ${due.day} $monthShort. Pay it today, then mark it paid.'
        : 'Missed $amountStr for ${item.name}. Due $weekday ${due.day} $monthShort. Pay it today, then mark it paid.';

    void handleMarkPaid() {
      if (onMarkPaid != null) {
        onMarkPaid!();
        return;
      }
      markV3CommitmentPaidWithUndo(
        context,
        ref,
        item,
        dueOn: formatCommitmentDateKey(due),
        additionalCount: extra,
      );
    }

    void handleRemindTonight() {
      if (onRemindTonight != null) {
        onRemindTonight!();
        return;
      }
      remindV3MissedPaymentTonight(
        context,
        ref,
        item,
        additionalCount: extra,
      );
    }

    return Semantics(
      key: cardKey,
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.md,
            V3Space.md,
            V3Space.md,
            V3Space.md - _kSmallButtonOverhang,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final indentButtons = constraints.maxWidth >= _kIndentWidthFloor &&
                  textScale < 1.35;
              final actionLeftPadding = indentButtons
                  ? V3Size.avatarSmall + V3Space.gridGap
                  : 0.0;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    container: true,
                    label: summaryLabel,
                    excludeSemantics: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: V3Space.xxs),
                          child: SizedBox(
                            key: dashedCircleKey,
                            width: V3Size.avatarSmall,
                            height: V3Size.avatarSmall,
                            child: CustomPaint(
                              painter: V3DashedBurntCirclePainter(),
                            ),
                          ),
                        ),
                        const SizedBox(width: V3Space.gridGap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Missed ',
                                      style: V3Text.rowTitle
                                          .copyWith(color: V3Colors.ink)
                                          .withBoldText(boldText),
                                    ),
                                    TextSpan(
                                      text: amountStr,
                                      style: V3Text.monoAmount
                                          .copyWith(color: V3Colors.ink)
                                          .withBoldText(boldText),
                                    ),
                                    TextSpan(
                                      text: ' for ${item.name}',
                                      style: V3Text.rowTitle
                                          .copyWith(color: V3Colors.ink)
                                          .withBoldText(boldText),
                                    ),
                                    if (extra > 0) ...[
                                      TextSpan(
                                        text: ' · +',
                                        style: V3Text.rowTitle
                                            .copyWith(color: V3Colors.graphite)
                                            .withBoldText(boldText),
                                      ),
                                      TextSpan(
                                        text: '$extra',
                                        style: V3Text.monoAmount
                                            .copyWith(color: V3Colors.graphite)
                                            .withBoldText(boldText),
                                      ),
                                      TextSpan(
                                        text: ' more',
                                        style: V3Text.rowTitle
                                            .copyWith(color: V3Colors.graphite)
                                            .withBoldText(boldText),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: V3Space.xs),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Due $weekday ',
                                      style: V3Text.secondary
                                          .copyWith(color: V3Colors.graphite)
                                          .withBoldText(boldText),
                                    ),
                                    TextSpan(
                                      text: '${due.day}',
                                      style: V3Text.monoRow
                                          .copyWith(
                                            fontWeight: FontWeight.w400,
                                            color: V3Colors.graphite,
                                          )
                                          .withBoldText(boldText),
                                    ),
                                    TextSpan(
                                      text:
                                          ' $monthShort. Pay it today, then mark it paid.',
                                      style: V3Text.secondary
                                          .copyWith(color: V3Colors.graphite)
                                          .withBoldText(boldText),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(
                    height: V3Space.cardPadding - _kSmallButtonOverhang,
                  ),
                  Padding(
                    padding: EdgeInsets.only(left: actionLeftPadding),
                    child: Wrap(
                      spacing: V3Space.sm,
                      runSpacing: V3Space.xxs,
                      children: [
                        V3Button.primary(
                          key: markPaidButtonKey,
                          label: 'Mark it paid',
                          size: V3ButtonSize.small,
                          semanticLabel: 'Mark ${item.name} paid',
                          onPressed: handleMarkPaid,
                        ),
                        V3Button.secondary(
                          key: remindTonightButtonKey,
                          label: 'Remind me tonight',
                          size: V3ButtonSize.small,
                          outlined: true,
                          semanticLabel: 'Remind me tonight about ${item.name}',
                          onPressed: handleRemindTonight,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class V3DashedBurntCirclePainter extends CustomPainter {
  const V3DashedBurntCirclePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    if (shortest <= 0) return;

    const strokeW = V3Size.iconStroke;
    final radius = (shortest - strokeW) / 2.0;
    if (radius <= 0) return;

    final rect = Rect.fromCircle(
      center: Offset(size.width / 2.0, size.height / 2.0),
      radius: radius,
    );

    final paint = Paint()
      ..color = V3Colors.burnt
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashCount = 12;
    const stepAngle = (2.0 * math.pi) / dashCount;
    const dashSweep = stepAngle * 0.48;

    for (var i = 0; i < dashCount; i++) {
      final startAngle = -math.pi / 2.0 + i * stepAngle;
      canvas.drawArc(rect, startAngle, dashSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant V3DashedBurntCirclePainter oldDelegate) => false;
}
