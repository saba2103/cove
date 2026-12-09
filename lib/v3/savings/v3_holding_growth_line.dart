import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../commitments/commitment_backfill.dart' show parseCommitmentMonthKey;
import '../spends/spend_maths.dart' show shortSpendMonthName;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'saving_models.dart';

/// The hairline field of a holding's worth since its first value, under
/// Worth now (V3.16h, entry 77, `wave11.js` `holdingGrowth`; 692:30542):
/// green 1.5px lines as tall as the worth, the latest in ink, a dashed `mid`
/// line at Put in, and "MAY … TODAY" (the first month) under it. Fewer than two points
/// draws nothing and says nothing.
class V3HoldingGrowthLine extends StatelessWidget {
  static const double fieldHeight = 76;
  static const double _drawHeight = 72;

  final V3HoldingGrowth growth;

  const V3HoldingGrowthLine({super.key, required this.growth});

  @override
  Widget build(BuildContext context) {
    if (!growth.hasLine) return const SizedBox.shrink();
    final pts = growth.worthPaise;
    final put = growth.putInPaise;
    final lo = pts.followedBy([if (put > 0) put]).reduce(math.min) * 0.97;
    final hi = pts.reduce(math.max) * 1.01;
    final span = hi - lo;
    double y(int v) => span <= 0 ? _drawHeight : (v - lo) / span * _drawHeight;
    final heights = [for (final v in pts) math.max(2.0, y(v))];
    final putY = put > 0 ? y(put) : null;

    final caps = V3Text.tinyCaps.copyWith(color: V3Colors.graphite);
    final month = growth.firstMonthKey;
    // NO-FRAME: the month only, also across years (V3.16h, PROPOSED).
    final startLabel = month == null
        ? ''
        : shortSpendMonthName(parseCommitmentMonthKey(month).month)
            .toUpperCase();
    final spoken = 'Worth since ${month == null ? '' : shortSpendMonthName(parseCommitmentMonthKey(month).month)}, '
        'from ${formatCoveCurrency(pts.first / 100, '₹', compact: true)} '
        'to ${formatCoveCurrency(pts.last / 100, '₹', compact: true)}';

    return Semantics(
      label: spoken,
      image: true,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: fieldHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GrowthPainter(heights: heights, putY: putY),
                  ),
                ),
                if (putY != null)
                  Positioned(
                    left: 0,
                    bottom: putY + V3Space.xxs,
                    child: Text(
                      'Put in',
                      style: V3Text.small.copyWith(color: V3Colors.graphite),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Row(
            children: [
              Expanded(child: Text(startLabel, style: caps)),
              Text('TODAY', style: caps),
            ],
          ),
        ],
      ),
    );
  }
}

class _GrowthPainter extends CustomPainter {
  static const double _stroke = 1.5;
  final List<double> heights;
  final double? putY;

  const _GrowthPainter({required this.heights, required this.putY});

  @override
  void paint(Canvas canvas, Size size) {
    if (heights.length < 2 || size.width <= 0) return;
    final pitch = (size.width - _stroke) / (heights.length - 1);
    final paint = Paint()..strokeWidth = _stroke;
    for (var i = 0; i < heights.length; i++) {
      paint.color = i == heights.length - 1 ? V3Colors.ink : V3Colors.good;
      final x = _stroke / 2 + i * pitch;
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x, size.height - heights[i]),
        paint,
      );
    }
    final p = putY;
    if (p == null) return;
    final dash = Paint()
      ..strokeWidth = V3Size.hairline
      ..color = V3Colors.midMark;
    final yy = size.height - p;
    const on = 3.0, off = 3.0;
    for (var x = 0.0; x < size.width; x += on + off) {
      canvas.drawLine(
        Offset(x, yy),
        Offset(math.min(x + on, size.width), yy),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrowthPainter old) =>
      old.putY != putY || !listEquals(old.heights, heights);
}
