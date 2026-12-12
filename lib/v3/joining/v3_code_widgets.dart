import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// The small burnt ring beside the code (change 42; 692:47890, prototype
/// `.inv-cd`): a `line` track and a burnt arc from the top that empties over
/// the code's 10 seconds, in whole seconds. With Reduce Motion it stays full
/// and still. Hidden from screen readers.
class V3CodeRing extends StatelessWidget {
  final double fraction;
  final bool still;

  const V3CodeRing({super.key, required this.fraction, this.still = false});

  @override
  Widget build(BuildContext context) {
    final target = still ? 1.0 : fraction.clamp(0.0, 1.0);
    Widget ring(double f) => CustomPaint(
      size: const Size.square(V3Size.codeRing),
      painter: _RingPainter(f),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: V3Size.codeRing,
        // A refill (a new code) jumps; the second steps sweep.
        child: still || target >= 1.0
            ? ring(target)
            : TweenAnimationBuilder<double>(
                tween: Tween<double>(end: target),
                duration: V3Motion.quick,
                builder: (_, f, _) => ring(f),
              ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  _RingPainter(this.fraction);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = V3Size.codeRingStroke;
    final r = (size.shortestSide - stroke) / 2;
    final c = size.center(Offset.zero);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = V3Colors.line;
    canvas.drawCircle(c, r, track);
    if (fraction <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = V3Colors.burnt;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction;
}

/// A white card with a burnt icon, a title and a line (692:47462, prototype
/// `.dv-err`): No connection, Camera unavailable.
class V3JoinTroubleCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String? line;

  const V3JoinTroubleCard({
    super.key,
    required this.icon,
    required this.title,
    this.line,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.menuItem,
          color: V3Colors.paper,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.cardPadding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: V3Space.xxs),
                child: V3Icon(
                  icon: icon,
                  size: V3Size.chevron,
                  color: V3Colors.burnt,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: V3Space.gridGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                    ),
                    if (line != null) ...[
                      const SizedBox(height: V3Space.xxs),
                      Text(
                        line!,
                        style: V3Text.inviteWayLine.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The six boxes of Type the code (692:47953, prototype `.jc-boxes`): 3 + 3
/// with a wider gap, paper, radius 12, a `line` edge and a 2 ink edge on the
/// next box. Each reads "digit 1 of 6". On one line when they fit; at large
/// text on a narrow screen they wrap 3 over 3.
class V3CodeBoxes extends StatelessWidget {
  static ValueKey<String> boxKey(int i) => ValueKey<String>('v3_code_box_$i');

  final String digits;
  final bool active;

  const V3CodeBoxes({super.key, required this.digits, this.active = true});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = V3Text.monoCard.copyWith(color: V3Colors.ink);
    final glyph = scaler.scale(style.fontSize ?? V3Size.fabIcon);
    final boxW = math.max(V3Size.codeBoxWidth, glyph + V3Space.md);
    final boxH = math.max(V3Size.codeBoxHeight, glyph * 1.3 + V3Space.md);
    Widget box(int i) {
      final d = i < digits.length ? digits[i] : '';
      final on = active && i == digits.length;
      return Semantics(
        key: boxKey(i),
        label: 'digit ${i + 1} of 6',
        value: d,
        excludeSemantics: true,
        child: SizedBox(
          width: boxW,
          height: boxH,
          child: DecoratedBox(
            decoration: CoveShape.decoration(
              V3Radius.iconPlate,
              color: V3Colors.paper,
              side: BorderSide(
                color: on ? V3Colors.ink : V3Colors.line,
                width: on ? V3Size.codeRingStroke : V3Size.hairline,
              ),
            ),
            child: Center(child: Text(d, style: style)),
          ),
        ),
      );
    }

    Widget group(int from) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = from; i < from + 3; i++) ...[
          if (i > from) const SizedBox(width: V3Space.sm),
          box(i),
        ],
      ],
    );

    // A Wrap, not a LayoutBuilder: the page sizes itself from its
    // children's intrinsic heights. Both groups on one line when they fit,
    // else 3 over 3; a group shrinks rather than overflow.
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: V3Space.sm + V3Space.codeGroupGap,
      runSpacing: V3Space.sm,
      children: [
        FittedBox(fit: BoxFit.scaleDown, child: group(0)),
        FittedBox(fit: BoxFit.scaleDown, child: group(3)),
      ],
    );
  }
}
