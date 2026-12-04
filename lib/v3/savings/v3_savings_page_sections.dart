import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../charts/v3_growth_bars.dart';
import '../charts/v3_tick_bar.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../spends/spend_maths.dart' show fullSpendMonthName;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart' show V3DayOnePicture;
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'v3_savings_page.dart';

// =============================================================================
// Small shared pieces
// =============================================================================

String _short(double rupees) => '₹${formatCoveAmount(rupees, compact: true)}';
String _full(double rupees) => '₹${formatCoveAmount(rupees, compact: false)}';

/// Worth figures can carry paise (rate-based kinds compound daily); the page
/// shows whole rupees.
int _wholeRupeePaise(int paise) => (paise / 100).round() * 100;
double _wholeRupees(int paise) => (paise / 100).roundToDouble();

String _growthLine(int grownPaise, int putInPaise, {bool verb = false}) =>
    formatHoldingGrowthLine(
      grownPaise: _wholeRupeePaise(grownPaise),
      putInPaise: putInPaise,
      includeVerb: verb,
    );

/// Right-hand Urbanist meta on a section header ("Sized for you", "Newest
/// first"); digits inside stay mono (Rule 4).
class V3SectionMeta extends StatelessWidget {
  final String text;
  const V3SectionMeta(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return V3InlineMonoText(
      text: text,
      textAlign: TextAlign.right,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
  }
}

TextStyle get _capsStyle => V3Text.widgetCaps.copyWith(color: V3Colors.graphite);

TextStyle get _monoTick => V3Text.monoSmall.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );

Widget _metaLine(String text, {Color color = V3Colors.graphite}) {
  return V3InlineMonoText(
    text: text,
    proseStyle: V3Text.small.copyWith(color: color),
    monoStyle: V3Text.monoSmall.copyWith(
      fontWeight: FontWeight.w400,
      color: color,
    ),
  );
}

/// `6dp` bar (line track, coloured fill) with an optional `2×14dp` burnt mark
/// (`486:24102` and `486:24120`).
class _V3ThinBar extends StatelessWidget {
  final double fill;
  final double? markFraction;

  const _V3ThinBar({
    super.key,
    required this.fill,
    this.markFraction,
  });

  @override
  Widget build(BuildContext context) {
    const barHeight = V3Space.navPadding;
    const markHeight = V3Size.linkArrow;
    return ExcludeSemantics(
      child: SizedBox(
        height: markHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final clamped = fill.clamp(0.0, 1.0);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: (markHeight - barHeight) / 2,
                  height: barHeight,
                  child: DecoratedBox(
                    decoration: CoveShape.decoration(
                      barHeight / 2,
                      color: V3Colors.line,
                      smoothing: V3Radius.smoothing,
                    ),
                  ),
                ),
                if (clamped > 0)
                  Positioned(
                    left: 0,
                    top: (markHeight - barHeight) / 2,
                    height: barHeight,
                    width: math.max(barHeight, w * clamped),
                    child: DecoratedBox(
                      decoration: CoveShape.decoration(
                        barHeight / 2,
                        color: V3Colors.good,
                        smoothing: V3Radius.smoothing,
                      ),
                    ),
                  ),
                if (markFraction != null)
                  Positioned(
                    left: (w * markFraction!.clamp(0.0, 1.0)) -
                        V3Size.avatarRing / 2,
                    top: 0,
                    width: V3Size.avatarRing,
                    height: markHeight,
                    child: const ColoredBox(color: V3Colors.burnt),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A row of mono tick labels placed under a [_V3ThinBar] (left, optional
/// middle at a fraction, right).
class _V3BarLabels extends StatelessWidget {
  final String left;
  final String? middle;
  final double? middleFraction;
  final String right;

  const _V3BarLabels({
    required this.left,
    this.middle,
    this.middleFraction,
    required this.right,
  });

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    if (middle == null || scale > 1.35) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: V3Space.sm,
        children: [
          Text(left, style: _monoTick),
          if (middle != null) Text(middle!, style: _monoTick),
          Text(right, style: _monoTick),
        ],
      );
    }
    final f = (middleFraction ?? 0.5).clamp(0.0, 1.0);
    final leftFlex = math.max(1, (f * 1000).round());
    final rightFlex = math.max(1, 1000 - leftFlex);
    return Row(
      children: [
        Text(left, style: _monoTick),
        Expanded(
          flex: leftFlex,
          child: Align(
            alignment: Alignment.centerRight,
            child: FractionalTranslation(
              translation: const Offset(0.5, 0),
              child: Text(middle!, style: _monoTick, maxLines: 1),
            ),
          ),
        ),
        Expanded(
          flex: rightFlex,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(right, style: _monoTick, maxLines: 1),
          ),
        ),
      ],
    );
  }
}

/// A section header with the `1dp` ink rule and space above it.
class _V3SpacedSection extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const _V3SpacedSection({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: V3Section(label: label, trailing: trailing),
    );
  }
}

/// Dashed squircle outline for "Add a photo" and "+ New goal" (`486:24146`,
/// `486:24414`).
class V3SavingDashedOutlinePainter extends CustomPainter {
  final double radius;
  final Color color;
  const V3SavingDashedOutlinePainter({
    required this.radius,
    this.color = V3Colors.midMark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const stroke = V3Size.iconStroke;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final path = CoveShape.border(radius, smoothing: V3Radius.smoothing)
        .getOuterPath(rect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const dash = V3Space.xs;
    const gap = V3Space.xs;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + dash, metric.length)),
          paint,
        );
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant V3SavingDashedOutlinePainter old) =>
      old.radius != radius || old.color != color;
}

/// Empty tick circle (`486:24426`, `24dp`, `1.5dp` ink) or the dashed burnt
/// circle of a missed saving (`486:25098`).
class V3SavingTickCircle extends StatelessWidget {
  final bool missed;
  final double size;
  const V3SavingTickCircle({
    super.key,
    this.missed = false,
    this.size = V3Size.avatarSmall,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _V3TickCirclePainter(missed: missed)),
    );
  }
}

class _V3TickCirclePainter extends CustomPainter {
  final bool missed;
  const _V3TickCirclePainter({required this.missed});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = V3Size.iconStroke;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final paint = Paint()
      ..color = missed ? V3Colors.burnt : V3Colors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (!missed) {
      canvas.drawOval(rect, paint);
      return;
    }
    const dashes = 12;
    const step = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect, -math.pi / 2 + i * step, step * 0.48, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _V3TickCirclePainter old) => old.missed != missed;
}

// =============================================================================
// Missed saving on top (`486:25096`)
// =============================================================================

class V3MissedSavingCard extends StatelessWidget {
  static const double _overhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3ComingUpSipItem item;
  final VoidCallback onPutItIn;
  final VoidCallback onSkip;

  /// Names the month instead of the goal on the goal page ("Missed ₹4,000 for
  /// October", `486:24632`).
  final String? targetOverride;

  const V3MissedSavingCard({
    super.key,
    required this.item,
    required this.onPutItIn,
    required this.onSkip,
    this.targetOverride,
  });

  String get _target {
    if (targetOverride != null) return targetOverride!;
    final goal = item.goalName?.trim();
    if (goal != null && goal.isNotEmpty) return goal;
    final name = item.sip.name.trim();
    return name.isNotEmpty ? name : item.kindLabel;
  }

  @override
  Widget build(BuildContext context) {
    final title = 'Missed ${_full(item.amount)} for $_target';
    final line =
        'Due ${item.formattedDate}. Put it in now, or skip this month.';
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final indent = scale < 1.35 ? V3Size.avatarSmall + V3Space.gridGap : 0.0;
    return DecoratedBox(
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
          V3Space.md - _overhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '$title. $line',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: V3Space.xxs),
                    child: V3SavingTickCircle(missed: true),
                  ),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        V3InlineMonoText(
                          text: title,
                          proseStyle:
                              V3Text.rowTitle.copyWith(color: V3Colors.ink),
                          monoStyle:
                              V3Text.monoAmount.copyWith(color: V3Colors.ink),
                        ),
                        const SizedBox(height: V3Space.xs),
                        V3InlineMonoText(
                          text: line,
                          proseStyle: V3Text.secondary
                              .copyWith(color: V3Colors.graphite),
                          monoStyle: V3Text.monoRow.copyWith(
                            fontWeight: FontWeight.w400,
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.cardPadding - _overhang),
            Padding(
              padding: EdgeInsets.only(left: indent),
              child: Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [
                  V3Button.primary(
                    key: V3SavingsPage.missedPutItInKey,
                    label: 'Put it in',
                    size: V3ButtonSize.small,
                    semanticLabel: 'Put it in for $_target',
                    onPressed: onPutItIn,
                  ),
                  V3Button.secondary(
                    key: V3SavingsPage.missedSkipKey,
                    label: 'Skip this month',
                    size: V3ButtonSize.small,
                    outlined: true,
                    semanticLabel: 'Skip this month for $_target',
                    onPressed: onSkip,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Saved from pay (`486:24098` .. `486:24109`)
// =============================================================================

class V3SavedFromPaySection extends StatelessWidget {
  final V3SavedFromPaySummary summary;

  const V3SavedFromPaySection({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final month = fullSpendMonthName(int.parse(summary.month.substring(5, 7)));
    final bar = summary.bar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('SAVED FROM PAY · ${month.toUpperCase()}', style: _capsStyle),
        Semantics(
          label: 'Saved from pay in $month: ${_full(summary.savedAmount)}',
          excludeSemantics: true,
          // One line at any text size: a hero never splits mid-number (V3.6j).
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: CoveAmount(
              amount: summary.savedAmount,
              maxLines: 1,
              style: V3Text.monoHero.copyWith(color: V3Colors.ink),
            ),
          ),
        ),
        if (bar != null) ...[
          const SizedBox(height: V3Space.sm),
          _V3ThinBar(
            key: V3SavingsPage.savedFromPayBarKey,
            fill: bar.fillFraction,
            markFraction: bar.targetMarkFraction,
          ),
          const SizedBox(height: V3Space.xs),
          _V3BarLabels(
            left: '${bar.minPct}%',
            middle: '${bar.targetMarkPct}%',
            middleFraction: bar.targetMarkFraction,
            right: '${bar.maxPct}%',
          ),
          const SizedBox(height: V3Space.sm),
          _metaLine(summary.yourPayLine),
        ],
      ],
    );
  }
}

// =============================================================================
// Worth now card (`486:24461` Chart v3/Worth growing)
// =============================================================================

class V3WorthNowCard extends StatelessWidget {
  final V3PortfolioSummary portfolio;
  final V3SavingsProjection projection;
  final VoidCallback onOpenValues;

  const V3WorthNowCard({
    super.key,
    required this.portfolio,
    required this.projection,
    required this.onOpenValues,
  });

  @override
  Widget build(BuildContext context) {
    final valuesLabel = portfolio.valuesFromLabel;
    final grownColor =
        portfolio.isNegativeGrowth ? V3Colors.burnt : V3Colors.goodText;
    final horizon = formatSavingShortMonthYearAscii(projection.horizonMonthKey);
    final chartSentence =
        'Savings worth ${_full(_wholeRupees(portfolio.worthNowPaise))} now, from '
        '${projection.startAsciiLabel}. At this pace, '
        '${projection.endFigureAsciiLabel}.';

    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.pageMargin,
          V3Space.sm,
          V3Space.pageMargin,
          V3Space.pageMargin,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // At large text the link drops under the caps instead of
            // squeezing them to one letter a line (V3.6j).
            if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35)
              Wrap(
                spacing: V3Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('WORTH NOW', style: _capsStyle),
                  if (valuesLabel != null)
                    _V3ValuesFromLink(
                      key: V3SavingsPage.valuesFromLinkKey,
                      label: valuesLabel,
                      onTap: onOpenValues,
                    ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(child: Text('WORTH NOW', style: _capsStyle)),
                  if (valuesLabel != null)
                    _V3ValuesFromLink(
                      key: V3SavingsPage.valuesFromLinkKey,
                      label: valuesLabel,
                      onTap: onOpenValues,
                    ),
                ],
              ),
            Semantics(
              label: 'Worth now ${_full(_wholeRupees(portfolio.worthNowPaise))}',
              excludeSemantics: true,
              // One line at any text size (V3.6j).
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CoveAmount(
                  amount: _wholeRupees(portfolio.worthNowPaise),
                  maxLines: 1,
                  style: V3Text.monoHero.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            V3GrowthBars(
              key: V3SavingsPage.growthChartKey,
              pastPutIn: [for (final p in projection.pastPoints) p.putIn],
              pastWorth: [for (final p in projection.pastPoints) p.worth],
              futureWorth: [for (final p in projection.futurePoints) p.worth],
              projectionSuffix: 'by $horizon',
              startLabel: projection.startAsciiLabel,
              endLabel: 'At this pace',
              semanticLabel: chartSentence,
            ),
            const SizedBox(height: V3Space.md),
            Wrap(
              spacing: V3Space.xl,
              runSpacing: V3Space.sm,
              children: [
                _V3Stat(
                  label: 'Put in',
                  value: portfolio.formattedPutInShort,
                  color: V3Colors.ink,
                ),
                _V3Stat(
                  label: 'Grown',
                  value: portfolio.formattedGrownCardStat,
                  color: grownColor,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Values from 1 Oct >" (`486:24461`), small ink text in a 48dp target.
class _V3ValuesFromLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _V3ValuesFromLink({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: CoveShape.border(V3Radius.chip, smoothing: V3Radius.smoothing),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: V3Size.minTapTarget,
            minWidth: V3Size.minTapTarget,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: _metaLine(label, color: V3Colors.ink)),
              const SizedBox(width: V3Space.xs),
              V3Icons.of(
                V3IconKey.chevronRight,
                size: V3Size.linkArrow,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _V3Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _V3Stat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: V3Text.small.copyWith(color: V3Colors.graphite)),
          const SizedBox(height: V3Space.xxs),
          Text(
            value,
            style: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Emergency fund (`486:24114`)
// =============================================================================

class V3EmergencyFundSection extends StatelessWidget {
  final V3EmergencyFundSummary summary;
  final bool busy;
  final VoidCallback onRaise;
  final VoidCallback onKeep;

  /// `false` while a celebration card on top carries the page's one burnt
  /// button (rule 2).
  final bool showActions;

  const V3EmergencyFundSection({
    super.key,
    required this.summary,
    required this.busy,
    required this.onRaise,
    required this.onKeep,
    this.showActions = true,
  });

  @override
  Widget build(BuildContext context) {
    final mark = summary.goalMarkFraction;
    final targetShort = _short(summary.goalTarget);
    final sizedShort = _short(summary.sizedForYou);
    final rightLabel = summary.shouldSuggestRaise
        ? '3 months $sizedShort'
        : 'Goal $targetShort';
    final coverage = summary.coverageLabel;
    final explanation = summary.explanationLine;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _V3SpacedSection(
          label: 'Emergency fund',
          trailing: V3SectionMeta('Sized for you'),
        ),
        const SizedBox(height: V3Space.xs),
        Semantics(
          label: [
            'Emergency fund ${_short(summary.savedAmount)}',
            ?coverage,
          ].join(', '),
          excludeSemantics: true,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: V3Space.sm,
            children: [
              CoveAmount(
                amount: summary.savedAmount,
                compact: true,
                style: V3Text.monoCard.copyWith(color: V3Colors.ink),
              ),
              if (coverage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: V3Space.xs),
                  child: _metaLine(coverage),
                ),
            ],
          ),
        ),
        const SizedBox(height: V3Space.sm),
        _V3ThinBar(fill: summary.barFillFraction, markFraction: mark),
        const SizedBox(height: V3Space.xs),
        _V3BarLabels(
          left: '₹0',
          middle: mark != null ? 'Goal $targetShort' : null,
          middleFraction: mark,
          right: rightLabel,
        ),
        if (explanation != null) ...[
          const SizedBox(height: V3Space.sheetTopPadding),
          _metaLine(explanation),
        ],
        if (summary.shouldSuggestRaise && showActions) ...[
          const SizedBox(height: V3Space.sm),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [
              V3Button.primary(
                key: V3SavingsPage.raiseGoalButtonKey,
                label: summary.raiseButtonLabel,
                size: V3ButtonSize.small,
                monoFigures: true,
                onPressed: busy ? null : onRaise,
              ),
              V3Button.secondary(
                key: V3SavingsPage.keepGoalButtonKey,
                label: summary.keepButtonLabel,
                size: V3ButtonSize.small,
                outlined: true,
                monoFigures: true,
                onPressed: busy ? null : onKeep,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Saved together and Who put it in (`486:25107`, `486:25197`)
// =============================================================================

class V3SavedTogetherSection extends StatelessWidget {
  static const int _tickCount = 71;

  final V3PortfolioSummary portfolio;
  final V3SavedFromPaySummary savedFromPay;

  const V3SavedTogetherSection({
    super.key,
    required this.portfolio,
    required this.savedFromPay,
  });

  String? get _investedLine {
    final pct = savedFromPay.shareOfPayPct;
    if (!savedFromPay.hasRegularPay || pct == null) return null;
    if (pct >= 10) return 'SIPs are $pct% of your pay. That’s the habit that grows.';
    return 'SIPs are $pct% of your pay. 10% would be '
        '${_full(savedFromPay.tenPercentOfPay)} a month.';
  }

  @override
  Widget build(BuildContext context) {
    final worth = _wholeRupees(portfolio.worthNowPaise);
    final putShare = worth > 0 ? (portfolio.putIn / worth).clamp(0.0, 1.0) : 1.0;
    final investedLine = _investedLine;
    final grownColor =
        portfolio.isNegativeGrowth ? V3Colors.burnt : V3Colors.goodTextOnBg;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);

    final now = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('NOW', style: _capsStyle),
        const SizedBox(height: V3Space.xs),
        Semantics(
          label: 'Now ${_full(_wholeRupees(portfolio.worthNowPaise))}',
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: CoveAmount(
              amount: worth,
              maxLines: 1,
              style: V3Text.monoHero.copyWith(color: V3Colors.ink),
            ),
          ),
        ),
      ],
    );
    final invested = Column(
      crossAxisAlignment:
          scale > 1.35 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('INVESTED', style: _capsStyle),
        if (investedLine != null) ...[
          const SizedBox(height: V3Space.xs),
          _metaLine(investedLine),
        ],
        const SizedBox(height: V3Space.xs),
        Text(
          _full(portfolio.putIn),
          style: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.xl),
        const Divider(height: V3Size.hairline, thickness: V3Size.hairline, color: V3Colors.ink),
        const SizedBox(height: V3Space.sheetTopPadding),
        Text('SAVED TOGETHER', style: _capsStyle),
        const SizedBox(height: V3Space.gridGap),
        if (scale > 1.35) ...[
          invested,
          const SizedBox(height: V3Space.md),
          now,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: now),
              const SizedBox(width: V3Space.lg),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: invested,
              ),
            ],
          ),
        const SizedBox(height: V3Space.sheetTopPadding),
        V3TickBar(
          count: _tickCount,
          filledShare: putShare,
          color: V3Colors.savingsRamp7,
          unfilledColor: V3Colors.good,
          height: V3Space.pickerGap,
          expand: true,
          semanticLabel:
              'Put in ${_full(portfolio.putIn)}, worth ${_full(worth)}',
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        Align(
          alignment: Alignment.centerRight,
          child: _metaLine(
            _growthLine(
              portfolio.grownPaise,
              portfolio.putInPaise,
              verb: true,
            ),
            color: grownColor,
          ),
        ),
      ],
    );
  }
}

class V3WhoPutItInSection extends ConsumerWidget {
  final V3WhoPutInBreakdown breakdown;

  const V3WhoPutItInSection({super.key, required this.breakdown});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);
    final partner = header.partner;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final you = _V3PersonCard(
      person: V3AvatarPerson(
        name: 'You',
        avatarUrl: header.viewer.avatarUrl,
        imageProvider: header.viewer.imageProvider,
      ),
      amount: breakdown.youAmount,
      pct: breakdown.youSharePct,
    );
    final them = _V3PersonCard(
      person: partner ?? const V3AvatarPerson(name: 'Ancy'),
      amount: breakdown.ancyAmount,
      pct: breakdown.ancySharePct,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('WHO PUT IT IN', style: _capsStyle),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        if (scale > 1.35) ...[
          you,
          const SizedBox(height: V3Space.sheetTopPadding),
          them,
        ] else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: you),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(child: them),
              ],
            ),
          ),
      ],
    );
  }
}

class _V3PersonCard extends StatelessWidget {
  final V3AvatarPerson person;
  final double amount;
  final int pct;

  const _V3PersonCard({
    required this.person,
    required this.amount,
    required this.pct,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${person.name} put in ${_full(amount)}, $pct%',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  V3AvatarStack(
                    people: [person],
                    size: V3AvatarSize.s28,
                    ringColor: V3Colors.paper,
                  ),
                  const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: V3Space.xs),
                      child: Text(
                        person.name,
                        style: V3Text.secondary.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V3Colors.ink,
                        ),
                      ),
                    ),
                  ),
                  Text('$pct%', style: _monoTick),
                ],
              ),
              const SizedBox(height: V3Space.sheetTopPadding),
              CoveAmount(
                amount: amount,
                style: V3Text.monoAmount.copyWith(color: V3Colors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Tabs (`486:24140`, `486:25215`)
// =============================================================================

class V3SavingsTabsHeader extends StatelessWidget {
  final V3SavingsTab tab;
  final V3PortfolioSummary portfolio;
  final ValueChanged<V3SavingsTab> onSelect;

  const V3SavingsTabsHeader({
    super.key,
    required this.tab,
    required this.portfolio,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final meta = tab == V3SavingsTab.goals
        ? 'By what you put in'
        : portfolio.kindsWorthHeaderLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.xl),
        const Divider(
          height: V3Size.hairline,
          thickness: V3Size.hairline,
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: V3Space.sm,
          children: [
            Wrap(
              spacing: V3Space.sm,
              children: [
                V3Chip.solid(
                  key: V3SavingsPage.goalsTabKey,
                  label: 'Goals',
                  selected: tab == V3SavingsTab.goals,
                  onSelected: (_) => onSelect(V3SavingsTab.goals),
                ),
                V3Chip.solid(
                  key: V3SavingsPage.portfolioTabKey,
                  label: 'Portfolio',
                  selected: tab == V3SavingsTab.portfolio,
                  onSelected: (_) => onSelect(V3SavingsTab.portfolio),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: V3SectionMeta(meta),
            ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
      ],
    );
  }
}

// =============================================================================
// Goals grid (`486:24145` photo cards, `486:25225` ring cards)
// =============================================================================

class V3GoalGridSliver extends StatelessWidget {
  final List<V3GoalMaths> goals;
  final bool useRing;
  final ValueChanged<V3GoalMaths> onOpenGoal;
  final VoidCallback onNewGoal;

  const V3GoalGridSliver({
    super.key,
    required this.goals,
    required this.useRing,
    required this.onOpenGoal,
    required this.onNewGoal,
  });

  @override
  Widget build(BuildContext context) {
    final tiles = goals.length + 1;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final perRow = scale > 1.35 ? 1 : 2;
    final rows = (tiles / perRow).ceil();

    Widget tileAt(int i) {
      if (i >= goals.length) {
        return _V3NewGoalTile(onTap: onNewGoal, minHeight: useRing ? 174 : 237);
      }
      final goal = goals[i];
      return useRing
          ? _V3GoalRingCard(goal: goal, onTap: () => onOpenGoal(goal))
          : _V3GoalPhotoCard(goal: goal, onTap: () => onOpenGoal(goal));
    }

    return SliverList.builder(
      itemCount: rows,
      itemBuilder: (context, row) {
        final start = row * perRow;
        final children = <Widget>[];
        for (var c = 0; c < perRow; c++) {
          if (c > 0) children.add(const SizedBox(width: V3Space.sheetTopPadding));
          final i = start + c;
          children.add(
            Expanded(child: i < tiles ? tileAt(i) : const SizedBox.shrink()),
          );
        }
        return Padding(
          padding: EdgeInsets.only(top: row == 0 ? 0 : V3Space.sheetTopPadding),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        );
      },
    );
  }
}

String _goalAmountLine(V3GoalMaths goal) =>
    '${_short(goal.putIn)} of ${_short(goal.targetAmount)}';

class _V3GoalPhotoCard extends StatelessWidget {
  final V3GoalMaths goal;
  final VoidCallback onTap;

  const _V3GoalPhotoCard({required this.goal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = goal.cardStatusLabel;
    final statusColor = goal.isBehind ? V3Colors.burnt : V3Colors.graphite;
    final photoPath = goal.localPhotoPath;
    return V3WidgetCard(
      key: V3SavingsPage.goalCardKey(goal.id),
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel:
          '${goal.name}. ${_goalAmountLine(goal)}. ${goal.percentThere}%. $status.',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: V3SavingsPage.goalPhotoSlotKey(goal.id),
              height: 84,
              child: photoPath != null && photoPath.isNotEmpty
                  ? DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: CoveShape.border(
                          V3Radius.iconPlate,
                          smoothing: V3Radius.smoothing,
                        ),
                        color: V3Colors.mist,
                        image: DecorationImage(
                          image: FileImage(File(photoPath)),
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  : CustomPaint(
                      painter:
                          const V3SavingDashedOutlinePainter(radius: V3Radius.iconPlate),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            V3Icons.of(
                              V3IconKey.camera,
                              size: V3Size.addHeaderChevron,
                              color: V3Colors.midText,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(height: V3Space.xs),
                            Text(
                              'Add a photo',
                              style: V3Text.small.copyWith(color: V3Colors.midText),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: V3Space.gridGap),
            // Long goal names wrap in full (V3.6j); the card grows to fit.
            Text(
              goal.name,
              style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
            ),
            const Spacer(),
            const SizedBox(height: V3Space.xs),
            _metaLine(_goalAmountLine(goal)),
            const SizedBox(height: V3Space.sm),
            SizedBox(
              height: V3Space.gridGap,
              child: CustomPaint(
                painter: _V3GoalTicksPainter(share: goal.percentThere / 100.0),
              ),
            ),

            const SizedBox(height: V3Space.sm),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: V3Space.xs,
              children: [
                Text(
                  '${goal.percentThere}%',
                  style: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.ink,
                  ),
                ),
                _metaLine(status, color: statusColor),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The 40-tick progress bar on a goal card (`486:24198`): green up to the
/// share, ghost after.
class _V3GoalTicksPainter extends CustomPainter {
  static const int _ticks = 40;
  final double share;
  const _V3GoalTicksPainter({required this.share});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    const stroke = V3Size.iconStroke;
    final pitch = (size.width - stroke) / (_ticks - 1);
    final done = (_ticks * share.clamp(0.0, 1.0)).round();
    final paint = Paint()..strokeWidth = stroke;
    for (var i = 0; i < _ticks; i++) {
      final x = stroke / 2 + i * pitch;
      paint.color = i < done ? V3Colors.good : V3Colors.ghost;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _V3GoalTicksPainter old) => old.share != share;
}

class _V3GoalRingCard extends StatelessWidget {
  final V3GoalMaths goal;
  final VoidCallback onTap;

  const _V3GoalRingCard({required this.goal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = goal.ringCardStatusLabel;
    final statusColor = goal.isBehind
        ? V3Colors.burnt
        : (status == 'No date' ? V3Colors.graphite : V3Colors.goodText);
    return V3WidgetCard(
      key: V3SavingsPage.goalCardKey(goal.id),
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel:
          '${goal.name}. ${_goalAmountLine(goal)}. ${goal.percentThere}%. $status.',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The ring grows with the text so the % never runs into it (V3.6j).
            SizedBox(
              key: V3SavingsPage.goalRingKey(goal.id),
              width: MediaQuery.textScalerOf(context)
                  .scale(V3Size.illustrationSmall),
              height: MediaQuery.textScalerOf(context)
                  .scale(V3Size.illustrationSmall),
              child: CustomPaint(
                painter: _V3GoalRingPainter(share: goal.percentThere / 100.0),
                child: Center(
                  child: Text(
                    '${goal.percentThere}%',
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            // Long goal names wrap in full (V3.6j); the card grows to fit.
            Text(
              goal.name,
              style: V3Text.secondary.copyWith(
                fontWeight: FontWeight.w600,
                color: V3Colors.ink,
              ),
            ),
            const SizedBox(height: V3Space.xs),
            _metaLine(_goalAmountLine(goal), color: V3Colors.ink),
            const SizedBox(height: V3Space.xs),
            _metaLine(status, color: statusColor),
          ],
        ),
      ),
    );
  }
}

/// 40 radial ticks (`486:25226`): done in green clockwise from the top, the
/// rest in ghost.
class _V3GoalRingPainter extends CustomPainter {
  static const int _ticks = 40;
  final double share;
  const _V3GoalRingPainter({required this.share});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.shortestSide * 25 / 64;
    final inner = size.shortestSide * 18 / 64;
    final done = (_ticks * share.clamp(0.0, 1.0)).round();
    final donePaint = Paint()
      ..color = V3Colors.good
      ..strokeWidth = V3Size.iconStroke
      ..strokeCap = StrokeCap.round;
    final leftPaint = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = V3Size.iconStroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _ticks; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / _ticks;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * inner, c + d * outer, i < done ? donePaint : leftPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _V3GoalRingPainter old) => old.share != share;
}

class _V3NewGoalTile extends StatelessWidget {
  final VoidCallback onTap;
  final double minHeight;
  const _V3NewGoalTile({required this.onTap, required this.minHeight});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(V3Radius.card, smoothing: V3Radius.smoothing);
    return Semantics(
      key: V3SavingsPage.newGoalTileKey,
      button: true,
      label: 'New goal',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: CustomPaint(
              painter: const V3SavingDashedOutlinePainter(radius: V3Radius.card),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(V3Space.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      V3Icons.of(
                        V3IconKey.plus,
                        size: V3Size.chevron,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(height: V3Space.navPadding),
                      Text(
                        'New goal',
                        style: V3Text.secondary.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V3Colors.graphite,
                        ),
                      ),
                    ],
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

// =============================================================================
// Portfolio (`486:23678`)
// =============================================================================

Color v3SavingKindColor(ResolvedSavingKind kind) {
  final i = (kind.rampIndex - 1).clamp(0, V3Colors.savingsRamp.length - 1);
  return V3Colors.savingsRamp[i];
}

String _rateLabel(double rate) {
  final rounded = (rate * 10).round() / 10;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
  return '$text% a year';
}

/// `"Put in ₹2,20,000 · Groww"`, `"Put in ₹70,000 · 7.1% a year"`,
/// `"Put in ₹57,000 · 7% a year · SBI"`.
String v3HoldingSubLine(V3HoldingByKind holding) {
  final rate = holding.kind.ratePct;
  return [
    'Put in ${_full(holding.putIn)}',
    if (holding.kind.isRateBased && rate != null) _rateLabel(rate),
    if (holding.heldWithSummary.trim().isNotEmpty) holding.heldWithSummary.trim(),
  ].join(' · ');
}

class V3PortfolioSliver extends StatelessWidget {
  final List<V3HoldingByKind> holdings;
  final ValueChanged<V3HoldingByKind> onOpenKind;

  /// "Bring in what you have" row at the bottom (`V3.6g` item 4).
  final VoidCallback? onBringIn;

  const V3PortfolioSliver({
    super.key,
    required this.holdings,
    required this.onOpenKind,
    this.onBringIn,
  });

  @override
  Widget build(BuildContext context) {
    final shown = holdings.where((h) => h.hasMoney).toList(growable: false);
    final rows = shown.isEmpty ? 0 : shown.length + 1;
    return SliverList.builder(
      itemCount: rows + (onBringIn == null ? 0 : 1),
      itemBuilder: (context, i) {
        if (i == rows) {
          return V3Row(
            key: V3SavingsPage.bringInRowKey,
            title: 'Bring in what you have',
            leadingIcon: V3Icons.of(
              V3IconKey.folder,
              size: V3Size.navIcon,
              color: V3Colors.ink,
              excludeFromSemantics: true,
            ),
            showTopSeparator: rows > 0,
            showSeparator: false,
            trailing: V3Icons.of(
              V3IconKey.chevronRight,
              size: V3Size.chevron,
              color: V3Colors.midMark,
              excludeFromSemantics: true,
            ),
            onTap: onBringIn,
          );
        }
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: V3Space.sm),
            child: _V3KindStrip(key: V3SavingsPage.kindStripKey, holdings: shown),
          );
        }
        final h = shown[i - 1];
        return _V3KindRow(
          holding: h,
          showSeparator: i < shown.length,
          onTap: () => onOpenKind(h),
        );
      },
    );
  }
}

/// Tick strip of kinds (`486:23715`): one tick per slot, coloured by kind, the
/// slots shared by worth now with largest-remainder rounding.
class _V3KindStrip extends StatelessWidget {
  final List<V3HoldingByKind> holdings;
  const _V3KindStrip({super.key, required this.holdings});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: V3Size.legendDot * 4,
        child: CustomPaint(
          painter: _V3KindStripPainter(
            worths: [for (final h in holdings) math.max(0, h.worthNowPaise)],
            colors: [for (final h in holdings) v3SavingKindColor(h.kind)],
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _V3KindStripPainter extends CustomPainter {
  final List<int> worths;
  final List<Color> colors;
  const _V3KindStripPainter({required this.worths, required this.colors});

  static List<int> shareTicks(List<int> worths, int total) {
    final sum = worths.fold<int>(0, (a, b) => a + b);
    if (sum <= 0 || total <= 0) return List<int>.filled(worths.length, 0);
    final exact = [for (final w in worths) w * total / sum];
    final counts = [for (final e in exact) e.floor()];
    var left = total - counts.fold<int>(0, (a, b) => a + b);
    final order = List<int>.generate(worths.length, (i) => i)
      ..sort((a, b) =>
          (exact[b] - counts[b]).compareTo(exact[a] - counts[a]));
    for (final i in order) {
      if (left <= 0) break;
      counts[i]++;
      left--;
    }
    return counts;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = V3Size.iconStroke;
    const pitch = V3Size.growthBarWidth;
    final total = ((size.width - stroke) / pitch).floor() + 1;
    final counts = shareTicks(worths, total);
    final paint = Paint()..strokeWidth = stroke;
    var x = stroke / 2;
    for (var k = 0; k < counts.length; k++) {
      paint.color = colors[k];
      for (var j = 0; j < counts[k]; j++) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        x += pitch;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _V3KindStripPainter old) =>
      old.worths.toString() != worths.toString();
}

class _V3KindRow extends StatelessWidget {
  final V3HoldingByKind holding;
  final bool showSeparator;
  final VoidCallback onTap;

  const _V3KindRow({
    required this.holding,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final growth = _growthLine(holding.grownPaise, holding.netPutInPaise);
    final growthColor =
        holding.grownPaise < 0 ? V3Colors.burnt : V3Colors.goodText;
    final sub = v3HoldingSubLine(holding);
    final worth = _full(_wholeRupees(holding.worthNowPaise));
    final scale = MediaQuery.textScalerOf(context).scale(1.0);

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: V3Size.legendDot,
              height: V3Size.legendDot,
              decoration: CoveShape.decoration(
                V3Radius.swatch,
                color: v3SavingKindColor(holding.kind),
                smoothing: V3Radius.smoothing,
              ),
            ),
            const SizedBox(width: V3Space.sm),
            Flexible(
              child: Text(
                holding.name,
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.xxs),
        _metaLine(sub),
      ],
    );
    final right = Column(
      crossAxisAlignment:
          scale > 1.35 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(worth, style: V3Text.monoAmount.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text(
          growth,
          style: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: growthColor,
          ),
        ),
      ],
    );

    return Semantics(
      key: V3SavingsPage.kindRowKey(holding.kindKey),
      button: true,
      // The screen reader hears the words too ("grew", "down, for now"), so
      // a gain or a loss never rests on the colour (V3.6j).
      label: '${holding.name}. Worth $worth. $sub. '
          '${holding.grownPaise == 0 ? growth : _growthLine(holding.grownPaise, holding.netPutInPaise, verb: true)}.',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          decoration: showSeparator
              ? const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
                  ),
                )
              : null,
          child: scale > 1.35
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [left, const SizedBox(height: V3Space.xs), right],
                )
              : Row(
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: V3Space.sm),
                    right,
                  ],
                ),
        ),
      ),
    );
  }
}

// =============================================================================
// Coming up (`486:24418` rows, `486:25370` next month's cards)
// =============================================================================

class V3SavingsComingUpSection extends StatelessWidget {
  final V3ComingUpSummary summary;
  final ValueChanged<V3ComingUpSipItem> onTapRow;
  final ValueChanged<V3ComingUpSipItem> onTick;

  const V3SavingsComingUpSection({
    super.key,
    required this.summary,
    required this.onTapRow,
    required this.onTick,
  });

  @override
  Widget build(BuildContext context) {
    final cards = summary.isNextMonthCardMode;
    final items = summary.displayItems;
    final headerLabel = cards ? summary.nextMonthHeaderTotalLabel : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _V3SpacedSection(
          label: 'Coming up',
          trailing: headerLabel != null ? V3SectionMeta(headerLabel) : null,
        ),
        if (cards) ...[
          const SizedBox(height: V3Space.gridGap),
          // The cards share the tallest card's height, so a long goal name
          // wraps instead of being cut (V3.6j). Coming up holds two months of
          // SIPs at most, so a plain row is cheap.
          SingleChildScrollView(
            key: V3SavingsPage.comingUpCardsKey,
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: V3Space.sheetTopPadding),
                    _V3ComingUpCard(
                      item: items[i],
                      onTap: () => onTapRow(items[i]),
                      onTick: () => onTick(items[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.sm),
        ] else
          for (var i = 0; i < items.length; i++)
            _V3ComingUpRow(
              item: items[i],
              showSeparator: i < items.length - 1,
              onTap: () => onTapRow(items[i]),
              onTick: () => onTick(items[i]),
            ),
      ],
    );
  }
}

class _V3TickButton extends StatelessWidget {
  final V3ComingUpSipItem item;
  final VoidCallback onTap;
  final double size;
  const _V3TickButton({
    required this.item,
    required this.onTap,
    this.size = V3Size.avatarSmall,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: V3SavingsPage.comingUpTickKey(item.dueOn, item.sip.subscriptionId),
      button: true,
      label: 'Tick ${item.savingsRowTitle}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: V3Size.minTapTarget / 2,
        child: SizedBox(
          width: V3Size.minTapTarget,
          height: V3Size.minTapTarget,
          child: Center(
            child: V3SavingTickCircle(missed: item.isMissed, size: size),
          ),
        ),
      ),
    );
  }
}

class _V3ComingUpRow extends StatelessWidget {
  final V3ComingUpSipItem item;
  final bool showSeparator;
  final VoidCallback onTap;
  final VoidCallback onTick;

  const _V3ComingUpRow({
    required this.item,
    required this.showSeparator,
    required this.onTap,
    required this.onTick,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: V3SavingsPage.comingUpRowKey(item.dueOn, item.sip.subscriptionId),
      constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
      decoration: showSeparator
          ? const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              ),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${item.savingsRowTitle}. ${item.savingsRowSubtitle}.'
                  '${item.isAuto ? ' Auto.' : ''}',
              onTap: onTap,
              excludeSemantics: true,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      V3InlineMonoText(
                        text: item.savingsRowTitle,
                        proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        monoStyle:
                            V3Text.monoAmount.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xxs),
                      _metaLine(item.savingsRowSubtitle),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: V3Space.sm),
          if (item.isAuto)
            ExcludeSemantics(
              child: Text(
                'Auto',
                style: V3Text.small.copyWith(
                  fontWeight: FontWeight.w600,
                  color: V3Colors.graphite,
                ),
              ),
            )
          else
            _V3TickButton(item: item, onTap: onTick),
        ],
      ),
    );
  }
}

class _V3ComingUpCard extends StatelessWidget {
  final V3ComingUpSipItem item;
  final VoidCallback onTap;
  final VoidCallback onTick;

  const _V3ComingUpCard({
    required this.item,
    required this.onTap,
    required this.onTick,
  });

  @override
  Widget build(BuildContext context) {
    final goal = item.goalName?.trim();
    final name = (goal != null && goal.isNotEmpty)
        ? goal
        : (item.sip.name.trim().isNotEmpty ? item.sip.name.trim() : item.kindLabel);
    final sub = '${item.formattedDate} · ${item.isAuto ? 'Auto' : 'By you'}';
    final amount = _full(item.amount);
    // The card grows with the text (never wider than the page) so amounts
    // and names don't break mid-word at large text (V3.6j).
    final cardWidth = math.min(
      MediaQuery.textScalerOf(context).scale(158),
      MediaQuery.sizeOf(context).width - 2 * V3Space.pageMargin,
    );
    return SizedBox(
      key: V3SavingsPage.comingUpRowKey(item.dueOn, item.sip.subscriptionId),
      width: cardWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.textScalerOf(context).scale(104),
        ),
        child: DecoratedBox(
          decoration: CoveShape.decoration(
            V3Radius.card,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: true,
                label: '$amount for $name. $sub.',
                onTap: onTap,
                excludeSemantics: true,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: CoveShape.border(
                      V3Radius.card,
                      smoothing: V3Radius.smoothing,
                    ),
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(V3Space.cardPadding),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            // Room for the tick circle on by-you cards.
                            padding: EdgeInsets.only(
                              right: item.isTick ? V3Size.minTapTarget / 2 : 0,
                            ),
                            child: Text(
                              amount,
                              style: V3Text.monoAmount.copyWith(
                                color: V3Colors.ink,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            name,
                            style: V3Text.small.copyWith(
                              fontWeight: FontWeight.w600,
                              color: V3Colors.ink,
                            ),
                          ),
                          const SizedBox(height: V3Space.xxs),
                          _metaLine(sub),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (item.isTick)
                Positioned(
                  top: V3Space.cardPadding - (V3Size.minTapTarget - 22) / 2,
                  right: V3Space.cardPadding - (V3Size.minTapTarget - 22) / 2,
                  child: _V3TickButton(item: item, onTap: onTick, size: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// History (`486:24436`, `486:25393`)
// =============================================================================

class V3SavingsHistorySliver extends StatelessWidget {
  final List<V3SavingHistoryMonthGroup> groups;
  final int referenceYear;

  /// Opens a row's SIP or saving detail (`V3.10e`).
  final ValueChanged<V3SavingHistoryItem>? onTapRow;

  const V3SavingsHistorySliver({
    super.key,
    required this.groups,
    required this.referenceYear,
    this.onTapRow,
  });

  @override
  Widget build(BuildContext context) {
    // Flatten into headers and rows so long months stay lazy.
    final cells = <Object>[];
    for (final g in groups) {
      cells.add(g);
      cells.addAll(g.items);
    }
    return SliverList.builder(
      itemCount: cells.length,
      itemBuilder: (context, i) {
        final cell = cells[i];
        if (cell is V3SavingHistoryMonthGroup) {
          final year = int.parse(cell.monthKey.substring(0, 4));
          final label = year == referenceYear
              ? cell.monthUpperName
              : cell.headerWithOptionalYear(referenceYear);
          return Padding(
            key: V3SavingsPage.historyMonthKey(cell.monthKey),
            padding: const EdgeInsets.only(top: V3Space.md, bottom: V3Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(label, style: _capsStyle),
                  ),
                ),
                if (cell.items.length > 1)
                  Text(cell.formattedMonthTotal, style: _monoTick),
              ],
            ),
          );
        }
        final item = cell as V3SavingHistoryItem;
        final nextIsRow =
            i + 1 < cells.length && cells[i + 1] is V3SavingHistoryItem;
        return _V3HistoryRow(
          item: item,
          showSeparator: nextIsRow,
          onTap: onTapRow == null ? null : () => onTapRow!(item),
        );
      },
    );
  }
}

class _V3HistoryRow extends StatelessWidget {
  final V3SavingHistoryItem item;
  final bool showSeparator;
  final VoidCallback? onTap;
  const _V3HistoryRow({
    required this.item,
    required this.showSeparator,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final negative = item.amountPaise < 0;
    final amount = negative
        ? '$kCoveTrueMinus${_full(item.amount.abs())}'
        : _full(item.amount);
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        _metaLine(item.subtitle),
      ],
    );
    final figure = Text(
      amount,
      style: V3Text.monoAmount.copyWith(
        color: negative ? V3Colors.burnt : V3Colors.ink,
      ),
    );
    return Semantics(
      key: V3SavingsPage.historyRowKey(item.entry.id),
      label: '${item.title}. ${item.subtitle}. $amount.',
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
        constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        decoration: showSeparator
            ? const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
                ),
              )
            : null,
        // At large text the amount goes under the words, so names never
        // break mid-word (V3.6j).
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [words, const SizedBox(height: V3Space.xs), figure],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: V3Space.gridGap),
                  figure,
                ],
              ),
        ),
      ),
    );
  }
}

// =============================================================================
// Day one (`486:35875`)
// =============================================================================

class V3SavingsDayOneBody extends StatelessWidget {
  final VoidCallback onBringIn;
  final VoidCallback onStartSip;
  final VoidCallback onSetGoal;

  const V3SavingsDayOneBody({
    super.key,
    required this.onBringIn,
    required this.onStartSip,
    required this.onSetGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const V3DayOnePicture(V3Art.savings),
        Text(
          'Watch it grow',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'Bring in what you have, then the SIPs that keep it going.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Semantics(
          header: true,
          child: Text('START HERE', style: _capsStyle),
        ),
        const SizedBox(height: V3Space.gridGap),
        _V3DayOneStepCard(
          key: V3SavingsPage.dayOneStepKey(1),
          icon: V3IconKey.folder,
          title: 'Bring in what you have',
          subtitle: 'Mutual funds, FDs, gold. Totals are enough.',
          step: '01',
          onTap: onBringIn,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3DayOneStepCard(
          key: V3SavingsPage.dayOneStepKey(2),
          icon: V3IconKey.repeat,
          title: 'Start a SIP',
          subtitle: 'Cove marks it saved each month.',
          step: '02',
          onTap: onStartSip,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3DayOneStepCard(
          key: V3SavingsPage.dayOneStepKey(3),
          icon: V3IconKey.flag,
          title: 'Set a goal',
          subtitle: 'A trip, a gift, a safety net.',
          step: '03',
          onTap: onSetGoal,
        ),
      ],
    );
  }
}

class _V3DayOneStepCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final String step;
  final VoidCallback onTap;

  const _V3DayOneStepCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.step,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final iconBox = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      child: Center(
        child: V3Icons.of(
          icon,
          size: V3Size.fabIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );
    final badge = Text(step, style: _monoTick.copyWith(color: V3Colors.midText));
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text(subtitle, style: V3Text.small.copyWith(color: V3Colors.graphite)),
      ],
    );
    return V3WidgetCard(
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $step: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: scale > 1.35
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [iconBox, const Spacer(), badge]),
                  const SizedBox(height: V3Space.sm),
                  texts,
                ],
              )
            : Row(
                children: [
                  iconBox,
                  const SizedBox(width: V3Space.cardPadding),
                  Expanded(child: texts),
                  const SizedBox(width: V3Space.sm),
                  badge,
                ],
              ),
      ),
    );
  }
}
