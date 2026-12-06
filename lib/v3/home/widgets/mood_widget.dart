import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../more/mood/v3_mood_page.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_more_widgets_data.dart';
import 'home_small_widget.dart';

/// Half-width Home `Mood` widget (change 18, Figma 692:12910, `V3.12i`):
/// "How was today?" in burnt until you check in, then "Today"; your face and
/// your partner's (40, each with an 18 photo); the caps label "ANCY: GOOD"
/// or "YOU GOOD · ANCY GOOD". A tap opens Mood.
///
/// [data] null is the loading state (NO-FRAME).
class V3MoodWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_mood_widget');
  static const ValueKey<String> myFaceKey = ValueKey<String>('v3_mood_widget_me');
  static const ValueKey<String> partnerFaceKey =
      ValueKey<String>('v3_mood_widget_partner');

  /// Figma "Faces": 44 slots 10 apart (prototype `.md-faces`).
  static const double _kFacesGap = 10;

  final V3MoodWidgetData? data;
  final VoidCallback? onTap;

  const V3MoodWidget({super.key, required this.data, this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final open = onTap ?? () => V3MoodPage.push(context);
    if (d == null) {
      // NO-FRAME: Mood widget loading (title and icon only).
      return V3HomeSmallWidget(
        key: cardKey,
        title: 'Mood',
        icon: V3IconKey.smile,
        semanticLabel: 'Mood',
        onTap: open,
      );
    }
    final boldText = MediaQuery.boldTextOf(context);
    return V3HomeSmallWidget(
      key: cardKey,
      title: 'Mood',
      icon: V3IconKey.smile,
      semanticLabel: d.semanticLabel,
      onTap: open,
      line: TextSpan(
        text: d.line,
        style: V3Text.small
            .copyWith(color: d.checkedIn ? V3Colors.graphite : V3Colors.burnt)
            .withBoldText(boldText),
      ),
      big: Row(
        children: [
          V3MoodWidgetFace(
            key: myFaceKey,
            level: d.myLevel,
            person: d.viewer,
          ),
          if (d.partner != null) ...[
            const SizedBox(width: _kFacesGap),
            V3MoodWidgetFace(
              key: partnerFaceKey,
              level: d.partnerLevel,
              person: d.partner!,
            ),
          ],
        ],
      ),
      label: d.label,
    );
  }
}

/// One face of the Mood widget: a 40 face (dashed `ghost` ring when not yet,
/// the mood colour with a white face when set) and the person's 18 photo in a
/// 2 paper ring at its lower right (Figma "You · not yet", "Ancy · Good").
class V3MoodWidgetFace extends StatelessWidget {
  static const double faceSize = 40;
  static const double slotSize = 44;
  static const double photoSize = 18;
  static const double _photoRingSize = photoSize + V3Size.avatarRing * 2;
  static const double _photoRingOffset = 24;

  final int? level;
  final V3AvatarPerson person;

  const V3MoodWidgetFace({super.key, required this.level, required this.person});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: slotSize,
      height: slotSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CustomPaint(
            size: const Size.square(faceSize),
            painter: V3MoodWidgetFacePainter(level: level),
          ),
          Positioned(
            left: _photoRingOffset,
            top: _photoRingOffset,
            child: Container(
              width: _photoRingSize,
              height: _photoRingSize,
              alignment: Alignment.center,
              decoration: const ShapeDecoration(
                color: V3Colors.paper,
                shape: CircleBorder(),
              ),
              child: V3AvatarStack(
                people: [person],
                size: V3AvatarSize.s18,
                ringColor: null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The face from the prototype's `moodFace()` (40 view box, `wave6.js`).
class V3MoodWidgetFacePainter extends CustomPainter {
  final int? level;
  const V3MoodWidgetFacePainter({required this.level});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 40;
    canvas.save();
    canvas.scale(s);
    const c = Offset(20, 20);
    final l = level;
    if (l == null || l < 1 || l > 5) {
      final ring = Paint()
        ..color = V3Colors.ghost
        ..style = PaintingStyle.stroke
        ..strokeWidth = V3Size.iconStroke;
      const r = 18.75;
      const dash = 3.0;
      const circumference = 2 * math.pi * r;
      final n = (circumference / (dash * 2)).floor();
      final step = 2 * math.pi / n;
      final sweep = step / 2;
      for (var i = 0; i < n; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r),
          i * step,
          sweep,
          false,
          ring,
        );
      }
      canvas.restore();
      return;
    }
    canvas.drawCircle(c, 19, Paint()..color = V3Colors.moodLevels[l - 1]);
    final white = Paint()..color = V3Colors.paper;
    canvas.drawCircle(const Offset(14.5, 16), 1.6, white);
    canvas.drawCircle(const Offset(25.5, 16), 1.6, white);
    final mouth = Path();
    switch (l) {
      case 1:
        mouth
          ..moveTo(13, 27)
          ..cubicTo(15.5, 23.5, 24.5, 23.5, 27, 27);
      case 2:
        mouth
          ..moveTo(13, 26)
          ..cubicTo(16, 24.5, 24, 24.5, 27, 26);
      case 3:
        mouth
          ..moveTo(13, 25)
          ..lineTo(27, 25);
      case 4:
        mouth
          ..moveTo(13, 23)
          ..cubicTo(16, 27, 24, 27, 27, 23);
      default:
        mouth
          ..moveTo(12, 22)
          ..cubicTo(15, 29, 25, 29, 28, 22)
          ..close();
        canvas.drawPath(mouth, Paint()..color = V3Colors.paper);
    }
    canvas.drawPath(
      mouth,
      Paint()
        ..color = V3Colors.paper
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(V3MoodWidgetFacePainter old) => old.level != level;
}
