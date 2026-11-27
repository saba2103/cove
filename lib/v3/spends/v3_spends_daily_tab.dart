import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

const List<String> _kWeekdayLetters = <String>[
  'M',
  'T',
  'W',
  'T',
  'F',
  'S',
  'S',
];

const List<String> _kShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _kFullWeekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _kFullMonths = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Body of the `Daily` sub-tab on the v3 Spends page (`V3.2h` item 1;
/// Figma `486:13618` `Spends (v2 · Daily tab)`, `02-design/components.md:46`,
/// and `03-prototype/src/spends.js` `dailyTab()`):
/// - Monday–Sunday month calendar grid (`M T W T F S S`, `5dp` gaps, `9dp`
///   squircle cells):
///   - **Quiet past day** (`dayTotal == 0`, `!isToday`, `!isFuture`):
///     transparent fill, `1dp` [V3Colors.line] border, day number only (no
///     noisy `₹0`), tappable to open the Day sheet (`"Nothing that day."` +
///     `"Add a spend"`).
///   - **Active past day**: [V3Colors.paper] fill, `1dp` [V3Colors.good]
///     (under/at daily budget — WCAG `3.04:1` on `bg` substitute for `#8EB759`),
///     [V3Colors.spendOver] (`#D44C4C`, `3.44:1` on `bg` when over daily budget),
///     or [V3Colors.midMark] when no budget is set, with day number + compact
///     [CoveAmount] (`₹820`, `₹9.2K`).
///   - **Today** (`isToday`): marked with [V3Colors.paper] fill and `1.5dp`
///     [V3Colors.ink] border (`486:13726`), showing day number + compact
///     [CoveAmount] (`₹5.6K`, or `₹0` in [V3Colors.graphite] when quiet).
///   - **Future days** (`isFuture`): transparent fill, `1dp` [V3Colors.line]
///     border, day number only, disabled.
/// - Legend row beneath the grid: `"Under ₹1,613"`, `"Over"`, and `"Tap a day"`.
/// - Reflows cleanly to a 2- or 3-column accessible day grid with short weekday
///   labels (`"Thu 1"`) at large text scales (`constraints.maxWidth / textScale < 220`)
///   so `200%` text scale at `320dp` never clips or truncates.
class V3SpendsDailyTab extends ConsumerWidget {
  static const ValueKey<String> calendarGridKey =
      ValueKey<String>('v3_spends_daily_calendar_grid');
  static const ValueKey<String> legendKey =
      ValueKey<String>('v3_spends_daily_legend');

  static ValueKey<String> dayCellKey(int day) =>
      ValueKey<String>('v3_spends_daily_day_$day');

  final ValueChanged<DailySpendPoint>? onTapDay;

  const V3SpendsDailyTab({
    super.key,
    this.onTapDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(v3ActiveDailySpendSeriesProvider);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          key: calendarGridKey,
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : V3Size.contentDesignWidth;
            final effectiveCols = maxW / textScale;

            if (effectiveCols >= 220.0) {
              return _buildSevenColumnMonthGrid(series);
            }
            final columns = effectiveCols >= 145.0 ? 3 : 2;
            return _buildReflowDayGrid(series, columns: columns);
          },
        ),
        const SizedBox(height: V3Space.gridGap),
        _V3DailyCalendarLegend(
          key: legendKey,
          dailyBudget: series.dailyBudget,
        ),
      ],
    );
  }

  Widget _buildSevenColumnMonthGrid(DailySpendSeries series) {
    final leading = series.leadingWeekdayOffset;
    final totalSlots = leading + series.daysInMonth;
    final rowCount = (totalSlots / 7).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (var c = 0; c < 7; c++) ...[
                if (c > 0) const SizedBox(width: V3Space.calendarGap),
                Expanded(
                  child: Text(
                    _kWeekdayLetters[c],
                    textAlign: TextAlign.center,
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: V3Space.navPadding),
        for (var r = 0; r < rowCount; r++) ...[
          if (r > 0) const SizedBox(height: V3Space.calendarGap),
          Row(
            children: [
              for (var c = 0; c < 7; c++) ...[
                if (c > 0) const SizedBox(width: V3Space.calendarGap),
                Expanded(
                  child: _buildGridSlot(
                    series: series,
                    slotIndex: r * 7 + c,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGridSlot({
    required DailySpendSeries series,
    required int slotIndex,
  }) {
    final dayIndex = slotIndex - series.leadingWeekdayOffset;
    if (dayIndex < 0 || dayIndex >= series.days.length) {
      return const SizedBox(height: V3Size.calendarCellHeight);
    }
    final point = series.days[dayIndex];
    return _V3DailyCalendarCell(
      key: dayCellKey(point.day),
      point: point,
      dailyBudget: series.dailyBudget,
      includeWeekdayPrefix: false,
      scaleDownAmountToFit: true,
      onTap: (!point.isFuture && onTapDay != null)
          ? () => onTapDay!(point)
          : null,
    );
  }

  Widget _buildReflowDayGrid(
    DailySpendSeries series, {
    required int columns,
  }) {
    final rowCount = (series.days.length / columns).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rowCount; r++) ...[
          if (r > 0) const SizedBox(height: V3Space.calendarGap),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: V3Space.calendarGap),
                Expanded(
                  child: (r * columns + c < series.days.length)
                      ? _V3DailyCalendarCell(
                          key: dayCellKey(series.days[r * columns + c].day),
                          point: series.days[r * columns + c],
                          dailyBudget: series.dailyBudget,
                          includeWeekdayPrefix: true,
                          scaleDownAmountToFit: false,
                          onTap: (!series.days[r * columns + c].isFuture &&
                                  onTapDay != null)
                              ? () => onTapDay!(series.days[r * columns + c])
                              : null,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _V3DailyCalendarCell extends StatelessWidget {
  final DailySpendPoint point;
  final int? dailyBudget;
  final bool includeWeekdayPrefix;
  final bool scaleDownAmountToFit;
  final VoidCallback? onTap;

  const _V3DailyCalendarCell({
    super.key,
    required this.point,
    required this.dailyBudget,
    required this.includeWeekdayPrefix,
    required this.scaleDownAmountToFit,
    this.onTap,
  });

  String _composeSemanticLabel() {
    final fullDate =
        '${_kFullWeekdays[(point.date.weekday - 1).clamp(0, 6)]} ${point.day} ${_kFullMonths[(point.date.month - 1).clamp(0, 11)]}';
    if (point.isFuture) {
      return '$fullDate, upcoming.';
    }
    final prefix = point.isToday ? 'Today, $fullDate' : fullDate;
    if (point.isQuiet) {
      return '$prefix, nothing spent.';
    }
    final spentStr = '₹${formatCoveAmount(point.dayTotal)}';
    if (dailyBudget == null || dailyBudget! <= 0) {
      return '$prefix, $spentStr spent.';
    }
    final status =
        point.isOverDailyBudget ? 'over daily budget' : 'under daily budget';
    return '$prefix, $spentStr spent, $status.';
  }

  @override
  Widget build(BuildContext context) {
    final showCardFill = !point.isFuture && (!point.isQuiet || point.isToday);
    final showAmount = showCardFill;

    final Color fillColor = showCardFill ? V3Colors.paper : Colors.transparent;
    final BorderSide side;
    if (point.isToday) {
      side = const BorderSide(
        color: V3Colors.ink,
        width: V3Size.iconStroke,
      );
    } else if (point.isFuture || point.isQuiet) {
      side = const BorderSide(
        color: V3Colors.line,
        width: V3Size.hairline,
      );
    } else if (dailyBudget == null || dailyBudget! <= 0) {
      side = const BorderSide(
        color: V3Colors.midMark,
        width: V3Size.hairline,
      );
    } else if (point.isOverDailyBudget) {
      side = const BorderSide(
        color: V3Colors.spendOver,
        width: V3Size.hairline,
      );
    } else {
      side = const BorderSide(
        color: V3Colors.good,
        width: V3Size.hairline,
      );
    }

    final shape = CoveShape.border(
      V3Radius.calendarCell,
      side: side,
      smoothing: V3Radius.smoothing,
    );

    final dayLabelText = includeWeekdayPrefix
        ? '${_kShortWeekdays[(point.date.weekday - 1).clamp(0, 6)]} ${point.day}'
        : '${point.day}';

    final Widget dayHeader = includeWeekdayPrefix
        ? V3InlineMonoText(
            text: dayLabelText,
            proseStyle: V3Text.tinyCaps.copyWith(
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: V3Colors.graphite,
            ),
            monoStyle: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              color: V3Colors.graphite,
            ),
          )
        : Text(
            dayLabelText,
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              color: V3Colors.graphite,
            ),
          );

    Widget? amountWidget;
    if (showAmount) {
      final rawAmount = CoveAmount(
        amount: point.dayTotal,
        compact: true,
        style: V3Text.monoCaps.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
        ),
        color: point.isQuiet ? V3Colors.graphite : V3Colors.ink,
      );
      amountWidget = scaleDownAmountToFit
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: rawAmount,
            )
          : rawAmount;
    }

    final cellVisual = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.calendarCellHeight),
      child: Material(
        color: fillColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              V3Space.calendarGap,
              V3Space.xs,
              V3Space.xs,
              V3Space.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                dayHeader,
                if (amountWidget != null) ...[
                  const SizedBox(height: V3Space.xs),
                  amountWidget,
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: !point.isFuture,
      enabled: !point.isFuture && onTap != null,
      selected: point.isToday,
      onTap: onTap,
      label: _composeSemanticLabel(),
      excludeSemantics: true,
      child: cellVisual,
    );
  }
}

class _V3DailyCalendarLegend extends StatelessWidget {
  final int? dailyBudget;

  const _V3DailyCalendarLegend({
    super.key,
    required this.dailyBudget,
  });

  @override
  Widget build(BuildContext context) {
    final hasDailyBudget = dailyBudget != null && dailyBudget! > 0;
    return Wrap(
      spacing: V3Space.cardPadding,
      runSpacing: V3Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasDailyBudget) ...[
          _V3LegendSwatchLabel(
            outlineColor: V3Colors.good,
            label: 'Under ₹${formatCoveAmount(dailyBudget!)}',
          ),
          const _V3LegendSwatchLabel(
            outlineColor: V3Colors.spendOver,
            label: 'Over',
          ),
        ],
        Text(
          'Tap a day',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

class _V3LegendSwatchLabel extends StatelessWidget {
  final Color outlineColor;
  final String label;

  const _V3LegendSwatchLabel({
    required this.outlineColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: V3Size.legendDot,
            height: V3Size.legendDot,
            decoration: CoveShape.decoration(
              V3Radius.swatch,
              side: BorderSide(
                color: outlineColor,
                width: V3Size.iconStroke,
              ),
              smoothing: V3Radius.smoothing,
            ),
          ),
        ),
        const SizedBox(width: V3Space.navPadding),
        V3InlineMonoText(
          text: label,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
  }
}
