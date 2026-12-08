import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'picker_maths.dart';

/// What the Day of the month picker gives back: a day (1 to 31), the last
/// day of the month, or cleared (an optional day, the card's Pay by).
class V3DayPick {
  final int day;
  final bool lastDay;
  final bool cleared;
  const V3DayPick(this.day) : lastDay = false, cleared = false;
  const V3DayPick.last() : day = 31, lastDay = true, cleared = false;
  const V3DayPick.clear() : day = 0, lastDay = false, cleared = true;
}

/// Shows the Day of the month picker (changes 59 and 61; Figma `692:45516`;
/// prototype `.pk-cal`): the hero "The 12th, every month", the next three
/// dates, the real current month drawn like the calendar, Last day of the
/// month and the short-month line. One tap picks and closes.
///
/// With [yearlyMonth] (a bill paid once a year) the calendar is that month in
/// its next year and the hero reads "15 Mar, every year".
Future<V3DayPick?> showV3DayOfMonthPicker(
  BuildContext context, {
  required int day,
  bool lastDay = false,
  required DateTime today,
  bool allowLastDay = true,
  bool allowClear = false,
  int? yearlyMonth,
}) async {
  final r = await V3Picker.show<V3DayPick>(
    context,
    builder: (_) => V3DayOfMonthPicker(
      day: day,
      lastDay: lastDay,
      today: today,
      allowLastDay: allowLastDay,
      allowClear: allowClear,
      yearlyMonth: yearlyMonth,
    ),
  );
  return r?.value;
}

class V3DayOfMonthPicker extends StatelessWidget {
  static const ValueKey<String> lastDayKey = ValueKey<String>(
    'v3_day_picker_last_day',
  );
  static const ValueKey<String> clearKey = ValueKey<String>(
    'v3_day_picker_clear',
  );
  static const ValueKey<String> monthKey = ValueKey<String>(
    'v3_day_picker_month',
  );
  static ValueKey<String> dayKey(int d) => ValueKey<String>('v3_day_picker_$d');

  static const String shortMonthsLine =
      'Short months use their last day for 29, 30 and 31.';

  /// A date cell's height in the pop-up (prototype `.pop .pk-cd`).
  static const double cellHeight = 40;

  final int day;
  final bool lastDay;
  final DateTime today;
  final bool allowLastDay;
  final bool allowClear;
  final int? yearlyMonth;

  const V3DayOfMonthPicker({
    super.key,
    required this.day,
    this.lastDay = false,
    required this.today,
    this.allowLastDay = true,
    this.allowClear = false,
    this.yearlyMonth,
  });

  (int, int) get _shown {
    final ym = yearlyMonth;
    if (ym == null) return (today.year, today.month);
    return (ym >= today.month ? today.year : today.year + 1, ym);
  }

  String get _hero {
    if (yearlyMonth != null) {
      final (y, m) = _shown;
      final d = pickerDayIn(y, m, day, lastDay: lastDay);
      return '$d ${pickerMonthShort[m - 1]}, every year';
    }
    if (lastDay) return 'Last day of the month';
    return 'The ${pickerOrdinal(day)}, every month';
  }

  String get _line {
    if (yearlyMonth != null) {
      final (y, m) = _shown;
      final d = DateTime.utc(y, m, pickerDayIn(y, m, day, lastDay: lastDay));
      final next = d.isBefore(DateTime.utc(today.year, today.month, today.day))
          ? DateTime.utc(y + 1, m, pickerDayIn(y + 1, m, day, lastDay: lastDay))
          : d;
      return 'Next: ${pickerDayMonth(next)} ${next.year}.';
    }
    final next = pickerNextMonthly(today, day, lastDay: lastDay);
    return 'Next: ${next.map(pickerDayMonth).join(', ')}.';
  }

  @override
  Widget build(BuildContext context) {
    final (y, m) = _shown;
    final days = pickerDaysInMonth(y, m);
    final lead = DateTime.utc(y, m).weekday - 1;
    final cells = <int?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= days; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final weekday = V3Text.tinyCaps.copyWith(color: V3Colors.graphite);

    return V3Picker(
      label: 'Which day of the month?',
      hero: V3PickerHero.word(_hero),
      line: _line,
      chooser: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.sm),
          Text(
            '${pickerMonthLong[m - 1]}, as it falls',
            key: monthKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final l in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(child: Text(l, style: weekday)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.sm),
          for (var r = 0; r < cells.length ~/ 7; r++)
            Padding(
              padding: EdgeInsets.zero,
              child: Row(
                children: [
                  for (final d in cells.sublist(r * 7, r * 7 + 7))
                    Expanded(
                      child: d == null
                          ? const SizedBox(height: cellHeight + V3Space.sm)
                          : _cell(context, d, m),
                    ),
                ],
              ),
            ),
          if (allowLastDay) ...[
            const SizedBox(height: V3Space.sm),
            _lastDay(context),
          ],
          if (allowClear) ...[
            const SizedBox(height: V3Space.xs),
            V3Button.quiet(
              key: clearKey,
              label: 'Clear',
              expand: true,
              onPressed: () => Navigator.of(
                context,
              ).pop(const V3Picked<V3DayPick>(V3DayPick.clear())),
            ),
          ],
          const SizedBox(height: V3Space.gridGap),
          V3InlineMonoText(
            text: shortMonthsLine,
            proseStyle: V3Picker.lineProse,
            monoStyle: V3Picker.lineMono,
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, int d, int month) {
    final on = !lastDay && d == day;
    void pick() =>
        Navigator.of(context).pop(V3Picked<V3DayPick>(V3DayPick(d)));
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: pickerOrdinal(d),
      excludeSemantics: true,
      onTap: pick,
      child: GestureDetector(
        key: dayKey(d),
        behavior: HitTestBehavior.opaque,
        onTap: pick,
        child: Container(
          height: cellHeight,
          margin: const EdgeInsets.symmetric(
            horizontal: V3Space.xxs,
            vertical: V3Space.xs,
          ),
          alignment: Alignment.center,
          decoration: on
              ? CoveShape.decoration(
                  V3Radius.event,
                  color: V3Colors.ink,
                  smoothing: V3Radius.smoothing,
                )
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$d',
              style: V3Text.monoDay.copyWith(
                color: on ? V3Colors.paper : V3Colors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lastDay(BuildContext context) {
    final on = lastDay;
    void pick() => Navigator.of(
      context,
    ).pop(const V3Picked<V3DayPick>(V3DayPick.last()));
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: 'Last day of the month',
      excludeSemantics: true,
      onTap: pick,
      child: Material(
        color: on ? V3Colors.ink : V3Colors.paper,
        shape: CoveShape.border(V3Radius.iconPlate, smoothing: V3Radius.smoothing),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: lastDayKey,
          onTap: pick,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            child: Center(
              child: Text(
                'Last day of the month',
                textAlign: TextAlign.center,
                style: V3Text.pill.copyWith(
                  color: on ? V3Colors.paper : V3Colors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
