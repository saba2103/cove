import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';

/// The five faces and the slider ruler under them (`V3.8e` item 1, Figma
/// 486:33228): one control with one screen-reader value
/// ("Good, 70 out of 100"). Tapping a face sets the level (and the middle of
/// its fifth); dragging or tapping the ruler sets `fine` and the face follows.
/// Each face is also a named screen-reader action, so no face is known by its
/// colour alone.
///
/// A drag redraws only this control; [onChanged] runs once, when the drag
/// ends, so the page is not rebuilt (and the entry not saved) on every move
/// (`V3.8l` item 4).
class V3MoodControl extends StatefulWidget {
  static const ValueKey<String> rulerKey = ValueKey<String>('v3_mood_ruler');
  static ValueKey<String> faceKey(int level) =>
      ValueKey<String>('v3_mood_face_$level');

  /// [kMoodNoLevel] when nothing is chosen yet.
  final int level;
  final int fine;

  /// Null when read-only (a past day).
  final void Function(int level, int fine)? onChanged;

  const V3MoodControl({
    super.key,
    required this.level,
    required this.fine,
    required this.onChanged,
  });

  static const double faceSize = 52;
  static const double rulerHeight = 24;

  @override
  State<V3MoodControl> createState() => _V3MoodControlState();
}

class _V3MoodControlState extends State<V3MoodControl> {
  /// The ruler's value while a drag is under way.
  int? _dragFine;

  void _setFine(int f) {
    final v = f.clamp(0, 100);
    widget.onChanged?.call(moodLevelForFine(v), v);
  }

  void _setLevel(int l) => widget.onChanged?.call(l, moodFineForLevel(l));

  void _drag(int f) => setState(() => _dragFine = f.clamp(0, 100));

  void _endDrag() {
    final f = _dragFine;
    if (f == null) return;
    setState(() => _dragFine = null);
    _setFine(f);
  }

  @override
  Widget build(BuildContext context) {
    final dragFine = _dragFine;
    final level = dragFine == null ? widget.level : moodLevelForFine(dragFine);
    final fine = dragFine ?? widget.fine;
    final chosen = moodHasLevel(level);
    final enabled = widget.onChanged != null;
    // The outer faces sit on the page edges (486:33228); each label shrinks
    // rather than wraps at large text.
    final faces = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var l = 1; l <= 5; l++)
          Expanded(
            child: Align(
              alignment: switch (l) {
                1 => Alignment.topLeft,
                5 => Alignment.topRight,
                _ => Alignment.topCenter,
              },
              child: _Face(
                key: V3MoodControl.faceKey(l),
                level: l,
                selected: chosen && level == l,
                onTap: enabled ? () => _setLevel(l) : null,
              ),
            ),
          ),
      ],
    );
    final ruler = LayoutBuilder(
      builder: (context, c) {
        int fineAt(double dx) => (dx / c.maxWidth * 100).round().clamp(0, 100);
        return GestureDetector(
          key: V3MoodControl.rulerKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled
              ? (d) => _setFine(fineAt(d.localPosition.dx))
              : null,
          onHorizontalDragStart: enabled
              ? (d) => _drag(fineAt(d.localPosition.dx))
              : null,
          onHorizontalDragUpdate: enabled
              ? (d) => _drag(fineAt(d.localPosition.dx))
              : null,
          onHorizontalDragEnd: enabled ? (_) => _endDrag() : null,
          onHorizontalDragCancel: enabled ? _endDrag : null,
          child: SizedBox(
            height: V3Size.minTapTarget,
            width: c.maxWidth,
            child: Center(
              child: CustomPaint(
                size: Size(c.maxWidth, V3MoodControl.rulerHeight),
                painter: _RulerPainter(fine: chosen ? fine : null),
              ),
            ),
          ),
        );
      },
    );

    final step = 5;
    return Semantics(
      container: true,
      slider: true,
      enabled: enabled,
      label: 'How was today?',
      value: moodControlValue(level, fine),
      increasedValue: enabled
          ? moodControlValue(
              moodLevelForFine((chosen ? fine : 45) + step),
              ((chosen ? fine : 45) + step).clamp(0, 100),
            )
          : null,
      decreasedValue: enabled
          ? moodControlValue(
              moodLevelForFine((chosen ? fine : 55) - step),
              ((chosen ? fine : 55) - step).clamp(0, 100),
            )
          : null,
      onIncrease: enabled ? () => _setFine((chosen ? fine : 45) + step) : null,
      onDecrease: enabled ? () => _setFine((chosen ? fine : 55) - step) : null,
      customSemanticsActions: enabled
          ? {
              for (var l = 1; l <= 5; l++)
                CustomSemanticsAction(label: moodLevelName(l)): () =>
                    _setLevel(l),
            }
          : null,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            faces,
            const SizedBox(height: V3Space.xs),
            ruler,
          ],
        ),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  final int level;
  final bool selected;
  final VoidCallback? onTap;

  const _Face({
    super.key,
    required this.level,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: V3MoodControl.faceSize,
      height: V3MoodControl.faceSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? V3Colors.good : null,
        border: Border.all(
          color: selected ? V3Colors.good : V3Colors.midMark,
          width: V3Size.iconStroke,
        ),
      ),
      alignment: Alignment.center,
      child: CustomPaint(
        size: const Size.square(V3Size.fabIcon),
        painter: V3MoodFacePainter(
          level: level,
          color: selected ? V3Colors.paper : V3Colors.graphite,
        ),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          circle,
          const SizedBox(height: V3Space.navPadding),
          SizedBox(
            width: V3MoodControl.faceSize,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                moodLevelName(level),
                maxLines: 1,
                style: V3Text.small.copyWith(
                  color: selected ? V3Colors.ink : V3Colors.graphite,
                  fontWeight: selected ? FontWeight.w600 : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The mouth of each face, from the handoff prototype (30 × 30 view box,
/// `SCREENS.moodDay`).
class V3MoodFacePainter extends CustomPainter {
  final int level;
  final Color color;
  const V3MoodFacePainter({required this.level, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 30;
    canvas.save();
    canvas.scale(s);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3Size.iconStroke / s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final p = Path();
    switch (level) {
      case 1:
        p
          ..moveTo(9, 21)
          ..cubicTo(11.5, 17.5, 18.5, 17.5, 21, 21);
      case 2:
        p
          ..moveTo(9, 20)
          ..cubicTo(12, 18.5, 18, 18.5, 21, 20);
      case 3:
        p
          ..moveTo(9, 19)
          ..lineTo(21, 19);
      case 4:
        p
          ..moveTo(9, 17)
          ..cubicTo(12, 21, 18, 21, 21, 17);
      default:
        p
          ..moveTo(8, 16)
          ..cubicTo(11, 23, 19, 23, 22, 16)
          ..close();
    }
    canvas.drawPath(p, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(V3MoodFacePainter old) =>
      old.level != level || old.color != color;
}

/// The ruler alone, read only (the Mood day view, 692:44061).
class V3MoodRuler extends StatelessWidget {
  final int? fine;

  const V3MoodRuler({super.key, required this.fine});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => ExcludeSemantics(
      child: CustomPaint(
        size: Size(c.maxWidth, V3MoodControl.rulerHeight),
        painter: _RulerPainter(fine: fine),
      ),
    ),
  );
}

/// The ruler: thin lines every 5 px coloured by mood zone up to the pick,
/// ghost after it, a longer line at the start of each zone and a 3 px marker
/// at the pick (handoff components.md "Mood slider").
class _RulerPainter extends CustomPainter {
  final int? fine;
  const _RulerPainter({required this.fine});

  static const double _gap = 5;
  static const double _tick = 1.2;
  static const double _short = 18;
  static const double _marker = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / _gap).floor() + 1;
    final perZone = count / 5;
    final paint = Paint()..strokeWidth = _tick;
    for (var i = 0; i < count; i++) {
      final x = (i * _gap).clamp(_tick / 2, size.width - _tick / 2);
      final pos = x / size.width * 100;
      final zone = (i / perZone).floor().clamp(0, 4);
      final on = fine != null && pos <= fine!;
      paint.color = on ? V3Colors.moodLevels[zone] : V3Colors.ghost;
      final zoneStart = (i - zone * perZone).abs() < 1;
      final h = zoneStart ? size.height : _short;
      canvas.drawLine(
        Offset(x, size.height - h),
        Offset(x, size.height),
        paint,
      );
    }
    if (fine != null) {
      final x = (fine! / 100 * size.width).clamp(
        _marker / 2,
        size.width - _marker / 2,
      );
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = V3Colors.moodLevels[moodLevelForFine(fine!) - 1]
          ..strokeWidth = _marker
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.fine != fine;
}

/// One dot of "This week". Carries its words for screen readers
/// ("Thu: Good", "Thu: not shared").
class V3MoodDotView extends StatelessWidget {
  static const double size = 22;
  static const double rowHeight = 36;
  final int? level;
  final String semanticLabel;
  final VoidCallback? onTap;
  final double dotSize;
  final double cellSize;

  const V3MoodDotView({
    super.key,
    required this.level,
    required this.semanticLabel,
    this.onTap,
    this.dotSize = size,
    this.cellSize = rowHeight,
  });

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: dotSize,
      height: dotSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: level == null ? null : V3Colors.moodLevels[level! - 1],
        border: level == null
            ? Border.all(color: V3Colors.ghost, width: V3Size.hairline)
            : null,
      ),
    );
    // Rows are 36 apart (prototype `.w2-mrow`); a tappable dot still gets
    // the 48 target without moving the rows. An inert dot keeps the same
    // area so the screen reader still reads a row Thu to today.
    final cell = Semantics(
      label: semanticLabel,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: cellSize,
          height: cellSize,
          child: Center(child: dot),
        ),
      ),
    );
    return V3MinTapArea(child: cell);
  }
}

/// "This week" (`V3.8e` item 7): the day letters (today in burnt), then a
/// row of seven dots for you and one for your partner.
class V3MoodWeekView extends StatelessWidget {
  static const ValueKey<String> key_ = ValueKey<String>('v3_mood_week');
  static ValueKey<String> dotKey(String who, int index) =>
      ValueKey<String>('v3_mood_dot_${who}_$index');

  final MoodWeek week;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;

  /// Opens one of your days as a sheet (V3.14c). Null to make dots inert.
  final ValueChanged<DateTime>? onOpenDay;

  /// Opens one of your partner's shared days, read only (`V3.19f`).
  final ValueChanged<DateTime>? onOpenPartnerDay;

  /// 22 on the check-in, 26 on Mood insights ("Day by day").
  final double dotSize;

  /// The height of a row of dots.
  final double rowHeight;

  /// `false` in the partner's view (`V3.15f`): only their row shows.
  final bool showViewer;

  const V3MoodWeekView({
    super.key,
    required this.week,
    required this.viewer,
    required this.partner,
    this.onOpenDay,
    this.onOpenPartnerDay,
    this.dotSize = V3MoodDotView.size,
    this.rowHeight = V3MoodDotView.rowHeight,
    this.showViewer = true,
  });

  static const double nameColumn = 76;

  @override
  Widget build(BuildContext context) {
    final today = week.days.last;
    final large = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final nameWidth = large ? nameColumn + V3Space.lg : nameColumn;

    Widget cells(List<Widget> seven) => Expanded(
      child: Row(
        children: [for (final w in seven) Expanded(child: Center(child: w))],
      ),
    );

    Widget person(
      String who,
      V3AvatarPerson p,
      String name,
      List<MoodDot> dots, {
      required bool mine,
    }) => Semantics(
      // One row reads left to right, Thu to today (V3.8l); each dot says
      // the name, so the avatar and name are not read twice.
      container: true,
      explicitChildNodes: true,
      child: Row(
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: nameWidth,
              child: Row(
                children: [
                  V3AvatarStack(people: [p], size: V3AvatarSize.s20),
                  const SizedBox(width: V3Space.sm),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V3Text.secondary.copyWith(
                        color: V3Colors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          cells([
            for (var i = 0; i < dots.length; i++)
              V3MoodDotView(
                key: dotKey(who, i),
                level: dots[i].level,
                dotSize: dotSize,
                cellSize: rowHeight,
                semanticLabel:
                    '$name, ${moodDayShort(dots[i].day)}: '
                    '${dots[i].level != null
                        ? moodLevelName(dots[i].level!)
                        : mine
                        ? 'no check-in'
                        : 'not shared'}',
                // V3.14c: today opens too (its view has the pencil).
                onTap: dots[i].level == null
                    ? null
                    : switch ((mine ? onOpenDay : onOpenPartnerDay)) {
                        final open? => () => open(dots[i].day),
                        null => null,
                      },
              ),
          ]),
        ],
      ),
    );

    return Column(
      key: key_,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              SizedBox(width: nameWidth),
              cells([
                for (final d in week.days)
                  Text(
                    moodDayLetter(d),
                    style: V3Text.tinyCaps.copyWith(
                      color: d == today ? V3Colors.burnt : V3Colors.graphite,
                    ),
                  ),
              ]),
            ],
          ),
        ),
        if (showViewer) person('you', viewer, 'You', week.you, mine: true),
        if (partner != null && week.partner.isNotEmpty)
          person('partner', partner!, partner!.name, week.partner, mine: false),
      ],
    );
  }
}
