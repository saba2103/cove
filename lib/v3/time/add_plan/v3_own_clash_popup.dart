import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../asks/ask_data.dart' show formatDayMonth;
import '../time_format.dart';
import '../time_occurrences.dart';

/// One plan in the clash pop-up: its name, start and faces.
class OwnClashPlan {
  final String title;
  final int startMinute;
  final List<V3AvatarPerson> people;

  /// A plan for both of you (the plan tint; one person's plan is grey).
  final bool both;
  const OwnClashPlan({
    required this.title,
    required this.startMinute,
    required this.people,
    this.both = false,
  });
}

/// `You already have plans at 8 PM`.
String ownClashTitle(TimeOccurrence o) =>
    'You already have plans at ${formatClock(o.startMinute)}';

/// `Dinner at Riya's, Fri 23 Oct · 8 PM. Your new plan, Movie night, is at
/// the same time.`
String ownClashLine(TimeOccurrence o, String newName) =>
    '${o.title}, ${formatDayMonth(o.day)} · ${formatClock(o.startMinute)}. '
    'Your new plan, $newName, is at the same time.';

/// Your own clash (change 54 and 59; Figma 692:42189, prototype
/// `SHEETS.ownClash`): Save finds that the new plan, for you alone, sits on
/// one of your plans. **Move one** opens Move it to (52) for the new plan;
/// **Keep both** saves. Resolves to `true` on Keep both, `false` on Move one
/// and null on the dim or back (you stay on When).
class V3OwnClashPopup extends StatelessWidget {
  static const ValueKey<String> popupKey = ValueKey<String>(
    'v3_own_clash_popup',
  );
  static const ValueKey<String> moveKey = ValueKey<String>('v3_own_clash_move');
  static const ValueKey<String> keepKey = ValueKey<String>('v3_own_clash_keep');

  final String title;
  final String line;
  final OwnClashPlan theirs;
  final OwnClashPlan mine;

  const V3OwnClashPopup({
    super.key = popupKey,
    required this.title,
    required this.line,
    required this.theirs,
    required this.mine,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String title,
    required String line,
    required OwnClashPlan theirs,
    required OwnClashPlan mine,
  }) async {
    return V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Move one',
      builder: (_) =>
          V3OwnClashPopup(title: title, line: line, theirs: theirs, mine: mine),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = V3Text.sheetTitle.copyWith(color: V3Colors.ink);
    final lineStyle = V3Text.secondary.copyWith(
      color: V3Colors.graphite,
      height: 22 / 15,
    );
    TextStyle mono(TextStyle s) => s.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final move = V3Button.primary(
      key: moveKey,
      label: 'Move one',
      expand: true,
      autofocus: true,
      onPressed: () => Navigator.of(context).pop(false),
    );
    final keep = V3Button.secondary(
      key: keepKey,
      label: 'Keep both',
      expand: true,
      onPressed: () => Navigator.of(context).pop(true),
    );
    return V3Popup(
      semanticLabel: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            label: 'Clash',
            excludeSemantics: true,
            child: Row(
              children: [
                V3Icons.of(
                  V3IconKey.warning,
                  size: V3Size.chevron - V3Space.xxs,
                  color: V3Colors.burnt,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: V3Space.navPadding),
                Text(
                  'CLASH',
                  style: V3Text.widgetCaps.copyWith(color: V3Colors.burnt),
                ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            text: title,
            proseStyle: titleStyle,
            monoStyle: mono(titleStyle),
          ),
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            text: line,
            proseStyle: lineStyle,
            monoStyle: mono(lineStyle),
          ),
          const SizedBox(height: V3Space.gridGap),
          _PlanRow(plan: theirs),
          const SizedBox(height: V3Space.navPadding),
          _PlanRow(plan: mine, isNew: true),
          const SizedBox(height: V3Space.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(1.0);
              if (scale > 1.35 || constraints.maxWidth < 260.0) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    move,
                    const SizedBox(height: V3Space.sheetTopPadding),
                    keep,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: move),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: keep),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A plan as the Day page draws it (prototype `.evt`); the new one is dashed
/// with no fill and "· new" after its name.
class _PlanRow extends StatelessWidget {
  final OwnClashPlan plan;
  final bool isNew;
  const _PlanRow({required this.plan, this.isNew = false});

  @override
  Widget build(BuildContext context) {
    final name = isNew ? '${plan.title} · new' : plan.title;
    final time = formatClock(plan.startMinute);
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: V3Space.gridGap,
        vertical: V3Space.navPadding,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V3Text.small.copyWith(
                color: V3Colors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: V3Space.sm),
          Text(time, style: V3Text.monoSmall.copyWith(color: V3Colors.ink)),
          const SizedBox(width: V3Space.sm),
          V3AvatarStack(people: plan.people, size: V3AvatarSize.s24),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: isNew ? '${plan.title}, new, $time' : '$name, $time',
      excludeSemantics: true,
      child: isNew
          ? CustomPaint(painter: const _DashedPainter(), child: row)
          : DecoratedBox(
              decoration: CoveShape.decoration(
                V3Radius.event,
                color: plan.both ? V3Colors.planTint : V3Colors.planSolo,
                smoothing: V3Radius.smoothing,
              ),
              child: row,
            ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const w = V3Size.hairline;
    final outline = smoothCornerPath(
      Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w),
      radius: V3Radius.event,
      smoothing: V3Radius.smoothing,
    );
    final paint = Paint()
      ..color = V3Colors.ink
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    const dash = V3Space.xs;
    const gap = V3Space.xxs + V3Size.hairline;
    for (final m in outline.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPainter oldDelegate) => false;
}
