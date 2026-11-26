import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Evening `6 PM` to `11 PM` tick timeline with a burnt event pin and a dark
/// `ink` time bubble (`Widget/Next plan` `486:11061` / `486:11480`).
class V3TimeStrip extends StatelessWidget {
  /// Start hour on the 24-hour clock (defaults to `18` = `6 PM`).
  final int startHour;

  /// End hour on the 24-hour clock (defaults to `23` = `11 PM`).
  final int endHour;

  /// Event hour on the 24-hour clock (e.g. `19.0` for `7:00 PM`, `19.5` for `7:30 PM`).
  final double pinHour;

  /// Number of sub-intervals per hour (`6` = one tick every `10` minutes).
  final int ticksPerHour;

  /// Optional override for the time digits inside the dark bubble (e.g. `'7:00'`).
  final String? timeDigitsOverride;

  /// Optional override for the meridiem suffix inside the dark bubble (e.g. `' PM'`).
  final String? meridiemOverride;

  /// Faint tick colour (defaults to [V3Colors.ghost]).
  final Color tickColor;

  /// Event pin colour (defaults to [V3Colors.burnt]).
  final Color pinColor;

  /// Time bubble fill colour (defaults to [V3Colors.ink]).
  final Color bubbleColor;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3TimeStrip({
    super.key,
    required this.pinHour,
    this.startHour = 18,
    this.endHour = 23,
    this.ticksPerHour = 6,
    this.timeDigitsOverride,
    this.meridiemOverride,
    this.tickColor = V3Colors.ghost,
    this.pinColor = V3Colors.burnt,
    this.bubbleColor = V3Colors.ink,
    this.semanticLabel,
  }) : assert(endHour > startHour, 'endHour must be greater than startHour'),
       assert(ticksPerHour >= 1, 'ticksPerHour must be at least 1');

  static (String, String) _formatClock(double hour24) {
    final totalMinutes = (hour24 * 60.0).round();
    final wrappedMinutes = ((totalMinutes % 1440) + 1440) % 1440;
    final h24 = wrappedMinutes ~/ 60;
    final mins = wrappedMinutes % 60;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final meridiem = h24 >= 12 ? ' PM' : ' AM';
    return ('$h12:${mins.toString().padLeft(2, '0')}', meridiem);
  }

  static String _formatHourTick(int hour24, {required bool includeMeridiem}) {
    final wrapped = ((hour24 % 24) + 24) % 24;
    final h12 = wrapped % 12 == 0 ? 12 : wrapped % 12;
    if (!includeMeridiem) return '$h12';
    return '$h12${wrapped >= 12 ? ' PM' : ' AM'}';
  }

  String _defaultSemanticLabel() {
    final (digits, meridiem) = _formatClock(pinHour);
    final shownDigits = timeDigitsOverride ?? digits;
    final shownMeridiem = meridiemOverride ?? meridiem;
    final startStr = _formatHourTick(startHour, includeMeridiem: true);
    final endStr = _formatHourTick(endHour, includeMeridiem: true);
    return 'Plan at $shownDigits$shownMeridiem on timeline from $startStr to $endStr';
  }

  @override
  Widget build(BuildContext context) {
    final spanHours = (endHour - startHour).toDouble();
    final targetFraction = ((pinHour - startHour) / spanHours).clamp(0.0, 1.0);
    final (autoDigits, autoMeridiem) = _formatClock(pinHour);
    final digits = timeDigitsOverride ?? autoDigits;
    final meridiem = meridiemOverride ?? autoMeridiem;
    final textScaler = MediaQuery.textScalerOf(context);
    final boldText = MediaQuery.boldTextOf(context);
    final textDirection = Directionality.of(context);

    // Grow total height smoothly when system text scaling enlarges the bubble
    // and bottom hour labels.
    final scaledExtra = math.max(0.0, textScaler.scale(12.0) - 12.0) * 2.0;

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: targetFraction,
        builder: (context, animatedFraction) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              return CustomPaint(
                size: Size(width, V3Size.timeStripHeight + scaledExtra),
                painter: _V3TimeStripPainter(
                  startHour: startHour,
                  endHour: endHour,
                  ticksPerHour: ticksPerHour,
                  pinFraction: animatedFraction,
                  digits: digits,
                  meridiem: meridiem,
                  tickColor: tickColor,
                  pinColor: pinColor,
                  bubbleColor: bubbleColor,
                  textScaler: textScaler,
                  boldText: boldText,
                  textDirection: textDirection,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _V3TimeStripPainter extends CustomPainter {
  final int startHour;
  final int endHour;
  final int ticksPerHour;
  final double pinFraction;
  final String digits;
  final String meridiem;
  final Color tickColor;
  final Color pinColor;
  final Color bubbleColor;
  final TextScaler textScaler;
  final bool boldText;
  final TextDirection textDirection;

  const _V3TimeStripPainter({
    required this.startHour,
    required this.endHour,
    required this.ticksPerHour,
    required this.pinFraction,
    required this.digits,
    required this.meridiem,
    required this.tickColor,
    required this.pinColor,
    required this.bubbleColor,
    required this.textScaler,
    required this.boldText,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final bubbleTextPainter = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: digits,
            style: V3Text.monoCaps
                .copyWith(
                  color: V3Colors.paper,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0,
                )
                .withBoldText(boldText),
          ),
          TextSpan(
            text: meridiem,
            style: V3Text.tinyCaps
                .copyWith(
                  color: V3Colors.paper,
                  letterSpacing: 0,
                )
                .withBoldText(boldText),
          ),
        ],
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    final bubbleWidth = bubbleTextPainter.width + V3Space.cardPadding;
    final bubbleHeight = math.max(
      V3Size.avatarTiny,
      bubbleTextPainter.height + V3Space.xs,
    );
    const pointerHeight = V3Space.xs;
    final pinTopY = bubbleHeight + pointerHeight;
    final tickTopY = pinTopY + V3Space.navPadding;
    final tickBottomY = tickTopY + V3Size.linkArrow;

    const sideInset = V3Space.navPadding;
    final usableWidth = math.max(1.0, size.width - sideInset * 2.0);
    final pinX = sideInset + pinFraction * usableWidth;

    // 1. Faint 10-minute ticks (14dp high per 486:11068, skipping the burnt pin).
    final totalIntervals = (endHour - startHour) * ticksPerHour;
    final tickPaint = Paint()
      ..color = tickColor
      ..strokeWidth = V3Size.hairline
      ..style = PaintingStyle.stroke;

    for (var i = 0; i <= totalIntervals; i++) {
      final x = sideInset + (i / totalIntervals) * usableWidth;
      if ((x - pinX).abs() < V3Size.timePinStroke) continue;
      canvas.drawLine(
        Offset(x, tickTopY),
        Offset(x, tickBottomY),
        tickPaint,
      );
    }

    // 2. Burnt vertical event pin (20dp outer span per 486:11098, round caps inset
    //    so top and bottom land flush at pinTopY and tickBottomY).
    const halfPinCap = V3Size.timePinStroke / 2.0;
    final pinPaint = Paint()
      ..color = pinColor
      ..strokeWidth = V3Size.timePinStroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(pinX, pinTopY + halfPinCap),
      Offset(pinX, tickBottomY - halfPinCap),
      pinPaint,
    );

    // 3. Dark ink squircle bubble + downward pointer tip centred over pinX.
    final bubbleLeft = (pinX - bubbleWidth / 2.0)
        .clamp(0.0, math.max(0.0, size.width - bubbleWidth))
        .toDouble();
    final bubbleRect = Rect.fromLTWH(bubbleLeft, 0.0, bubbleWidth, bubbleHeight);
    final bubblePaint = Paint()
      ..color = bubbleColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(
      smoothCornerPath(
        bubbleRect,
        radius: V3Radius.timeBubble,
        smoothing: V3Radius.smoothing,
      ),
      bubblePaint,
    );

    final tipHalfWidth = V3Space.xs;
    final clampedTipX = pinX.clamp(
      bubbleLeft + V3Radius.timeBubble,
      bubbleLeft + bubbleWidth - V3Radius.timeBubble,
    );
    final pointerPath = Path()
      ..moveTo(clampedTipX - tipHalfWidth, bubbleHeight - 0.5)
      ..lineTo(clampedTipX + tipHalfWidth, bubbleHeight - 0.5)
      ..lineTo(pinX, bubbleHeight + pointerHeight)
      ..close();
    canvas.drawPath(pointerPath, bubblePaint);

    bubbleTextPainter.paint(
      canvas,
      Offset(
        bubbleLeft + (bubbleWidth - bubbleTextPainter.width) / 2.0,
        (bubbleHeight - bubbleTextPainter.height) / 2.0,
      ),
    );

    // 4. Hour labels underneath (first hour includes AM/PM, e.g. '6 PM').
    final hourCount = endHour - startHour;
    final labelTopY = tickBottomY + V3Space.xs;
    var previousRight = -double.infinity;

    for (var k = 0; k <= hourCount; k++) {
      final hour = startHour + k;
      final wrapped = ((hour % 24) + 24) % 24;
      final h12 = wrapped % 12 == 0 ? 12 : wrapped % 12;
      final suffix = k == 0 ? (wrapped >= 12 ? ' PM' : ' AM') : '';

      final hourPainter = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$h12',
              style: V3Text.monoCaps
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0,
                    color: V3Colors.midText,
                  )
                  .withBoldText(boldText),
            ),
            if (suffix.isNotEmpty)
              TextSpan(
                text: suffix,
                style: V3Text.tinyCaps
                    .copyWith(
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                      color: V3Colors.midText,
                    )
                    .withBoldText(boldText),
              ),
          ],
        ),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();

      final anchorX = sideInset + (k / hourCount) * usableWidth;
      final desiredLeft = (anchorX - hourPainter.width / 2.0)
          .clamp(0.0, math.max(0.0, size.width - hourPainter.width))
          .toDouble();
      if (desiredLeft < previousRight + V3Space.xxs && k != hourCount) {
        continue;
      }
      hourPainter.paint(canvas, Offset(desiredLeft, labelTopY));
      previousRight = desiredLeft + hourPainter.width;
    }
  }

  @override
  bool shouldRepaint(covariant _V3TimeStripPainter oldDelegate) {
    return oldDelegate.startHour != startHour ||
        oldDelegate.endHour != endHour ||
        oldDelegate.ticksPerHour != ticksPerHour ||
        oldDelegate.pinFraction != pinFraction ||
        oldDelegate.digits != digits ||
        oldDelegate.meridiem != meridiem ||
        oldDelegate.tickColor != tickColor ||
        oldDelegate.pinColor != pinColor ||
        oldDelegate.bubbleColor != bubbleColor ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.boldText != boldText ||
        oldDelegate.textDirection != textDirection;
  }
}
