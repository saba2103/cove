import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_timeline.dart' show V3HatchPainter;
import 'time_sheet_data.dart';

// Pieces shared by the plan and routine sheets (`V3.7f`, 486:28588,
// 486:28637, 486:31426).

/// Text is large enough that side-by-side layouts stack.
bool timeSheetStacked(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1.0) > 1.35;

/// The swatch and caps tag ("PLAN", "ROUTINE").
class V3TimeSheetTag extends StatelessWidget {
  final String label;
  final bool routine;
  const V3TimeSheetTag({super.key, required this.label, this.routine = false});

  @override
  Widget build(BuildContext context) {
    final swatch = SizedBox(
      width: V3Size.chipSwatchWidth,
      height: V3Size.legendDot,
      child: routine
          ? DecoratedBox(
              decoration: CoveShape.decoration(
                V3Radius.swatch,
                color: V3Colors.bg,
                side: const BorderSide(color: V3Colors.ghost),
                smoothing: 0,
              ),
              child: const ClipRect(
                child: CustomPaint(painter: V3HatchPainter.swatch()),
              ),
            )
          : DecoratedBox(
              decoration: CoveShape.decoration(
                V3Radius.swatch,
                color: V3Colors.planTint,
                smoothing: 0,
              ),
            ),
    );
    return Row(
      children: [
        swatch,
        const SizedBox(width: V3Space.sm),
        Flexible(
          child: Text(
            label.toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
      ],
    );
  }
}

/// The burnt "BIG DAY" label with its flag, as the Week page shows it.
class V3BigDayLabel extends StatelessWidget {
  const V3BigDayLabel({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      V3Icons.of(
        V3IconKey.flag,
        size: V3Size.chevron - V3Space.xs,
        color: V3Colors.burnt,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: V3Space.xs),
      Text('BIG DAY', style: V3Text.tinyCaps.copyWith(color: V3Colors.burnt)),
    ],
  );
}

/// The sheet title.
class V3TimeSheetTitle extends StatelessWidget {
  final String text;
  final bool compact;
  const V3TimeSheetTitle(this.text, {super.key, this.compact = false});

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: (compact ? V3Text.planTitle : V3Text.sheetTitle).copyWith(
        color: V3Colors.ink,
      ),
    ),
  );
}

/// A graphite meta line with mono figures.
class V3TimeSheetMeta extends StatelessWidget {
  final String text;
  const V3TimeSheetMeta(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return V3InlineMonoText(
      text: text,
      proseStyle: style,
      monoStyle: V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
  }
}

/// One row: the label on the left, the value (or a widget) and a chevron on
/// the right. Without [onTap] the row is read only and has no chevron.
class V3TimeDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? leading;
  final Widget? trailing;
  final bool firstRule;
  final bool lastRule;
  final bool showChevron;
  final VoidCallback? onTap;

  const V3TimeDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.leading,
    this.trailing,
    this.firstRule = false,
    this.lastRule = false,
    this.showChevron = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final valueStyle = V3Text.cardTitle.copyWith(
      fontWeight: FontWeight.w500,
      color: V3Colors.graphite,
    );
    final valueWidget =
        trailing ??
        V3InlineMonoText(
          text: value,
          textAlign: scaled ? TextAlign.left : TextAlign.right,
          proseStyle: valueStyle,
          monoStyle: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        );
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: V3Space.sm)],
        Flexible(child: valueWidget),
        if (onTap != null && showChevron) ...[
          const SizedBox(width: V3Space.sheetTopPadding),
          V3Icons.of(
            V3IconKey.chevronRight,
            size: V3Size.addHeaderChevron,
            color: V3Colors.midMark,
            excludeFromSemantics: true,
          ),
        ],
      ],
    );
    final labelWidget = Text(
      label,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );
    final layout = scaled
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelWidget,
              const SizedBox(height: V3Space.xs),
              right,
            ],
          )
        : Row(
            children: [
              labelWidget,
              const SizedBox(width: V3Space.gridGap),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: right),
              ),
            ],
          );
    final content = Container(
      constraints: const BoxConstraints(
        minHeight: V3Size.rowMinHeight - V3Space.xs,
      ),
      padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: firstRule ? V3Colors.ink : V3Colors.line,
            width: V3Size.hairline,
          ),
          bottom: lastRule
              ? const BorderSide(color: V3Colors.line, width: V3Size.hairline)
              : BorderSide.none,
        ),
      ),
      child: layout,
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: content,
            ),
    );
  }
}

/// The seven day circles, filled for the days that run (486:28736).
class V3DayCircles extends StatelessWidget {
  /// 1 Mon to 7 Sun.
  final List<int> on;
  final ValueChanged<int>? onToggle;
  final double size;

  /// Picked days get a paper fill and an ink ring (Add plan, 486:30093)
  /// instead of the ink fill.
  final bool ringed;

  const V3DayCircles({
    super.key,
    required this.on,
    this.onToggle,
    this.size = V3Size.dayCircle,
    this.ringed = false,
  });

  static ValueKey<String> dayKey(int day) => ValueKey<String>('v3_day_$day');

  @override
  Widget build(BuildContext context) {
    Widget circle(int day) {
      final filled = on.contains(day);
      final dot = Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: filled
              ? (ringed ? V3Colors.paper : V3Colors.ink)
              : V3Colors.bg,
          shape: CircleBorder(
            side: filled
                ? (ringed
                      ? const BorderSide(
                          color: V3Colors.ink,
                          width: V3Size.iconStroke,
                        )
                      : BorderSide.none)
                : const BorderSide(color: V3Colors.midMark),
          ),
        ),
        child: Text(
          kWeekdayLetters[day - 1],
          textScaler: TextScaler.noScaling,
          style: V3Text.small.copyWith(
            fontWeight: FontWeight.w700,
            color: filled
                ? (ringed ? V3Colors.ink : V3Colors.paper)
                : V3Colors.graphite,
          ),
        ),
      );
      if (onToggle == null) return dot;
      return Semantics(
        button: true,
        toggled: filled,
        label: const [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ][day - 1],
        excludeSemantics: true,
        child: GestureDetector(
          key: dayKey(day),
          behavior: HitTestBehavior.opaque,
          onTap: () => onToggle!(day),
          child: SizedBox(
            width: V3Size.minTapTarget - V3Space.xs,
            height: V3Size.minTapTarget,
            child: Center(child: dot),
          ),
        ),
      );
    }

    return Wrap(
      spacing: onToggle == null ? V3Space.xs : 0,
      runSpacing: V3Space.xs,
      children: [for (var d = 1; d <= 7; d++) circle(d)],
    );
  }
}

/// The ink switch of "Show on calendar" (486:28763).
class V3TimeSwitch extends StatelessWidget {
  final bool on;
  const V3TimeSwitch({super.key, required this.on});

  @override
  Widget build(BuildContext context) => Container(
    width: V3Size.switchWidth,
    height: V3Size.switchHeight,
    padding: const EdgeInsets.all(V3Space.xxs + 1),
    decoration: ShapeDecoration(
      color: on ? V3Colors.ink : V3Colors.bg,
      shape: CoveShape.border(
        V3Radius.pill,
        side: on ? BorderSide.none : const BorderSide(color: V3Colors.midMark),
        smoothing: 0,
      ),
    ),
    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      width: V3Size.switchHeight - V3Space.sm + V3Space.xxs,
      height: V3Size.switchHeight - V3Space.sm + V3Space.xxs,
      decoration: BoxDecoration(
        color: on ? V3Colors.paper : V3Colors.midMark,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// Two buttons side by side, stacked when the text is large.
class V3TimeSheetActions extends StatelessWidget {
  final Widget first;
  final Widget? second;
  const V3TimeSheetActions({super.key, required this.first, this.second});

  @override
  Widget build(BuildContext context) {
    if (second == null) return first;
    if (timeSheetStacked(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: V3Space.sm),
          second!,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: V3Space.sheetTopPadding),
        Expanded(child: second!),
      ],
    );
  }
}
