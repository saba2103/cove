import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

enum _V3ArcGaugeMode {
  goal,
  spend,
}

/// Wide shallow circular-chord arc gauge (`V3.0d`) with two Figma variants:
///
/// 1. Default [V3ArcGauge] — `Widget/Goals` (`486:11155` inside `Home`
///    `486:11462` and `Charts and widgets kit` `486:10496`): filled progress
///    segment, optional next-instalment notch, optional centre readout, and
///    left/right endpoint captions.
/// 2. [V3ArcGauge.spend] — `Chart v3/Spent arc` (`486:10576`, `486:13483`,
///    `486:14563`, `wave1.js:215-235`): outer dotted guide arc with ghost end
///    dots, four pre-month radial ticks, solid `ink` month-pace arc with soft
///    drop shadow, `burnt` overrun arc past the depletion day, `Today` dot +
///    radial tick, dashed `Days left` outer arc, and non-overlapping `1 <Mon>`,
///    `Today`, and `Runs out` / `Ran out` / `Lasts till` labels.
class V3ArcGauge extends StatelessWidget {
  final _V3ArcGaugeMode _mode;

  /// Share filled (`0.0` to `1.0`) in goal mode.
  final double progress;

  /// Optional share (`0.0` to `1.0`) where the next instalment lands, splitting
  /// the background track with a small gap (`486:11155`).
  final double? nextShare;

  /// Left caption label (e.g. `'Goal'`).
  final String leftLabel;

  /// Optional left mono value beneath [leftLabel] (e.g. `'₹40,000'`).
  final String? leftValue;

  /// Right caption label (e.g. `'By when'`).
  final String rightLabel;

  /// Optional right value beneath [rightLabel] (e.g. `'Jan 2027'`).
  final String? rightValue;

  /// Optional centre readout nestled under the crown of the arc (e.g. `CoveAmount`).
  final Widget? center;

  /// Optional plain text figure used for default spoken semantics when [center] is a widget.
  final String? centerSemanticValue;

  /// Filled arc colour in goal mode (defaults to [V3Colors.good]).
  final Color fillColor;

  /// Unfilled track colour in goal mode (defaults to [V3Colors.line]).
  final Color trackColor;

  /// Calendar days in the month (`28..31`) in spend mode.
  final int daysInMonth;

  /// Current day of the month (`1..daysInMonth`) in spend mode.
  final int currentDay;

  /// Three-letter English month abbreviation (`'Oct'`, `'Jun'`, `'Nov'`) in spend mode.
  final String monthShort;

  /// Day (`1..daysInMonth`) on which the budget runs out or ran out (`null`
  /// when spending lasts through [daysInMonth]).
  final int? depletionDay;

  /// True when total spend exceeds the monthly budget (`486:14549`).
  final bool isOverBudget;

  /// Whether to render the `Today` marker and dashed `Days left` arc (`false`
  /// for completed past months).
  final bool showToday;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3ArcGauge({
    super.key,
    required this.progress,
    required this.leftLabel,
    required this.rightLabel,
    this.nextShare,
    this.leftValue,
    this.rightValue,
    this.center,
    this.centerSemanticValue,
    this.fillColor = V3Colors.good,
    this.trackColor = V3Colors.line,
    this.semanticLabel,
  })  : _mode = _V3ArcGaugeMode.goal,
        daysInMonth = 30,
        currentDay = 1,
        monthShort = '',
        depletionDay = null,
        isOverBudget = false,
        showToday = false;

  /// Spends budget-card month-pace arc (`Chart v3/Spent arc`, `486:10576`,
  /// `486:13483`, `486:14563`).
  const V3ArcGauge.spend({
    super.key,
    required this.daysInMonth,
    required this.currentDay,
    required this.monthShort,
    this.depletionDay,
    this.isOverBudget = false,
    this.showToday = true,
    this.semanticLabel,
  })  : _mode = _V3ArcGaugeMode.spend,
        progress = 0.0,
        nextShare = null,
        leftLabel = '',
        leftValue = null,
        rightLabel = '',
        rightValue = null,
        center = null,
        centerSemanticValue = null,
        fillColor = V3Colors.ink,
        trackColor = V3Colors.line;

  String _defaultGoalSemanticLabel() {
    final pct = (progress.clamp(0.0, 1.0) * 100.0).round();
    final head = centerSemanticValue != null
        ? '$centerSemanticValue, $pct percent'
        : '$pct percent filled';
    final leftPart = leftValue != null ? '$leftLabel $leftValue' : leftLabel;
    final rightPart =
        rightValue != null ? '$rightLabel $rightValue' : rightLabel;
    return '$head. $leftPart. $rightPart';
  }

  String _defaultSpendSemanticLabel() {
    final safeDim = math.max(1, daysInMonth);
    final safeDay = currentDay.clamp(1, safeDim);
    final todayClause = showToday ? 'Today is $safeDay $monthShort, ' : '';
    if (isOverBudget) {
      final ranOut = (depletionDay ?? safeDay).clamp(1, safeDim);
      return '${todayClause}budget ran out on $ranOut $monthShort';
    }
    if (depletionDay != null) {
      final runsOut = depletionDay!.clamp(1, safeDim);
      return '${todayClause}at this pace budget runs out on $runsOut $monthShort';
    }
    return '${todayClause}on pace to last till $safeDim $monthShort';
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == _V3ArcGaugeMode.spend) {
      return _buildSpendArc(context);
    }
    return _buildGoalArc(context);
  }

  Widget _buildGoalArc(BuildContext context) {
    final clampedTarget = progress.clamp(0.0, 1.0);
    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultGoalSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: clampedTarget,
        builder: (context, animatedProgress) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : V3Size.contentDesignWidth;
                  // Match Figma 486:11155 proportion (sagitta 54 at W=321),
                  // capped gently on wide viewports so the arch stays sleek.
                  final sagitta =
                      (width * (54.0 / 321.0)).clamp(36.0, 60.0);
                  final arcBoxHeight = sagitta + V3Space.cardPadding;

                  return SizedBox(
                    width: width,
                    height: arcBoxHeight,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _V3ArcGaugePainter(
                              progress: animatedProgress,
                              nextShare: nextShare?.clamp(0.0, 1.0),
                              sagitta: sagitta,
                              fillColor: fillColor,
                              trackColor: trackColor,
                            ),
                          ),
                        ),
                        if (center != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: V3Space.xxs),
                            child: center,
                          ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: V3Space.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ArcEndpointColumn(
                      label: leftLabel,
                      value: leftValue,
                      alignEnd: false,
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: _ArcEndpointColumn(
                      label: rightLabel,
                      value: rightValue,
                      alignEnd: true,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSpendArc(BuildContext context) {
    final safeDim = math.max(2, daysInMonth);
    final safeDay = currentDay.clamp(1, safeDim);
    final safeDepletion = depletionDay?.clamp(1, safeDim);
    double dayToT(int d) => ((d - 1) / (safeDim - 1)).clamp(0.0, 1.0);

    final nowT = showToday ? dayToT(safeDay) : 1.0;
    final endT = safeDepletion != null ? dayToT(safeDepletion) : 1.0;
    final targetSweep = isOverBudget ? math.max(endT, nowT) : endT;

    final textScaler = MediaQuery.textScalerOf(context);
    final boldText = MediaQuery.boldTextOf(context);
    final textScale = textScaler.scale(1.0).clamp(0.85, 2.5);

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSpendSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: targetSweep,
        builder: (context, animatedSweep) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              final k = (width / V3Size.contentDesignWidth).clamp(0.72, 1.2);
              final sagitta = (56.0 * k).clamp(38.0, 62.0);
              final outerDr = 20.0 * k;
              final apexY = outerDr + V3Space.xs;
              // Reserve space for the shallow chord plus 2-line status labels
              // below, expanding smoothly when OS text scaling > 1.0x.
              final labelAllowance =
                  38.0 * textScale + (textScale > 1.35 ? 24.0 : 0.0);
              final canvasHeight = apexY + sagitta + labelAllowance;

              return SizedBox(
                width: width,
                height: canvasHeight,
                child: CustomPaint(
                  painter: _V3SpendArcPainter(
                    daysInMonth: safeDim,
                    currentDay: safeDay,
                    monthShort: monthShort,
                    depletionDay: safeDepletion,
                    isOverBudget: isOverBudget,
                    showToday: showToday,
                    nowT: nowT,
                    endT: endT,
                    animatedSweep: animatedSweep.clamp(0.0, 1.0),
                    scaleFactor: k,
                    sagitta: sagitta,
                    outerDr: outerDr,
                    apexY: apexY,
                    textScaler: textScaler,
                    boldText: boldText,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ArcEndpointColumn extends StatelessWidget {
  final String label;
  final String? value;
  final bool alignEnd;

  const _ArcEndpointColumn({
    required this.label,
    required this.value,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    final align = alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final textAlign = alignEnd ? TextAlign.right : TextAlign.left;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          textAlign: textAlign,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        if (value != null) ...[
          const SizedBox(height: V3Space.xxs),
          Text(
            value!,
            textAlign: textAlign,
            style: V3Text.monoRow.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ],
    );
  }
}

class _V3ArcGaugePainter extends CustomPainter {
  final double progress;
  final double? nextShare;
  final double sagitta;
  final Color fillColor;
  final Color trackColor;

  const _V3ArcGaugePainter({
    required this.progress,
    required this.nextShare,
    required this.sagitta,
    required this.fillColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeInset = V3Size.arcFillStroke / 2.0 + 1.0;
    final chordWidth = math.max(16.0, size.width - strokeInset * 2.0);
    final s = math.max(8.0, sagitta);
    const topY = strokeInset + V3Space.xs;
    final r = (chordWidth * chordWidth / 4.0 + s * s) / (2.0 * s);
    final cx = size.width / 2.0;
    final cy = topY + r;

    final startAngle = math.atan2(topY + s - cy, -chordWidth / 2.0);
    final endAngle = math.atan2(topY + s - cy, chordWidth / 2.0);
    final totalSweep = endAngle - startAngle;
    final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: r);

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = V3Size.arcTrackStroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const notchGap = 0.016;
    final fn = nextShare;
    if (fn != null && fn > notchGap && fn < 1.0 - notchGap) {
      final firstEnd = math.max(0.0, fn - notchGap);
      final secondStart = math.min(1.0, fn + notchGap);
      if (firstEnd > 0) {
        canvas.drawArc(
          arcRect,
          startAngle,
          totalSweep * firstEnd,
          false,
          trackPaint,
        );
      }
      if (secondStart < 1.0) {
        canvas.drawArc(
          arcRect,
          startAngle + totalSweep * secondStart,
          totalSweep * (1.0 - secondStart),
          false,
          trackPaint,
        );
      }
    } else {
      canvas.drawArc(arcRect, startAngle, totalSweep, false, trackPaint);
    }

    if (progress > 0.0) {
      final fillPaint = Paint()
        ..color = fillColor
        ..strokeWidth = V3Size.arcFillStroke
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        arcRect,
        startAngle,
        totalSweep * progress.clamp(0.0, 1.0),
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _V3ArcGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.nextShare != nextShare ||
        oldDelegate.sagitta != sagitta ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class _V3SpendArcPainter extends CustomPainter {
  final int daysInMonth;
  final int currentDay;
  final String monthShort;
  final int? depletionDay;
  final bool isOverBudget;
  final bool showToday;
  final double nowT;
  final double endT;
  final double animatedSweep;
  final double scaleFactor;
  final double sagitta;
  final double outerDr;
  final double apexY;
  final TextScaler textScaler;
  final bool boldText;

  const _V3SpendArcPainter({
    required this.daysInMonth,
    required this.currentDay,
    required this.monthShort,
    required this.depletionDay,
    required this.isOverBudget,
    required this.showToday,
    required this.nowT,
    required this.endT,
    required this.animatedSweep,
    required this.scaleFactor,
    required this.sagitta,
    required this.outerDr,
    required this.apexY,
    required this.textScaler,
    required this.boldText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    if (w <= 0) return;

    // Match Figma 486:13483 / wave1.js:216 (W=353, c=273 -> 40dp side inset, sg=56).
    final chord = math.max(110.0, w - 80.0 * scaleFactor);
    final s = math.max(12.0, sagitta);
    final r = (chord * chord / 4.0 + s * s) / (2.0 * s);
    final cx = w / 2.0;
    final cy = apexY + r;
    final th = math.asin((chord / 2.0 / r).clamp(-1.0, 1.0));

    Offset pointAt(double t, double radius) {
      final f = -th + 2.0 * th * t;
      return Offset(cx + radius * math.sin(f), cy - radius * math.cos(f));
    }

    double angleAt(double t) => -math.pi / 2.0 - th + 2.0 * th * t;

    void drawSolidArc(
      double t0,
      double t1,
      double radius,
      Paint paint, {
      Offset shift = Offset.zero,
    }) {
      if (t1 <= t0) return;
      final rect = Rect.fromCircle(center: Offset(cx, cy) + shift, radius: radius);
      canvas.drawArc(
        rect,
        angleAt(t0),
        2.0 * th * (t1 - t0),
        false,
        paint,
      );
    }

    // 1. Outer dotted guide arc (`t = -0.08..1.08` at `R + 20`) + 6dp ghost end dots.
    final rOuter = r + outerDr;
    final outerArcLen = rOuter * (2.0 * th * 1.16);
    final dotCount = math.max(12, (outerArcLen / 4.5).round());
    final guideDotPaint = Paint()
      ..color = V3Colors.line
      ..style = PaintingStyle.fill;
    for (var i = 1; i < dotCount; i++) {
      final t = -0.08 + 1.16 * (i / dotCount);
      canvas.drawCircle(pointAt(t, rOuter), 0.75, guideDotPaint);
    }
    final ghostDotPaint = Paint()
      ..color = V3Colors.ghost
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pointAt(-0.08, rOuter), 3.0, ghostDotPaint);
    canvas.drawCircle(pointAt(1.08, rOuter), 3.0, ghostDotPaint);

    // 2. Four pre-month radial ticks (`t = -0.06, -0.045, -0.03, -0.015`).
    const preTicks = <(double, Color)>[
      (-0.06, V3Colors.line),
      (-0.045, V3Colors.line),
      (-0.03, V3Colors.ghost),
      (-0.015, V3Colors.mid),
    ];
    final tickInner = r + 2.0 * scaleFactor;
    final tickOuter = r + 11.0 * scaleFactor;
    for (final (tt, col) in preTicks) {
      final tickPaint = Paint()
        ..color = col
        ..strokeWidth = V3Size.iconStroke
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(pointAt(tt, tickInner), pointAt(tt, tickOuter), tickPaint);
    }

    // 3. Solid ink month-pace arc (`0 -> endT`) with soft drop shadow (`dy: 6, sigma: 5`).
    final inkEndT = math.min(animatedSweep, endT);
    if (inkEndT > 0.001) {
      final shadowPaint = Paint()
        ..color = V3Colors.ink.withValues(alpha: 0.14)
        ..strokeWidth = V3Size.ringStroke
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);
      drawSolidArc(
        0.0,
        inkEndT,
        r,
        shadowPaint,
        shift: const Offset(0.0, V3Space.navPadding),
      );

      final inkArcPaint = Paint()
        ..color = V3Colors.ink
        ..strokeWidth = V3Size.timePinStroke
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      drawSolidArc(0.0, inkEndT, r, inkArcPaint);
    }

    // 4. Over-budget burnt segment (`endT -> nowT`, 486:14549).
    if (isOverBudget && animatedSweep > endT && nowT > endT) {
      final burntEndT = math.min(animatedSweep, nowT);
      final burntArcPaint = Paint()
        ..color = V3Colors.burnt
        ..strokeWidth = V3Size.timePinStroke
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      drawSolidArc(endT, burntEndT, r, burntArcPaint);
    }

    // 5. Dashed `Days left` outer arc (`nowT + 0.012 -> 1.08` at `R + 11`).
    if (showToday && nowT < 1.0) {
      final rDash = r + 11.0 * scaleFactor;
      final startA = angleAt(nowT + 0.012);
      final endA = angleAt(1.08);
      if (endA > startA) {
        final dashAngle = 4.0 / rDash;
        final gapAngle = 5.0 / rDash;
        final dashRect = Rect.fromCircle(center: Offset(cx, cy), radius: rDash);
        final dashPaint = Paint()
          ..color = (!isOverBudget && depletionDay != null)
              ? V3Colors.burnt
              : V3Colors.midMark
          ..strokeWidth = V3Size.iconStroke
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        var a = startA;
        while (a < endA) {
          final seg = math.min(dashAngle, endA - a);
          if (seg > 0.0) {
            canvas.drawArc(dashRect, a, seg, false, dashPaint);
          }
          a += dashAngle + gapAngle;
        }
      }
    }

    // 6. Start dot (`7dp` ink) and depletion/end dot (`7dp` burnt or ink).
    final inkDotPaint = Paint()
      ..color = V3Colors.ink
      ..style = PaintingStyle.fill;
    final burntDotPaint = Paint()
      ..color = V3Colors.burnt
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pointAt(0.0, r), 3.5, inkDotPaint);
    canvas.drawCircle(
      pointAt(endT, r),
      3.5,
      depletionDay != null ? burntDotPaint : inkDotPaint,
    );

    // 7. `Today` radial tick (`R + 6 .. R + 17`) + `13dp` ink dot with `2.5dp` paper ring.
    if (showToday) {
      final todayTickPaint = Paint()
        ..color = V3Colors.ink
        ..strokeWidth = V3Size.iconStroke
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        pointAt(nowT, r + 6.0 * scaleFactor),
        pointAt(nowT, r + 17.0 * scaleFactor),
        todayTickPaint,
      );
      final todayCenter = pointAt(nowT, r);
      final ringPaint = Paint()
        ..color = V3Colors.paper
        ..style = PaintingStyle.fill;
      canvas.drawCircle(todayCenter, 7.75, ringPaint);
      canvas.drawCircle(todayCenter, 5.5, inkDotPaint);
    }

    // 8. Labels (`1 <Mon>`, `Today`, and 2-line `Runs out` / `Ran out` / `Lasts till`),
    //    using >= 12dp tokens and guaranteeing zero horizontal overlap.
    _paintLabels(
      canvas: canvas,
      size: size,
      startPt: pointAt(0.0, r),
      todayPt: pointAt(nowT, r),
      endPt: pointAt(endT, r),
    );
  }

  void _paintLabels({
    required Canvas canvas,
    required Size size,
    required Offset startPt,
    required Offset todayPt,
    required Offset endPt,
  }) {
    final w = size.width;
    const edgePad = V3Space.sm;

    final startWordStyle = V3Text.tinyCaps
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          height: 1.2,
          color: V3Colors.midText,
        )
        .withBoldText(boldText);
    final startMonoStyle = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
          height: 1.2,
          color: V3Colors.midText,
        )
        .withBoldText(boldText);

    final todayStyle = V3Text.tinyCaps
        .copyWith(
          letterSpacing: 0.0,
          height: 1.25,
          color: V3Colors.ink,
        )
        .withBoldText(boldText);

    final statusColor = (isOverBudget || depletionDay != null)
        ? V3Colors.burnt
        : V3Colors.goodText;
    final statusWordStyle = V3Text.tinyCaps
        .copyWith(
          letterSpacing: 0.0,
          height: 1.2,
          color: statusColor,
        )
        .withBoldText(boldText);
    final statusMonoStyle = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          height: 1.2,
          color: statusColor,
        )
        .withBoldText(boldText);

    final statusLine1 = isOverBudget
        ? 'Ran out'
        : (depletionDay != null ? 'Runs out' : 'Lasts till');
    final statusDay = depletionDay ?? daysInMonth;

    // Right-align end status when over budget (`486:14549`) or at month end (`1.0`).
    final endAlignRight = isOverBudget || depletionDay == null;
    final endPainter = TextPainter(
      text: TextSpan(
        style: statusWordStyle,
        children: [
          TextSpan(text: '$statusLine1\n'),
          TextSpan(text: '$statusDay', style: statusMonoStyle),
          TextSpan(text: ' $monthShort'),
        ],
      ),
      textAlign: endAlignRight ? TextAlign.right : TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: math.max(64.0, w - edgePad * 2));

    TextPainter? todayPainter;
    if (showToday) {
      todayPainter = TextPainter(
        text: TextSpan(text: 'Today', style: todayStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout(maxWidth: math.max(48.0, w - edgePad * 2));
    }

    // Hide `1 <Mon>` when `Today` sits on days 1..3 so they never collide.
    final showStartLabel = !(showToday && currentDay <= 3);
    TextPainter? startPainter;
    if (showStartLabel) {
      startPainter = TextPainter(
        text: TextSpan(
          style: startWordStyle,
          children: [
            TextSpan(text: '1', style: startMonoStyle),
            TextSpan(text: ' $monthShort'),
          ],
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout(maxWidth: math.max(48.0, w - edgePad * 2));
    }

    double clampX(double raw, double labelW) {
      final maxLeft = math.max(edgePad, w - labelW - edgePad);
      return raw.clamp(edgePad, maxLeft);
    }

    double startRightEdge = edgePad;
    if (startPainter != null) {
      final sx = clampX(startPt.dx - startPainter.width * 0.35, startPainter.width);
      final sy = math.min(
        size.height - startPainter.height,
        startPt.dy + V3Space.sheetTopPadding,
      );
      startPainter.paint(canvas, Offset(sx, math.max(0.0, sy)));
      startRightEdge = sx + startPainter.width;
    }

    // Compute initial x/y for Today and End status, then separate if close.
    var endX = endAlignRight
        ? clampX(
            endPt.dx + (isOverBudget ? -V3Space.xs : V3Space.navPadding) - endPainter.width,
            endPainter.width,
          )
        : clampX(endPt.dx - endPainter.width / 2.0, endPainter.width);
    var endY = endPt.dy + (isOverBudget ? V3Space.sm : V3Space.sheetTopPadding);

    if (todayPainter != null) {
      var tx = clampX(
        todayPt.dx - todayPainter.width / 2.0 + (isOverBudget ? V3Space.xs : 0.0),
        todayPainter.width,
      );
      var ty = todayPt.dy + V3Space.gridGap;

      // Keep Today clear of `1 <Mon>` on early days (e.g. 4..6 Oct).
      if (startPainter != null && tx < startRightEdge + V3Space.navPadding) {
        tx = clampX(startRightEdge + V3Space.navPadding, todayPainter.width);
      }

      const minGap = V3Space.sm;
      final overlapsHorizontally =
          tx < endX + endPainter.width + minGap &&
          endX < tx + todayPainter.width + minGap;

      if (overlapsHorizontally) {
        if (isOverBudget) {
          // Over budget: `Ran out <d>` sits left of `Today` (`486:14549`).
          final shiftedEnd = tx - minGap - endPainter.width;
          if (shiftedEnd >= startRightEdge + V3Space.xs) {
            endX = shiftedEnd;
          } else {
            final shiftedToday = endX + endPainter.width + minGap;
            if (shiftedToday + todayPainter.width <= w - edgePad) {
              tx = shiftedToday;
            } else {
              endY = math.max(endY, ty + todayPainter.height + V3Space.xxs);
            }
          }
        } else {
          // Not over budget: `Today` sits left of `Runs out` / `Lasts till`.
          final shiftedToday = endX - minGap - todayPainter.width;
          if (shiftedToday >= startRightEdge + V3Space.xs) {
            tx = shiftedToday;
          } else {
            final shiftedEnd = tx + todayPainter.width + minGap;
            if (shiftedEnd + endPainter.width <= w - edgePad) {
              endX = shiftedEnd;
            } else {
              endY = math.max(endY, ty + todayPainter.height + V3Space.xxs);
            }
          }
        }
      }

      ty = math.min(size.height - todayPainter.height, math.max(0.0, ty));
      todayPainter.paint(canvas, Offset(tx, ty));
    }

    endY = math.min(size.height - endPainter.height, math.max(0.0, endY));
    endPainter.paint(canvas, Offset(endX, endY));
  }

  @override
  bool shouldRepaint(covariant _V3SpendArcPainter oldDelegate) {
    return oldDelegate.daysInMonth != daysInMonth ||
        oldDelegate.currentDay != currentDay ||
        oldDelegate.monthShort != monthShort ||
        oldDelegate.depletionDay != depletionDay ||
        oldDelegate.isOverBudget != isOverBudget ||
        oldDelegate.showToday != showToday ||
        oldDelegate.nowT != nowT ||
        oldDelegate.endT != endT ||
        oldDelegate.animatedSweep != animatedSweep ||
        oldDelegate.scaleFactor != scaleFactor ||
        oldDelegate.sagitta != sagitta ||
        oldDelegate.outerDr != outerDr ||
        oldDelegate.apexY != apexY ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.boldText != boldText;
  }
}
