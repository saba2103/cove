import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';

/// Width of the grey (within budget) part of the over-budget Spent block
/// (change 01): `blockWidth × budget ÷ spent`. ₹52,340 on ₹50,000 over 155
/// is 148; twice the budget is half the block.
double spentOverGreyWidth({
  required double blockWidth,
  required double spent,
  required double budget,
}) {
  if (blockWidth <= 0 || spent <= 0 || budget <= 0) return 0.0;
  return (blockWidth * budget / spent).clamp(0.0, blockWidth);
}

/// The Spent widget's block when over budget (change 01, `Widget/Spent`
/// State=Over budget): the block is everything spent. Grey hairlines up to
/// the budget at the same positions as [V3TickBar], then `1.5dp` red lines
/// ([V3Colors.spendOver]) at the same `4dp` pitch. No tick between them.
class V3SpentOverTrack extends StatelessWidget {
  final double spent;
  final double budget;

  /// Number of grey hairline slots across the whole block (same count the
  /// on-budget [V3TickBar] uses, so the grey lines sit where they did).
  final int count;
  final double height;
  final Color greyColor;
  final Color trackColor;
  final double trackRadius;

  const V3SpentOverTrack({
    super.key,
    required this.spent,
    required this.budget,
    required this.count,
    required this.height,
    required this.greyColor,
    required this.trackColor,
    required this.trackRadius,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: CoveShape.decoration(
        trackRadius,
        color: trackColor,
        smoothing: V3Radius.smoothing,
      ),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _SpentOverPainter(
            spent: spent,
            budget: budget,
            count: count,
            greyColor: greyColor,
          ),
        ),
      ),
    );
  }
}

class _SpentOverPainter extends CustomPainter {
  final double spent;
  final double budget;
  final int count;
  final Color greyColor;

  const _SpentOverPainter({
    required this.spent,
    required this.budget,
    required this.count,
    required this.greyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final grey = spentOverGreyWidth(
      blockWidth: size.width,
      spent: spent,
      budget: budget,
    );

    const greyStroke = V3Size.hairline;
    final pitch = count > 1 ? (size.width - greyStroke) / (count - 1) : 0.0;
    final greyPaint = Paint()
      ..color = greyColor
      ..strokeWidth = greyStroke
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < count; i++) {
      final x = greyStroke / 2.0 + i * pitch;
      if (x + greyStroke / 2.0 > grey) break;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), greyPaint);
    }

    const redStroke = V3Size.iconStroke;
    final redPaint = Paint()
      ..color = V3Colors.spendOver
      ..strokeWidth = redStroke
      ..style = PaintingStyle.stroke;
    // First red line 2dp past the budget edge, then every 4dp.
    for (
      var x = grey + 2.0;
      x + redStroke / 2.0 <= size.width + 1e-6;
      x += V3Space.xs
    ) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), redPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpentOverPainter old) =>
      old.spent != spent ||
      old.budget != budget ||
      old.count != count ||
      old.greyColor != greyColor;
}
