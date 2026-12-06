import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_money_left_data.dart';

/// Wide Home `Money left` widget (`V3.12p`; Figma `Widget/Money left`
/// 692:12914 in "Cove · Home · Add a widget" 692:12858; prototype `home.js`
/// `homeWidget('moneyLeft')` and style.css `.ml*`).
///
/// - Label row: `wallet` icon + `MONEY LEFT`; right: `11 DAYS TO PAYDAY`
///   (the count in mono) when a salary has a date.
/// - The figure in full (₹2,07,363), the same number as the Add keypad.
/// - Three steps rising to what is left: Expenses (a flat graphite rule),
///   Saved (green rule over green hairlines) and Left (burnt rule over burnt
///   hairlines), each labelled with its share of the income.
/// - Negative: the Spent widget's over-budget rule (V3.12f): a 1.5dp
///   `spendOver` outline drawn inside, the `warning` icon and the label in
///   `overText`, the figure in ink with a true minus.
/// - No income yet: `₹0` and the steps without hairlines or percentages,
///   as the Spent widget shows `₹0` and an empty track with no data.
/// - Tapping opens Money (the page the Spent widget opens).
class V3MoneyLeftWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_money_left_widget',
  );
  static const ValueKey<String> amountKey = ValueKey<String>(
    'v3_money_left_amount',
  );
  static const ValueKey<String> labelKey = ValueKey<String>(
    'v3_money_left_label',
  );
  static const ValueKey<String> paydayKey = ValueKey<String>(
    'v3_money_left_payday',
  );
  static const ValueKey<String> overOutlineKey = ValueKey<String>(
    'v3_money_left_over_outline',
  );

  /// Card height in 692:12914 (`.ml{min-height:177px}`).
  static const double _kMinCardHeight = 177;

  /// Padding in 692:12914: 18 top, 16 sides, 22 bottom (`.ml`).
  static const EdgeInsets _kPadding = EdgeInsets.fromLTRB(
    V3Space.md,
    V3Space.pickerGap,
    V3Space.md,
    V3Space.lg - V3Space.xxs,
  );

  /// Step widths in 692:12914 (184 / 66 / 59 of 322, 4 apart).
  static const int _kExpensesFlex = 184;
  static const int _kSavedFlex = 66;
  static const int _kLeftFlex = 59;

  /// Hairline block heights under the Saved and Left rules (26 and 46).
  static const double _kSavedHairHeight = 26;
  static const double _kLeftHairHeight = 46;

  /// Figure bottom to the Expenses label, so the card is 177 tall at 1x
  /// (692:12914: figure at 41, Expenses label at 131).
  static const double _kFigureToExpenses = 50;

  /// Most of the label row `MONEY LEFT` may take before it scales down.
  static const double _kLabelMaxShare = 0.5;

  /// Rule thickness (`.ml-r{height:2px}`).
  static const double _kRule = 2;

  final V3MoneyLeftWidgetData data;
  final VoidCallback? onTap;

  const V3MoneyLeftWidget({super.key, required this.data, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isOver = data.isNegative;
    final labelColor = isOver ? V3Colors.overText : V3Colors.graphite;
    final payday = data.paydayLine;

    final card = V3WidgetCard(
      key: cardKey,
      variant: V3CardVariant.paper,
      padding: _kPadding,
      semanticLabel: data.semanticLabel,
      onTap: onTap ?? () => openV3Expenses(context),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: _kMinCardHeight - _kPadding.vertical,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    ConstrainedBox(
                      // The label keeps its natural width, at most half the
                      // row; the payday line gets the rest, right-aligned.
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * _kLabelMaxShare,
                      ),
                      child: FittedBox(
                        key: labelKey,
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            V3Icons.of(
                              isOver ? V3IconKey.warning : V3IconKey.wallet,
                              size: V3Size.linkArrow,
                              color: isOver ? V3Colors.overText : V3Colors.ink,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: V3Space.navPadding),
                            Text(
                              'MONEY LEFT',
                              style: V3Text.widgetCaps.copyWith(
                                color: labelColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (payday != null) ...[
                      const SizedBox(width: V3Space.sm),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            key: paydayKey,
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: _paydayText(context, payday),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: V3Space.navPadding),
              _steps(context),
            ],
          ),
        ),
      ),
    );

    if (!isOver) return card;
    // Negative: the Spent widget's over-budget outline, drawn inside.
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

  /// "11 DAYS TO PAYDAY": the count in mono (rule 4), the words in caps.
  Widget _paydayText(BuildContext context, String line) {
    final words = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final match = RegExp(r'^(\d+)(.*)$').firstMatch(line);
    if (match == null) {
      return Text(line.toUpperCase(), style: words, maxLines: 1);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: match.group(1),
            style: V3Text.monoSmall
                .copyWith(color: V3Colors.graphite, fontWeight: FontWeight.w700)
                .resolveBold(context),
          ),
          TextSpan(text: match.group(2)!.toUpperCase(), style: words),
        ],
      ),
      maxLines: 1,
    );
  }

  /// The figure sits in the Expenses column, so Saved and Left rise beside
  /// it as in 692:12914 and the steps never overlap it at any text size.
  Widget _steps(BuildContext context) {
    final shares = data.hasIncome ? data.shares : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          flex: _kExpensesFlex,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: amountKey,
                  amount: data.shownAmount,
                  style: V3Text.monoWidget,
                  color: V3Colors.ink,
                ),
              ),
              const SizedBox(height: _kFigureToExpenses),
              _step(
                context,
                label: 'Expenses',
                share: shares?[0],
                ruleColor: V3Colors.graphite,
              ),
            ],
          ),
        ),
        const SizedBox(width: V3Space.xs),
        Expanded(
          flex: _kSavedFlex,
          child: _step(
            context,
            label: 'Saved',
            share: shares?[1],
            ruleColor: V3Colors.good,
            hairHeight: _kSavedHairHeight,
          ),
        ),
        const SizedBox(width: V3Space.xs),
        Expanded(
          flex: _kLeftFlex,
          child: _step(
            context,
            label: 'Left',
            share: shares?[2],
            ruleColor: V3Colors.burnt,
            hairHeight: _kLeftHairHeight,
          ),
        ),
      ],
    );
  }

  Widget _step(
    BuildContext context, {
    required String label,
    required int? share,
    required Color ruleColor,
    double hairHeight = 0,
  }) {
    final words = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: label, style: words),
                if (share != null) ...[
                  TextSpan(text: ' ', style: words),
                  TextSpan(
                    text: '$share%',
                    style: V3Text.monoSmall
                        .copyWith(
                          color: V3Colors.ink,
                          fontWeight: FontWeight.w400,
                        )
                        .resolveBold(context),
                  ),
                ],
              ],
            ),
            maxLines: 1,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        SizedBox(
          height: _kRule,
          child: ColoredBox(color: ruleColor),
        ),
        if (hairHeight > 0) ...[
          const SizedBox(height: V3Space.xxs),
          SizedBox(
            height: hairHeight,
            child: share == null
                ? null
                : CustomPaint(painter: _HairlinesPainter(color: ruleColor)),
          ),
        ],
      ],
    );
  }
}

/// Vertical hairlines 3.6 apart (`.ml-h`: 0.6px every 3.6px).
class _HairlinesPainter extends CustomPainter {
  static const double _pitch = 3.6;
  static const double _stroke = 0.6;

  final Color color;

  const _HairlinesPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke;
    for (var x = _stroke / 2; x <= size.width; x += _pitch) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_HairlinesPainter oldDelegate) =>
      oldDelegate.color != color;
}
