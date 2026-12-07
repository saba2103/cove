import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// One cascading slice inside [V3SplitBars] (`486:12096` `Where the income went`
/// on `Money` `486:12083` and `Loans by kind` in `money.js`).
@immutable
class V3SplitBarItem {
  /// Category or bucket label (rendered uppercase on the right of the rule).
  final String label;

  /// Numeric figure for this slice (formatted via [formatCoveCurrency] in
  /// short `K`/`L` notation unless [captionOverride] is supplied).
  final num amount;

  /// Colour for the `2dp` vertical lines (`5dp` apart) beneath this slice's rule.
  final Color barColor;

  /// Optional colour for the `1dp` horizontal rule (defaults to [barColor]).
  final Color? ruleColor;

  /// Optional accessible text colour for the mono caption (defaults to [barColor]).
  final Color? amountColor;

  /// Optional text colour for the uppercase label (defaults to [V3Colors.graphite]).
  final Color? labelColor;

  /// Optional pre-formatted mono caption (when displaying non-currency counts).
  final String? captionOverride;

  const V3SplitBarItem({
    required this.label,
    required this.amount,
    required this.barColor,
    this.ruleColor,
    this.amountColor,
    this.labelColor,
    this.captionOverride,
  });
}

/// Cascading `"where the income went"` staircase chart (`486:12096` inside
/// `Money` `486:12083` and `Charts and widgets kit` `486:10496`).
///
/// Each item sits one `42dp` ([V3Size.splitBarsStep]) step lower and starts at
/// the cumulative horizontal offset of preceding slices:
/// - Mono figure caption at the left edge of the rule (`SpaceMonoCove`).
/// - Uppercase label aligned to the right margin (`Urbanist` `tinyCaps`).
/// - `1dp` horizontal rule from the staircase offset to the right edge.
/// - `2dp` vertical lines with a `3dp` gap (`5dp` pitch, change 12) dropping
///   from `6dp` below the rule to the shared baseline across the slice's width.
class V3SplitBars extends StatelessWidget {
  final List<V3SplitBarItem> items;

  /// Optional explicit denominator (defaults to the sum of positive [items]).
  final num? total;

  /// Currency symbol used when formatting [V3SplitBarItem.amount].
  final String currencySymbol;

  /// Whether amounts render in v3 short `K`/`L` mode (`true` per Rule 3 for charts).
  final bool compactAmounts;

  /// Vertical step per tier (defaults to [V3Size.splitBarsStep] `42dp`).
  final double stepHeight;

  /// Height of the bottom-most tier (`40dp` in Figma `486:12194`, giving `208dp`
  /// total for 5 tiers: `4 * 42 + 40`).
  final double bottomTierHeight;

  /// Optional spoken prefix (e.g. `'Where the income went'`) for semantics.
  final String semanticTitle;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3SplitBars({
    super.key,
    required this.items,
    this.total,
    this.currencySymbol = '₹',
    this.compactAmounts = true,
    this.stepHeight = V3Size.splitBarsStep,
    this.bottomTierHeight = V3Size.iconPlate,
    this.semanticTitle = 'Where the income went',
    this.semanticLabel,
  });

  String _formatCaption(V3SplitBarItem item) {
    if (item.captionOverride != null) return item.captionOverride!;
    return formatCoveCurrency(
      item.amount,
      currencySymbol,
      compact: compactAmounts,
    );
  }

  String _defaultSemanticLabel() {
    if (items.isEmpty) return '$semanticTitle: no items';
    final shares = largestRemainderShares(
      items.map((e) => math.max<num>(0, e.amount)).toList(),
    );
    final parts = <String>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      parts.add('${item.label} ${_formatCaption(item)} (${shares[i]}%)');
    }
    return '$semanticTitle: ${parts.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Semantics(
        container: true,
        label: semanticLabel ?? _defaultSemanticLabel(),
        child: const SizedBox.shrink(),
      );
    }

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final textDirection = Directionality.of(context);
    final isScaled = textScale > 1.0;

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: 1.0,
        builder: (context, progress) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              final resolvedItems = items
                  .map(
                    (item) => _ResolvedSplitItem(
                      label: item.label.toUpperCase(),
                      caption: _formatCaption(item),
                      amount: math.max<double>(0.0, item.amount.toDouble()),
                      barColor: item.barColor,
                      ruleColor: item.ruleColor ?? item.barColor,
                      amountColor: item.amountColor ?? item.barColor,
                      labelColor: item.labelColor ?? V3Colors.graphite,
                    ),
                  )
                  .toList(growable: false);

              final double effectiveStepHeight;
              final double effectiveRuleOffset;
              final double totalHeight;
              var anyNeedsStack = false;
              if (!isScaled) {
                for (final item in resolvedItems) {
                  final amtP = TextPainter(
                    text: TextSpan(
                      text: item.caption,
                      style: V3Text.monoRow.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    textDirection: textDirection,
                    textScaler: textScaler,
                    maxLines: 1,
                  )..layout(maxWidth: width);
                  final lblP = TextPainter(
                    text: TextSpan(
                      text: item.label,
                      style: V3Text.tinyCaps,
                    ),
                    textDirection: textDirection,
                    textScaler: textScaler,
                    maxLines: 1,
                  )..layout(maxWidth: width);
                  if (amtP.width + V3Space.sm + lblP.width > width) {
                    anyNeedsStack = true;
                    break;
                  }
                }
              }
              if (!isScaled && !anyNeedsStack) {
                effectiveStepHeight = stepHeight;
                effectiveRuleOffset = V3Size.todayPillHeight;
                totalHeight =
                    (items.length - 1) * stepHeight + bottomTierHeight;
              } else {
                var maxHeaderHeight = 0.0;
                for (final item in resolvedItems) {
                  final amtP = TextPainter(
                    text: TextSpan(
                      text: item.caption,
                      style: V3Text.monoRow.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    textDirection: textDirection,
                    textScaler: textScaler,
                    maxLines: 1,
                  )..layout(maxWidth: width);
                  final lblP = TextPainter(
                    text: TextSpan(
                      text: item.label,
                      style: V3Text.tinyCaps,
                    ),
                    textDirection: textDirection,
                    textScaler: textScaler,
                    maxLines: 1,
                  )..layout(maxWidth: width);
                  final stacked =
                      amtP.width + V3Space.sm + lblP.width > width;
                  final h = stacked
                      ? amtP.height + V3Space.xxs + lblP.height
                      : math.max(amtP.height, lblP.height);
                  if (h > maxHeaderHeight) {
                    maxHeaderHeight = h;
                  }
                }
                effectiveRuleOffset = maxHeaderHeight + V3Space.xs;
                effectiveStepHeight = math.max(
                  stepHeight,
                  effectiveRuleOffset + V3Space.md,
                );
                final effectiveBottomTier = math.max(
                  bottomTierHeight,
                  effectiveRuleOffset + V3Space.gridGap + V3Space.navPadding,
                );
                totalHeight = (items.length - 1) * effectiveStepHeight +
                    effectiveBottomTier;
              }

              return RepaintBoundary(
                child: CustomPaint(
                  size: Size(width, totalHeight),
                  painter: _V3SplitBarsPainter(
                    items: resolvedItems,
                    explicitTotal: total?.toDouble(),
                    progress: progress,
                    stepHeight: effectiveStepHeight,
                    ruleOffset: effectiveRuleOffset,
                    isScaled: isScaled,
                    textScaler: textScaler,
                    textDirection: textDirection,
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

class _ResolvedSplitItem {
  final String label;
  final String caption;
  final double amount;
  final Color barColor;
  final Color ruleColor;
  final Color amountColor;
  final Color labelColor;

  const _ResolvedSplitItem({
    required this.label,
    required this.caption,
    required this.amount,
    required this.barColor,
    required this.ruleColor,
    required this.amountColor,
    required this.labelColor,
  });
}

class _V3SplitBarsPainter extends CustomPainter {
  final List<_ResolvedSplitItem> items;
  final double? explicitTotal;
  final double progress;
  final double stepHeight;
  final double ruleOffset;
  final bool isScaled;
  final TextScaler textScaler;
  final TextDirection textDirection;

  const _V3SplitBarsPainter({
    required this.items,
    required this.explicitTotal,
    required this.progress,
    required this.stepHeight,
    required this.ruleOffset,
    required this.isScaled,
    required this.textScaler,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (items.isEmpty || size.width <= 0 || size.height <= 0) return;

    final sumAmounts = items.fold<double>(0.0, (acc, e) => acc + e.amount);
    final denom = (explicitTotal != null && explicitTotal! > 0)
        ? explicitTotal!
        : (sumAmounts > 0 ? sumAmounts : 1.0);

    var cumulativeX = 0.0;
    const strokeW = V3Size.hairline;
    // Change 12 (Ancy, 29 Nov): 2dp lines with a 3dp gap, still 5dp apart.
    const lineW = V3Size.splitBarsLine;
    const linePitch = V3Size.splitBarsLine + V3Size.splitBarsLineGap;

    final layouts = <_TierLayout>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final fullSliceWidth = (item.amount / denom).clamp(0.0, 1.0) * size.width;
      // Whole pixels, like the prototype's Math.round, so the 2dp lines and
      // the 1dp rule draw crisp and the steps stay lined up.
      final sliceStart = (cumulativeX * progress).roundToDouble();
      final sliceEnd =
          ((cumulativeX + fullSliceWidth) * progress).roundToDouble();
      final sliceWidth = sliceEnd - sliceStart;
      cumulativeX += fullSliceWidth;

      final tierTop = i * stepHeight;
      final ruleY = tierTop + ruleOffset;
      final ticksTop = ruleY + V3Space.navPadding;

      final amountPainter = TextPainter(
        text: TextSpan(
          text: item.caption,
          style: V3Text.monoRow.copyWith(
            color: item.amountColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout(maxWidth: size.width);

      final labelPainter = TextPainter(
        text: TextSpan(
          text: item.label,
          style: V3Text.tinyCaps.copyWith(color: item.labelColor),
        ),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout(maxWidth: size.width);

      final minHeaderSpan =
          amountPainter.width + V3Space.sm + labelPainter.width;
      final stackHeader = minHeaderSpan > size.width;
      final maxHeaderStart = stackHeader
          ? math.max(
              0.0,
              size.width - math.max(amountPainter.width, labelPainter.width),
            )
          : math.max(0.0, size.width - minHeaderSpan);
      final headerStart = math.min(sliceStart, maxHeaderStart);
      final ruleStart = math.min(sliceStart, headerStart);
      final labelLeft = stackHeader
          ? math.max(0.0, size.width - labelPainter.width)
          : math.max(
              headerStart + amountPainter.width + V3Space.xs,
              size.width - labelPainter.width,
            );
      final double headerTop;
      if (stackHeader) {
        final labelY = math.max(
          0.0,
          ruleY - labelPainter.height - V3Space.xxs,
        );
        headerTop = math.max(
          0.0,
          labelY - amountPainter.height - V3Space.xxs,
        );
      } else {
        headerTop = math.min(
          math.max(0.0, ruleY - amountPainter.height - V3Space.xxs),
          math.max(0.0, ruleY - labelPainter.height - V3Space.xxs),
        );
      }
      final occupiedLeft = math.min(ruleStart, labelLeft);

      layouts.add(
        _TierLayout(
          item: item,
          sliceStart: sliceStart,
          sliceWidth: sliceWidth,
          headerStart: headerStart,
          ruleStart: ruleStart,
          labelLeft: labelLeft,
          occupiedLeft: occupiedLeft,
          headerTop: headerTop,
          tierTop: tierTop,
          ruleY: ruleY,
          ticksTop: ticksTop,
          amountPainter: amountPainter,
          labelPainter: labelPainter,
          stackHeader: stackHeader,
        ),
      );
    }

    for (var i = 0; i < layouts.length; i++) {
      final t = layouts[i];
      final item = t.item;

      if (t.stackHeader) {
        final labelY = math.max(
          0.0,
          t.ruleY - t.labelPainter.height - V3Space.xxs,
        );
        final amountY = math.max(
          0.0,
          labelY - t.amountPainter.height - V3Space.xxs,
        );
        t.amountPainter.paint(canvas, Offset(t.headerStart, amountY));
        t.labelPainter.paint(canvas, Offset(t.labelLeft, labelY));
      } else {
        t.amountPainter.paint(
          canvas,
          Offset(
            t.headerStart,
            math.max(0.0, t.ruleY - t.amountPainter.height - V3Space.xxs),
          ),
        );
        t.labelPainter.paint(
          canvas,
          Offset(
            t.labelLeft,
            math.max(0.0, t.ruleY - t.labelPainter.height - V3Space.xxs),
          ),
        );
      }

      // Horizontal 1dp rule from staircase offset to right margin.
      final rulePaint = Paint()
        ..color = item.ruleColor
        ..strokeWidth = strokeW
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(t.ruleStart, t.ruleY + strokeW / 2.0),
        Offset(size.width, t.ruleY + strokeW / 2.0),
        rulePaint,
      );

      // Vertical 2dp lines, 5dp apart, across this slice's own width down to
      // the baseline. They leave an 8dp clear gap before the next slice's
      // staircase offset (Figma 486:12096), stop 2dp inside the last rule's
      // end, and stop above any shifted lower-tier caption, right-aligned
      // label, or rule on narrow 320dp screens. A thin slice (Saved) keeps a
      // single line if 4dp stay clear before the next slice, else only its rule.
      final isLast = i == layouts.length - 1;
      final double lineLimit;
      if (isLast) {
        lineLimit = sliceEnd(t) - V3Size.splitBarsLine;
      } else if (t.sliceWidth - V3Space.sm * progress >= lineW) {
        lineLimit = sliceEnd(t) - V3Space.sm * progress;
      } else {
        lineLimit = sliceEnd(t) - V3Space.xs;
      }
      if (item.amount > 0 &&
          t.sliceStart + lineW <= lineLimit &&
          t.ticksTop < size.height) {
        final linePaint = Paint()
          ..color = item.barColor
          ..style = PaintingStyle.fill;
        for (var x = t.sliceStart;
            x + lineW <= lineLimit && x + lineW <= size.width;
            x += linePitch) {
          var lineBottom = size.height;
          for (var m = i + 1; m < layouts.length; m++) {
            final lower = layouts[m];
            if (x + lineW > lower.occupiedLeft - V3Space.xs) {
              final clearY =
                  math.min(lower.tierTop, lower.headerTop) - V3Space.xs;
              lineBottom = math.min(
                lineBottom,
                math.max(t.ticksTop, clearY),
              );
            }
          }
          if (lineBottom > t.ticksTop) {
            canvas.drawRect(
              Rect.fromLTRB(x, t.ticksTop, x + lineW, lineBottom),
              linePaint,
            );
          }
        }
      }
    }
  }

  static double sliceEnd(_TierLayout t) => t.sliceStart + t.sliceWidth;

  @override
  bool shouldRepaint(covariant _V3SplitBarsPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.explicitTotal != explicitTotal ||
        oldDelegate.progress != progress ||
        oldDelegate.stepHeight != stepHeight ||
        oldDelegate.ruleOffset != ruleOffset ||
        oldDelegate.isScaled != isScaled ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.textDirection != textDirection;
  }
}

class _TierLayout {
  final _ResolvedSplitItem item;
  final double sliceStart;
  final double sliceWidth;
  final double headerStart;
  final double ruleStart;
  final double labelLeft;
  final double occupiedLeft;
  final double headerTop;
  final double tierTop;
  final double ruleY;
  final double ticksTop;
  final TextPainter amountPainter;
  final TextPainter labelPainter;
  final bool stackHeader;

  const _TierLayout({
    required this.item,
    required this.sliceStart,
    required this.sliceWidth,
    required this.headerStart,
    required this.ruleStart,
    required this.labelLeft,
    required this.occupiedLeft,
    required this.headerTop,
    required this.tierTop,
    required this.ruleY,
    required this.ticksTop,
    required this.amountPainter,
    required this.labelPainter,
    required this.stackHeader,
  });
}
