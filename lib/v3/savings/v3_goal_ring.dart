import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// The goal ring beside a goal's amount (V3.16h, entry 77, `wave11.js`
/// `ringG`; 692:28704): a 5px `line` track with a green arc from the top for
/// the share put in, the percent inside (mono 17) and "of ₹3L" under it (13: the app's
/// smallest word step; the prototype draws it at 11).
/// It says the share in words too, so green is never the only sign.
class V3GoalRing extends StatelessWidget {
  static const double baseSize = 76;
  static const double stroke = 5;

  /// Share put in, clamped to 0..1.
  final double share;

  /// The goal's target in rupees (for "of ₹3L"); `null` hides the line.
  final double? target;

  const V3GoalRing({super.key, required this.share, this.target});

  int get percent => (share.clamp(0.0, 1.0) * 100).round();

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final size = baseSize * math.min(math.max(scale, 1.0), 1.5);
    final t = target;
    final of = t != null && t > 0
        ? 'of ${formatCoveCurrency(t, '₹', compact: true)}'
        : null;
    return Semantics(
      label: '$percent% put in${of != null ? ' $of' : ''}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: V3GoalRingPainter(share: share),
          child: Padding(
            padding: const EdgeInsets.all(stroke + V3Space.xs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$percent%',
                    style: V3Text.monoAmount.copyWith(
                      fontWeight: FontWeight.w400,
                      height: 1.0,
                      color: V3Colors.ink,
                    ),
                  ),
                  if (of != null) ...[
                    const SizedBox(height: V3Space.xxs),
                    V3InlineMonoText(
                      text: of,
                      proseStyle: V3Text.small.copyWith(
                        fontWeight: FontWeight.w500,
                        height: 1.0,
                        color: V3Colors.graphite,
                      ),
                      monoStyle: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                        height: 1.0,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class V3GoalRingPainter extends CustomPainter {
  final double share;
  const V3GoalRingPainter({required this.share});

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - V3GoalRing.stroke;
    final c = size.center(Offset.zero);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3GoalRing.stroke
      ..color = V3Colors.line;
    canvas.drawCircle(c, r, track);
    final q = share.clamp(0.0, 1.0);
    if (q <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3GoalRing.stroke
      ..strokeCap = StrokeCap.round
      ..color = V3Colors.good;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * q,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant V3GoalRingPainter old) => old.share != share;
}
