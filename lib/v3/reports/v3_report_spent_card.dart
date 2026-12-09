import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../spends/v3_spends_page.dart' show V3SpentStatCell;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'report_maths.dart' show ReportHeader;

/// The month report's Spent card (`V3.16i`; change log 69 §3; Figma
/// `692:17722` "Card · Spent in October (over budget)" and `692:18133`
/// "Card · Spent in September"; `wave10.js` `reportSpentCard`).
///
/// The same white card as Spends: the caps title "Spent in October" with
/// "₹2,340 over" or "of ₹50,000" on the right, the total over "/₹50,000",
/// "Day-to-day spends. Bills and EMIs not included.", a hairline block 56 high
/// (mid lines up to the budget, then 1.5 over-budget lines past it, or `line`
/// for what was left), and three stats: Over by or Left, A day, and the change
/// from the month before. Over budget the card gets the 1.5 outline and the
/// warning, as the Spent widget does (change log 01).
class V3ReportSpentCard extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_report_spent_card');
  static const ValueKey<String> rightLabelKey =
      ValueKey<String>('v3_report_spent_card_right');
  static const ValueKey<String> blockKey =
      ValueKey<String>('v3_report_spent_card_block');
  static const ValueKey<String> overOutlineKey =
      ValueKey<String>('v3_report_spent_card_over');

  /// Height of the hairline block (`wave10.js`: `H = 56`).
  static const double blockHeight = 56;

  final ReportHeader header;
  final Key? heroAmountKey;

  const V3ReportSpentCard({
    super.key,
    required this.header,
    this.heroAmountKey,
  });

  /// "A day": the month's spend over its days.
  double get perDay =>
      header.daysInMonth > 0 ? header.spent / header.daysInMonth : 0.0;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isOver = header.hasBudget && header.isOverBudget;
    final titleColor = isOver ? V3Colors.overText : V3Colors.graphite;

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isOver) ...[
          V3Icons.of(
            V3IconKey.warning,
            size: V3Size.linkArrow,
            color: V3Colors.overText,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.xs),
        ],
        Flexible(
          child: Text(
            'SPENT IN ${header.monthName.toUpperCase()}',
            style: V3Text.tinyCaps.copyWith(color: titleColor),
          ),
        ),
      ],
    );

    final Widget? right = !header.hasBudget
        ? null
        : V3InlineMonoText(
            key: rightLabelKey,
            text: isOver
                ? '₹${formatCoveAmount(header.overBudgetBy)} over'
                : 'of ₹${formatCoveAmount(header.budget!)}',
            proseStyle: V3Text.small.copyWith(color: titleColor),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: titleColor,
            ),
          );

    final topRow = right == null
        ? title
        : textScale > 1.35
            ? Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [title, right],
              )
            : Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: V3Space.sm),
                  right,
                ],
              );

    final heroSpent = CoveAmount(
      key: heroAmountKey,
      amount: header.spent,
      compact: false,
      style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
      color: V3Colors.ink,
    );
    final Widget? slash = header.hasBudget
        ? Text(
            '/₹${formatCoveAmount(header.budget!)}',
            style: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          )
        : null;
    final Widget hero;
    if (slash == null) {
      hero = V3MonoFloorBox.figureOnly(child: heroSpent);
    } else if (textScale > 1.35) {
      hero = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3MonoFloorBox.figureOnly(child: heroSpent),
          const SizedBox(height: V3Space.xxs),
          slash,
        ],
      );
    } else {
      hero = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            heroSpent,
            const SizedBox(width: V3Space.navPadding),
            slash,
          ],
        ),
      );
    }

    final stats = <Widget>[
      if (header.hasBudget)
        isOver
            ? V3SpentStatCell(
                label: 'Over by',
                amount: header.overBudgetBy,
                amountColor: V3Colors.burnt,
              )
            : V3SpentStatCell(
                label: 'Left',
                amount: header.underBudgetBy,
                amountColor: V3Colors.goodText,
              ),
      V3SpentStatCell(label: 'A day', amount: perDay),
      if (header.hasPreviousMonth &&
          header.differenceFromPreviousMonth != null &&
          header.previousMonthName != null)
        V3SpentStatCell(
          label: 'vs ${header.previousMonthName!.substring(0, 3)}',
          amount: header.differenceFromPreviousMonth!.abs(),
          sign: header.differenceFromPreviousMonth! > 0
              ? '+'
              : header.differenceFromPreviousMonth! < 0
                  ? '−'
                  : null,
        ),
    ];
    final statsRow = textScale > 1.35
        ? Wrap(
            spacing: V3Space.lg,
            runSpacing: V3Space.sm,
            children: stats,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in stats) Expanded(child: s),
            ],
          );

    final card = DecoratedBox(
      key: cardKey,
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            topRow,
            const SizedBox(height: V3Space.sm),
            hero,
            const SizedBox(height: V3Space.xs),
            Text(
              'Day-to-day spends. Bills and EMIs not included.',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
            if (header.hasBudget) ...[
              const SizedBox(height: V3Space.md),
              SizedBox(
                key: blockKey,
                height: blockHeight,
                width: double.infinity,
                child: CustomPaint(
                  painter: _SpentBlockPainter(
                    spent: header.spent,
                    budget: header.budget!,
                  ),
                ),
              ),
            ],
            const SizedBox(height: V3Space.md),
            statsRow,
          ],
        ),
      ),
    );

    if (!isOver) return card;
    return DecoratedBox(
      key: overOutlineKey,
      position: DecorationPosition.foreground,
      decoration: CoveShape.decoration(
        V3Radius.card,
        side: const BorderSide(
          color: V3Colors.spendOver,
          width: V3Size.iconStroke,
        ),
        smoothing: V3Radius.smoothing,
      ),
      child: card,
    );
  }
}

/// Hairlines every 4 across the width (`wave10.js`): mid up to the spent share
/// (or the budget when over), then `line` for what was left, or 1.5 over-budget
/// lines past the budget.
class _SpentBlockPainter extends CustomPainter {
  static const double pitch = 4;

  /// Lines past the budget (never text).
  static const Color lineColorOver = V3Colors.spendOver;

  final double spent;
  final double budget;

  const _SpentBlockPainter({required this.spent, required this.budget});

  List<Color> colorsFor(int n, double width) {
    final cap = spent > budget ? spent : budget;
    if (cap <= 0) return List<Color>.filled(n, V3Colors.line);
    final share = spent / cap;
    final budShare = budget / cap;
    final over = spent > budget;
    return [
      for (var i = 0; i < n; i++)
        () {
          final f = (i * pitch + 0.5) / width;
          if (over) return f <= budShare ? V3Colors.midMark : lineColorOver;
          return f <= share ? V3Colors.midMark : V3Colors.line;
        }(),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final n = (size.width / pitch).floor() + 1;
    final colors = colorsFor(n, size.width);
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final x = i * pitch + 0.5;
      if (x > size.width) break;
      paint
        ..color = colors[i]
        ..strokeWidth = colors[i] == lineColorOver
            ? V3Size.iconStroke
            : V3Size.hairline;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpentBlockPainter old) =>
      old.spent != spent || old.budget != budget;
}

/// Exposed for tests: the colours of the block's lines at [width].
List<Color> reportSpentBlockColors({
  required double spent,
  required double budget,
  required double width,
}) {
  final p = _SpentBlockPainter(spent: spent, budget: budget);
  return p.colorsFor((width / _SpentBlockPainter.pitch).floor() + 1, width);
}
