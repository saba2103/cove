import 'package:flutter/material.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../widgets/v3_widgets.dart';
import 'picker_maths.dart';

// The four plain pickers of change 63 (Figma How long `692:45641`, Remind
// `692:45757`, Repeats `692:45799`, By when `692:45877`; prototype
// `wave10.js` `P3.takes`, `remind`, `repeats`, `bywhen`): the hero, the line
// saying what the pick means, and options that each carry their own meaning.
// One tap picks and closes.

/// How long it takes: chips, four to a row (change 63). Resolves to minutes.
/// Without a [start] (a to-do, V3.19h) there is no "in your day" line; with
/// [picked] false no chip is marked (nothing chosen yet).
Future<int?> showV3TakesPicker(
  BuildContext context, {
  required int minutes,
  int? start,
  bool picked = true,
}) async {
  final r = await V3Picker.show<int>(
    context,
    builder: (_) => V3Picker(
      label: 'How long it takes',
      hero: minutes % 60 == 0 && minutes >= 60
          ? V3PickerHero.amount('${minutes ~/ 60}', unit: 'h')
          : V3PickerHero.amount('$minutes', unit: 'min'),
      line: start == null ? null : pickerTakesLine(start, minutes),
      rule: false,
      chooser: V3PickerChipGrid<int>(
        options: [
          for (final m in kPickerTakesMinutes)
            V3PickerOption(m, pickerTakesName(m)),
        ],
        isPicked: (m) => picked && m == minutes,
      ),
    ),
  );
  return r?.value;
}

/// Remind, in minutes before [start] (change 63): each row says when it
/// rings. Resolves to a record so No reminder differs from closing.
Future<({int? minutes})?> showV3RemindPicker(
  BuildContext context, {
  required int? minutes,
  required int start,
  bool bothPhones = false,
  String label = 'Remind',
  String? foot,
}) async {
  final evening = pickerEveningBefore(start);
  final r = await V3Picker.show<int?>(
    context,
    builder: (_) => V3Picker(
      label: label,
      foot: foot,
      hero: V3PickerHero.word(pickerRemindName(minutes, start)),
      line: pickerRemindLine(minutes, start, bothPhones: bothPhones),
      chooser: V3PickerRows<int?>(
        options: [
          for (final m in kPickerRemindMinutes)
            V3PickerOption(
              m,
              pickerRemindName(m, start),
              pickerRemindRings(m, start),
            ),
          V3PickerOption(
            evening,
            'The evening before',
            pickerRemindRings(evening, start),
          ),
          const V3PickerOption(null, 'No reminder', 'Off'),
        ],
        isPicked: (m) => m == minutes,
      ),
    ),
  );
  return r == null ? null : (minutes: r.value);
}

/// Remind, in days before a due date ([options], `null` for No reminder):
/// each row says the date it rings, from [nextDue].
// NO-FRAME: Remind in days (bills, loans, SIPs). Built from the Remind
// pop-up of change 63 with the rows' times as dates; the line "Rings on Thu
// 5 Nov." is PROPOSED.
Future<({int? days})?> showV3RemindDaysPicker(
  BuildContext context, {
  required int? days,
  required List<int?> options,
  DateTime? nextDue,
}) async {
  String? on(int? d) {
    if (d == null) return 'Off';
    final due = nextDue;
    if (due == null) return null;
    return pickerWeekdayDayMonth(
      DateTime.utc(due.year, due.month, due.day - d),
    );
  }

  final rings = on(days);
  final r = await V3Picker.show<int?>(
    context,
    builder: (_) => V3Picker(
      label: 'Remind me',
      hero: V3PickerHero.word(pickerRemindDaysName(days)),
      line: days == null
          ? 'Cove stays quiet. Add one any time.'
          : rings == null
          ? null
          : 'Rings on $rings.',
      chooser: V3PickerRows<int?>(
        options: [
          for (final d in options)
            V3PickerOption(d, pickerRemindDaysName(d), on(d)),
        ],
        isPicked: (d) => d == days,
      ),
    ),
  );
  return r == null ? null : (days: r.value);
}

/// Repeats for a plan on [day] (change 63): each row says the pattern.
Future<PickerRepeat?> showV3RepeatsPicker(
  BuildContext context, {
  required PickerRepeat? current,
  required DateTime day,
  String? foot,
}) async {
  final r = await V3Picker.show<PickerRepeat>(
    context,
    builder: (_) => V3Picker(
      label: 'Repeats',
      foot: foot,
      hero: current == null
          ? null
          : V3PickerHero.word(pickerRepeatName(current)),
      line: current == null ? null : pickerRepeatLine(current, day),
      chooser: V3PickerRows<PickerRepeat>(
        options: [
          for (final p in PickerRepeat.values)
            V3PickerOption(p, pickerRepeatName(p), pickerRepeatPattern(p, day)),
        ],
        isPicked: (p) => p == current,
      ),
    ),
  );
  return r?.value;
}

/// By when for a goal with [left] still to put in (change 63): each month
/// says what it takes a month. Resolves to a `YYYY-MM`, or null for No date.
Future<({String? monthKey})?> showV3ByWhenPicker(
  BuildContext context, {
  required String? monthKey,
  required num left,
  required DateTime today,
}) async {
  final months = pickerByWhenMonths(today, current: monthKey);
  final picked = parsePickerMonthKey(monthKey);
  String perMonth(int y, int m) =>
      formatCoveAmount(pickerByWhenPerMonth(left, today, y, m), symbol: '₹');
  final r = await V3Picker.show<String?>(
    context,
    builder: (_) => V3Picker(
      label: 'By when',
      hero: picked == null
          ? const V3PickerHero.word('No date')
          : V3PickerHero.amount(
              perMonth(picked.$1, picked.$2),
              unit: 'a month',
            ),
      line: picked == null
          ? 'Put in what suits you. Cove won’t nudge.'
          : 'Puts the last ${formatCoveAmount(left, symbol: '₹')} in by '
                '${pickerMonthYear(picked.$1, picked.$2)}.',
      chooser: V3PickerRows<String?>(
        options: [
          for (final (y, m) in months)
            V3PickerOption(
              pickerMonthKey(y, m),
              pickerMonthYear(y, m),
              '${perMonth(y, m)} a month',
            ),
          const V3PickerOption(null, 'No date', 'Any amount'),
        ],
        isPicked: (k) => k == monthKey,
      ),
    ),
  );
  return r == null ? null : (monthKey: r.value);
}
