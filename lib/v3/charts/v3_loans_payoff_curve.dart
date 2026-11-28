import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Pure left-to-pay payoff curve chart (`Chart v3/Loans left` `486:10675` in
/// `486:10496` `Cove · Charts and widgets kit`, instantiated on `486:16857` &
/// `486:21381`, and `charts.js` `payoffLine2`).
///
/// Renders:
/// - `1dp` horizontal baseline rule ([V3Colors.line]).
/// - Solid `2.4dp` [V3Colors.ink] curve from index `0` up to [todayIndex].
/// - Dotted `2.4dp` [V3Colors.graphite] curve from [todayIndex] down to the
///   loan-free point at `values.last`.
/// - `1dp` vertical hairline rule under Today ([V3Colors.ink]), ringed Today
///   dot, and `22dp` dark [V3Colors.ink] squircle `'Today'` bubble above it.
/// - Ringed green ([V3Colors.good]) end dot at the loan-free point on the
///   baseline.
/// - Footer labels under the baseline (`"Apr ’26"` left in [V3Colors.graphite],
///   `"Loan-free · Aug ’29"` right in [V3Colors.goodTextOnBg], with inline
///   `SpaceMonoCove` digits per Rule 4).
/// - All figures are caller-supplied parameters; zero data is invented.
class V3LoansPayoffCurve extends StatelessWidget {
  static const ValueKey<String> canvasKey =
      ValueKey<String>('v3_loans_payoff_curve_canvas');
  static const ValueKey<String> footerKey =
      ValueKey<String>('v3_loans_payoff_curve_footer');

  /// Monthly remaining balances from the earliest `firstEmiMonth` through the
  /// household `loanFreeMonth` (`0`).
  final List<num> values;

  /// Index in [values] corresponding to the current month (`today`).
  final int todayIndex;

  /// Label inside the dark squircle pill above the vertical Today hairline.
  final String todayLabel;

  /// Left footer label under the curve (e.g. `"Apr ’26"`).
  final String? startLabel;

  /// Right footer label under the curve (e.g. `"Loan-free · Aug ’29"`).
  final String? endLabel;

  /// Currency symbol used in the screen-reader summary.
  final String currencySymbol;

  /// Halo border colour around the Today dot and green end dot
  /// ([V3Colors.paper] on white cards, [V3Colors.bg] on canvas).
  final Color dotRingColor;

  /// Canvas height for the curve plot (`150dp` [V3Size.loansCurveHeight] in
  /// Figma `486:10681`).
  final double height;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3LoansPayoffCurve({
    super.key,
    required this.values,
    required this.todayIndex,
    this.todayLabel = 'Today',
    this.startLabel,
    this.endLabel,
    this.currencySymbol = '₹',
    this.dotRingColor = V3Colors.paper,
    this.height = V3Size.loansCurveHeight,
    this.semanticLabel,
  });

  String _defaultSemanticLabel() {
    if (values.isEmpty) {
      return 'Left to pay curve: no loans';
    }
    final clampedToday = todayIndex.clamp(0, values.length - 1);
    final todayAmount = formatCoveCurrency(
      values[clampedToday],
      currencySymbol,
      compact: true,
    );
    final parts = <String>[];
    if (startLabel != null && startLabel!.isNotEmpty) {
      parts.add('from $startLabel');
    }
    parts.add('$todayAmount left ${todayLabel.toLowerCase()}');
    if (endLabel != null && endLabel!.isNotEmpty) {
      parts.add('to $endLabel');
    }
    return 'Left to pay curve: ${parts.join(', ')}.';
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);
    final textDirection = Directionality.of(context);

    final startProseStyle =
        V3Text.small.copyWith(color: V3Colors.graphite).withBoldText(boldText);
    final startMonoStyle = V3Text.monoSmall
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
        .withBoldText(boldText);

    final endProseStyle = V3Text.small
        .copyWith(color: V3Colors.goodTextOnBg)
        .withBoldText(boldText);
    final endMonoStyle = V3Text.monoSmall
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.goodTextOnBg)
        .withBoldText(boldText);

    final hasFooter = (startLabel != null && startLabel!.isNotEmpty) ||
        (endLabel != null && endLabel!.isNotEmpty);

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: 1.0,
        builder: (context, progress) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : V3Size.contentDesignWidth - 2 * V3Space.pageMargin;
                  final effectiveHeight = textScale > 1.35
                      ? height + (textScale - 1.0) * V3Space.lg
                      : height;
                  return CustomPaint(
                    key: canvasKey,
                    size: Size(width, effectiveHeight),
                    painter: _V3LoansPayoffCurvePainter(
                      values: values,
                      todayIndex: todayIndex,
                      todayLabel: todayLabel,
                      dotRingColor: dotRingColor,
                      progress: progress,
                      textScaler: textScaler,
                      boldText: boldText,
                      textDirection: textDirection,
                    ),
                  );
                },
              ),
              if (hasFooter) ...[
                const SizedBox(height: V3Space.navPadding),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final availableW = constraints.maxWidth.isFinite
                        ? constraints.maxWidth
                        : V3Size.contentDesignWidth - 2 * V3Space.pageMargin;
                    final shouldWrap =
                        textScale > 1.35 || availableW < 230.0;

                    final Widget? leftWidget =
                        (startLabel != null && startLabel!.isNotEmpty)
                            ? V3InlineMonoText(
                                text: startLabel!,
                                proseStyle: startProseStyle,
                                monoStyle: startMonoStyle,
                              )
                            : null;
                    final Widget? rightWidget =
                        (endLabel != null && endLabel!.isNotEmpty)
                            ? V3InlineMonoText(
                                text: endLabel!,
                                proseStyle: endProseStyle,
                                monoStyle: endMonoStyle,
                                textAlign:
                                    shouldWrap ? TextAlign.left : TextAlign.right,
                              )
                            : null;

                    if (shouldWrap) {
                      return Wrap(
                        key: footerKey,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: V3Space.sm,
                        runSpacing: V3Space.xxs,
                        children: [
                          ?leftWidget,
                          ?rightWidget,
                        ],
                      );
                    }

                    return Row(
                      key: footerKey,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (leftWidget != null)
                          Flexible(child: leftWidget)
                        else
                          const SizedBox.shrink(),
                        if (leftWidget != null && rightWidget != null)
                          const SizedBox(width: V3Space.sm),
                        if (rightWidget != null) Flexible(child: rightWidget),
                      ],
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _V3LoansPayoffCurvePainter extends CustomPainter {
  static const double _kLineStrokeWidth = 2.4;
  static const double _kFutureDotSpacing = 6.0;
  static const double _kFutureDotRadius = 1.2;
  static const double _kDotHaloRadius = 7.5;
  static const double _kDotDiscRadius = 4.5;

  final List<num> values;
  final int todayIndex;
  final String todayLabel;
  final Color dotRingColor;
  final double progress;
  final TextScaler textScaler;
  final bool boldText;
  final TextDirection textDirection;

  const _V3LoansPayoffCurvePainter({
    required this.values,
    required this.todayIndex,
    required this.todayLabel,
    required this.dotRingColor,
    required this.progress,
    required this.textScaler,
    required this.boldText,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || values.isEmpty) return;

    final todayPainter = TextPainter(
      text: TextSpan(
        text: todayLabel,
        style: V3Text.widgetCaps
            .copyWith(
              color: V3Colors.paper,
              letterSpacing: 0,
            )
            .withBoldText(boldText),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    final pillHeight = math.max(
      V3Size.todayPillHeight,
      todayPainter.height + V3Space.navPadding,
    );
    final pillWidth = math.min(
      size.width,
      todayPainter.width + V3Space.pickerGap,
    );

    final plotTop = math.max(
      V3Size.freeStripHeight,
      pillHeight + V3Space.gridGap,
    );
    final baselineY = math.max(
      plotTop + V3Space.md,
      size.height - V3Size.avatarTiny,
    );
    final plotHeight = math.max(16.0, baselineY - plotTop);

    // Inset the right end by 6dp (`V3Space.navPadding`) so the ringed green
    // end dot (`486:10687`) sits cleanly inside `0..size.width`.
    final plotEndX = math.max(1.0, size.width - V3Space.navPadding);

    var maxVal = 0.0;
    for (final v in values) {
      final dv = v.toDouble();
      if (dv.isFinite && dv > maxVal) {
        maxVal = dv;
      }
    }
    if (maxVal <= 0) maxVal = 1.0;

    double xOf(int i) {
      if (values.length <= 1) return plotEndX;
      return (i / (values.length - 1)) * plotEndX;
    }

    double yOf(double val) {
      final norm = (val / maxVal).clamp(0.0, 1.0);
      return baselineY - norm * plotHeight;
    }

    final clampedToday = todayIndex.clamp(0, values.length - 1);
    final tx = xOf(clampedToday);
    final ty = yOf(values[clampedToday].toDouble());

    // 1. Horizontal baseline rule (`1dp` V3Colors.line, `486:10682`).
    canvas.drawLine(
      Offset(0.0, baselineY),
      Offset(plotEndX, baselineY),
      Paint()
        ..color = V3Colors.line
        ..strokeWidth = V3Size.hairline
        ..style = PaintingStyle.stroke,
    );

    // 2. Dotted future curve from `clampedToday` to `values.length - 1` (`486:10683`).
    if (clampedToday < values.length - 1) {
      final futurePath = Path()..moveTo(tx, ty);
      for (var i = clampedToday + 1; i < values.length; i++) {
        futurePath.lineTo(xOf(i), yOf(values[i].toDouble()));
      }
      final dotPaint = Paint()
        ..color = V3Colors.graphite
        ..style = PaintingStyle.fill;

      for (final metric in futurePath.computeMetrics()) {
        final visibleLen = metric.length * progress;
        final safeEnd = math.max(0.0, metric.length - _kDotHaloRadius);
        for (var d = _kFutureDotSpacing;
            d <= visibleLen && d <= safeEnd;
            d += _kFutureDotSpacing) {
          if (d < _kDotHaloRadius) continue;
          final tangent = metric.getTangentForOffset(d);
          if (tangent != null) {
            canvas.drawCircle(tangent.position, _kFutureDotRadius, dotPaint);
          }
        }
      }
    }

    // 3. Solid past curve from `0` to `clampedToday` (`486:10684`).
    if (clampedToday >= 1) {
      final pastPath = Path()..moveTo(xOf(0), yOf(values.first.toDouble()));
      for (var i = 1; i <= clampedToday; i++) {
        pastPath.lineTo(xOf(i), yOf(values[i].toDouble()));
      }
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(
          -_kLineStrokeWidth,
          0.0,
          tx * progress + _kLineStrokeWidth * 2,
          size.height,
        ),
      );
      canvas.drawPath(
        pastPath,
        Paint()
          ..color = V3Colors.ink
          ..strokeWidth = _kLineStrokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
      canvas.restore();
    }

    // 4. Vertical hairline under Today (`486:10685`).
    final ruleTop = ty + _kDotHaloRadius + 0.5;
    if (ruleTop < baselineY) {
      final currentBottom = ruleTop + (baselineY - ruleTop) * progress;
      canvas.drawLine(
        Offset(tx, ruleTop),
        Offset(tx, currentBottom),
        Paint()
          ..color = V3Colors.ink
          ..strokeWidth = V3Size.hairline
          ..style = PaintingStyle.stroke,
      );
    }

    // 5. Ringed green loan-free end dot at `(plotEndX, baselineY)` (`486:10687`).
    if (progress > 0.8) {
      final endY = yOf(values.last.toDouble());
      final endCenter = Offset(plotEndX, endY);
      canvas.drawCircle(
        endCenter,
        _kDotHaloRadius,
        Paint()
          ..color = dotRingColor
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        endCenter,
        _kDotDiscRadius,
        Paint()
          ..color = V3Colors.good
          ..style = PaintingStyle.fill,
      );
    }

    // 6. Ringed dark ink Today dot at `(tx, ty)` (`486:10686`).
    final todayCenter = Offset(tx, ty);
    canvas.drawCircle(
      todayCenter,
      _kDotHaloRadius,
      Paint()
        ..color = dotRingColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      todayCenter,
      _kDotDiscRadius,
      Paint()
        ..color = V3Colors.ink
        ..style = PaintingStyle.fill,
    );

    // 7. Dark ink squircle `'Today'` bubble above `(tx, ty)` (`486:10688`).
    final pillLeft = (tx - pillWidth / 2.0)
        .clamp(0.0, math.max(0.0, size.width - pillWidth))
        .toDouble();
    final pillTop = math.max(
      0.0,
      ty - _kDotHaloRadius - V3Space.sm - pillHeight,
    );
    final pillRect = Rect.fromLTWH(pillLeft, pillTop, pillWidth, pillHeight);
    canvas.drawPath(
      smoothCornerPath(
        pillRect,
        radius: V3Radius.todayPill,
        smoothing: V3Radius.smoothing,
      ),
      Paint()
        ..color = V3Colors.ink
        ..style = PaintingStyle.fill,
    );
    todayPainter.paint(
      canvas,
      Offset(
        pillLeft + (pillWidth - todayPainter.width) / 2.0,
        pillTop + (pillHeight - todayPainter.height) / 2.0,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _V3LoansPayoffCurvePainter oldDelegate) {
    return !listEquals(oldDelegate.values, values) ||
        oldDelegate.todayIndex != todayIndex ||
        oldDelegate.todayLabel != todayLabel ||
        oldDelegate.dotRingColor != dotRingColor ||
        oldDelegate.progress != progress ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.boldText != boldText ||
        oldDelegate.textDirection != textDirection;
  }
}
