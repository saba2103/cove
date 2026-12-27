// The maths behind the V3.14h pickers (prototype `wave9.js` `TP_*` and
// `wave10.js` `P3`): the time ruler's steps, clashes, the next dates of a day
// of the month, reminder times, repeat patterns and what a goal date takes.

import '../time/time_format.dart';

/// The ruler stops every 15 minutes (change 59).
const int kPickerTimeStep = 15;

/// The last stop of the ruler, 11:45 PM.
const int kPickerTimeLast = 24 * 60 - kPickerTimeStep;

/// Pixels between two stops on the ruler (change 59: 16 px apart).
const double kPickerTimeStepPx = 16;

/// The prototype's OFTEN list (`TP_OFTEN`), used when there is no history.
const List<int> kPickerOftenFallback = [
  18 * 60 + 35,
  19 * 60,
  19 * 60 + 30,
  20 * 60,
  21 * 60,
];

/// Snaps [minutes] to the nearest ruler stop inside the day.
int snapPickerTime(num minutes) =>
    ((minutes / kPickerTimeStep).round() * kPickerTimeStep).clamp(
      0,
      kPickerTimeLast,
    );

/// AM | PM: a tap jumps 12 hours and keeps the minutes.
int pickerTimeHalf(int minutes, {required bool pm}) {
  if (pm) return minutes < 720 ? minutes + 720 : minutes;
  return minutes >= 720 ? minutes - 720 : minutes;
}

/// Something already on the day: a soft grey band on the ruler.
class V3BusyBand {
  final int start;
  final int end;
  final String name;
  const V3BusyBand(this.start, this.end, this.name);

  @override
  bool operator ==(Object other) =>
      other is V3BusyBand &&
      other.start == start &&
      other.end == end &&
      other.name == name;

  @override
  int get hashCode => Object.hash(start, end, name);
}

/// The band [minutes] lands inside, or null.
V3BusyBand? pickerClashAt(int minutes, List<V3BusyBand> busy) {
  for (final b in busy) {
    if (minutes >= b.start && minutes < b.end) return b;
  }
  return null;
}

/// The bands [minutes] lands inside, in their order.
List<V3BusyBand> pickerBandsAt(int minutes, List<V3BusyBand> busy) => [
  for (final b in busy)
    if (minutes >= b.start && minutes < b.end) b,
];

/// How a band's name sits on the ruler (V3.21x, PROPOSED 2).
enum V3RulerNameFit { whole, clipped, hidden }

/// Pixels a whole name keeps free before the next band (V3.21x).
const double kPickerNameSpare = 4;

/// The least room a clipped name is drawn in (V3.21x).
const double kPickerNameMinRoom = 32;

/// Whole when the name fits its [room] with 4 px to spare, clipped with "…"
/// from 32 px, hidden under that.
V3RulerNameFit pickerNameFit(double nameWidth, double room) {
  if (nameWidth + kPickerNameSpare <= room) return V3RulerNameFit.whole;
  if (room >= kPickerNameMinRoom) return V3RulerNameFit.clipped;
  return V3RulerNameFit.hidden;
}

/// The room for each band's name, in the order of [busy]: from the band's
/// left edge [x] to the left edge of the next band that starts after it, or
/// to [end] (the ruler's visible end). Of bands that start together the
/// first keeps the room and the others get none.
List<double> pickerNameRooms(
  List<V3BusyBand> busy,
  double Function(int minutes) x,
  double end,
) => [
  for (var i = 0; i < busy.length; i++)
    () {
      final s = busy[i].start;
      var limit = end;
      for (var j = 0; j < busy.length; j++) {
        final o = busy[j].start;
        if (o == s && j < i) return 0.0;
        if (o > s) limit = limit < x(o) ? limit : x(o);
      }
      final room = limit - x(s);
      return room < 0 ? 0.0 : room;
    }(),
];

/// The line under the ruler when a name under the marker is clipped or
/// hidden (V3.21x, PROPOSED 2): "Dentist, 3 to 4 PM", "Dentist and Gym, 3 to
/// 4 PM"; the time is where the bands overlap.
String pickerBusyLine(List<V3BusyBand> under, {bool use24Hour = false}) {
  final names = under.map((b) => b.name).toList();
  final joined = names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  var start = under.first.start;
  var end = under.first.end;
  for (final b in under) {
    if (b.start > start) start = b.start;
    if (b.end < end) end = b.end;
  }
  final range = use24Hour
      ? formatClockRange24(start, end)
      : formatClockRange(start, end);
  return '$joined, $range';
}

/// "Clashes with Call with Amma, 7 to 7:30 PM." (change 59).
String pickerClashLine(V3BusyBand b) =>
    'Clashes with ${b.name}, ${formatClockRange(b.start, b.end)}.';

/// The five times used most for this kind of thing, most used first; the
/// prototype's list with no history (PROPOSED 5).
List<int> pickerOftenTimes(Iterable<int> used, {int max = 5}) {
  final counts = <int, int>{};
  for (final m in used) {
    counts[m] = (counts[m] ?? 0) + 1;
  }
  if (counts.isEmpty) return kPickerOftenFallback;
  final order = counts.keys.toList()
    ..sort((a, b) {
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return order.take(max).toList();
}

/// `1st`, `2nd`, `12th`, `23rd`.
String pickerOrdinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

const List<String> pickerMonthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const List<String> pickerMonthLong = [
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

const List<String> pickerWeekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> pickerWeekdayPlural = [
  'Mondays',
  'Tuesdays',
  'Wednesdays',
  'Thursdays',
  'Fridays',
  'Saturdays',
  'Sundays',
];

int pickerDaysInMonth(int year, int month) =>
    DateTime.utc(year, month + 1, 0).day;

/// The day [day] falls on in [year]/[month]: short months use their last day
/// for 29, 30 and 31; [lastDay] is always the last day.
int pickerDayIn(int year, int month, int day, {bool lastDay = false}) {
  final n = pickerDaysInMonth(year, month);
  return lastDay ? n : day.clamp(1, n);
}

/// The next [count] dates of "the [day]th, every month" from [today]
/// (today counts).
List<DateTime> pickerNextMonthly(
  DateTime today,
  int day, {
  bool lastDay = false,
  int count = 3,
}) {
  final t = DateTime.utc(today.year, today.month, today.day);
  final out = <DateTime>[];
  var y = t.year;
  var m = t.month;
  while (out.length < count) {
    final d = DateTime.utc(y, m, pickerDayIn(y, m, day, lastDay: lastDay));
    if (!d.isBefore(t)) out.add(d);
    m++;
    if (m > 12) {
      m = 1;
      y++;
    }
  }
  return out;
}

/// `12 Nov`.
String pickerDayMonth(DateTime d) =>
    '${d.day} ${pickerMonthShort[d.month - 1]}';

/// `Sat 24 Oct`.
String pickerWeekdayDayMonth(DateTime d) =>
    '${pickerWeekdayShort[d.weekday - 1]} ${pickerDayMonth(d)}';

/// `Mar 2027`.
String pickerMonthYear(int year, int month) =>
    '${pickerMonthShort[month - 1]} $year';

// ---------------------------------------------------------------- Remind

/// "The evening before" rings at 8 PM the day before (change 63); stored as
/// minutes before the start so the reminder code needs no new kind.
const int kPickerEveningMinute = 20 * 60;

/// Minutes before [start] that land on 8 PM the day before.
int pickerEveningBefore(int start) => start + (24 * 60 - kPickerEveningMinute);

/// The Remind rows in minutes before (change 63); `null` is No reminder, and
/// the evening before is worked out from the start.
const List<int> kPickerRemindMinutes = [0, 5, 10, 15, 30, 60];

/// "At the time", "10 min before", "1 h before", "The evening before",
/// "No reminder".
String pickerRemindName(int? minutes, int start) {
  if (minutes == null) return 'No reminder';
  if (minutes == pickerEveningBefore(start)) return 'The evening before';
  if (minutes == 0) return 'At the time';
  if (minutes % 1440 == 0) {
    final d = minutes ~/ 1440;
    return '$d ${d == 1 ? 'day' : 'days'} before';
  }
  return '${pickerTakesName(minutes)} before';
}

/// The time a reminder rings, `7:20 PM`, or `8 PM` the evening before.
String pickerRemindRings(int minutes, int start) {
  if (minutes == pickerEveningBefore(start)) {
    return formatClock(kPickerEveningMinute);
  }
  return formatClockFull(start - minutes);
}

/// "Rings at 7:20 PM, on both phones." (change 63).
String pickerRemindLine(int? minutes, int start, {required bool bothPhones}) {
  if (minutes == null) return 'Cove stays quiet. Add one any time.';
  final phones = bothPhones ? ', on both phones' : '';
  if (minutes == pickerEveningBefore(start)) {
    return 'Rings at ${formatClock(kPickerEveningMinute)} the day before$phones.';
  }
  return 'Rings at ${pickerRemindRings(minutes, start)}$phones.';
}

// ------------------------------------------------------- Remind (days)

/// "On the day", "1 day before", "1 week before".
String pickerRemindDaysName(int? days) => switch (days) {
  null => 'No reminder',
  0 => 'On the day',
  1 => '1 day before',
  7 => '1 week before',
  final d => '$d days before',
};

// ---------------------------------------------------------- How long

/// How long it takes (change 63): 5, 10, 15, 30, 45 min, 1 h, 2 h.
const List<int> kPickerTakesMinutes = [5, 10, 15, 30, 45, 60, 120];

/// `15 min`, `1 h`, `1 h 30 min`.
String pickerTakesName(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

/// "7:30 to 7:45 PM, in your day".
String pickerTakesLine(int start, int minutes) =>
    '${formatClockRangeFull(start, start + minutes)}, in your day';

// ----------------------------------------------------------- Repeats

/// The plan's repeat, as the Repeats rows name it (change 63).
enum PickerRepeat { once, everyDay, weekdays, everyWeek, everyMonth, everyYear }

String pickerRepeatName(PickerRepeat r) => switch (r) {
  PickerRepeat.once => 'Once',
  PickerRepeat.everyDay => 'Every day',
  PickerRepeat.weekdays => 'Weekdays',
  PickerRepeat.everyWeek => 'Every week',
  PickerRepeat.everyMonth => 'Every month',
  PickerRepeat.everyYear => 'Every year',
};

/// The pattern in words for a plan on [day] (change 63).
String pickerRepeatPattern(PickerRepeat r, DateTime day) => switch (r) {
  PickerRepeat.once => pickerWeekdayDayMonth(day),
  PickerRepeat.everyDay =>
    'From ${pickerWeekdayShort[day.weekday - 1]} ${day.day}',
  PickerRepeat.weekdays => 'Mon to Fri',
  PickerRepeat.everyWeek => pickerWeekdayPlural[day.weekday - 1],
  PickerRepeat.everyMonth => 'The ${pickerOrdinal(day.day)}',
  PickerRepeat.everyYear => 'Every ${pickerDayMonth(day)}',
};

/// The next dates of a plan on [day] repeating [r].
List<DateTime> pickerRepeatNext(PickerRepeat r, DateTime day, {int count = 3}) {
  final d = DateTime.utc(day.year, day.month, day.day);
  DateTime add(int n) => DateTime.utc(d.year, d.month, d.day + n);
  switch (r) {
    case PickerRepeat.once:
      return [d];
    case PickerRepeat.everyDay:
      return [for (var i = 0; i < count; i++) add(i)];
    case PickerRepeat.weekdays:
      final out = <DateTime>[];
      for (var i = 0; out.length < count; i++) {
        final x = add(i);
        if (x.weekday <= 5) out.add(x);
      }
      return out;
    case PickerRepeat.everyWeek:
      return [for (var i = 0; i < count; i++) add(7 * i)];
    case PickerRepeat.everyMonth:
      return [
        for (var i = 0; i < count; i++)
          DateTime.utc(
            d.year,
            d.month + i,
            pickerDayIn(
              DateTime.utc(d.year, d.month + i).year,
              DateTime.utc(d.year, d.month + i).month,
              d.day,
            ),
          ),
      ];
    case PickerRepeat.everyYear:
      return [
        for (var i = 0; i < 2; i++)
          DateTime.utc(
            d.year + i,
            d.month,
            pickerDayIn(d.year + i, d.month, d.day),
          ),
      ];
  }
}

/// "Next: Sat 24 Oct, Sat 31 Oct, Sat 7 Nov." (change 63); "Just Sat 24
/// Oct." for once (prototype).
String pickerRepeatLine(PickerRepeat r, DateTime day) {
  final next = pickerRepeatNext(r, day);
  return switch (r) {
    PickerRepeat.once => 'Just ${pickerWeekdayDayMonth(next.single)}.',
    PickerRepeat.everyMonth => 'Next: ${next.map(pickerDayMonth).join(', ')}.',
    PickerRepeat.everyYear =>
      'Next: ${next.map((x) => '${pickerDayMonth(x)} ${x.year}').join(', ')}.',
    _ => 'Next: ${next.map(pickerWeekdayDayMonth).join(', ')}.',
  };
}

// ----------------------------------------------------------- By when

/// The By when choices, months on from today (prototype: Mar 2027, Jun 2027,
/// Dec 2027, Jun 2028 from Oct 2026).
const List<int> kPickerByWhenMonthsOn = [5, 8, 14, 20];

/// Months from [today]'s month to [year]/[month], at least 1.
int pickerMonthsUntil(DateTime today, int year, int month) {
  final n = (year - today.year) * 12 + (month - today.month);
  return n < 1 ? 1 : n;
}

/// What [left] needs a month to be in by [year]/[month] (whole rupees,
/// rounded up, as the goal's own put-in card does).
int pickerByWhenPerMonth(num left, DateTime today, int year, int month) {
  if (left <= 0) return 0;
  return (left / pickerMonthsUntil(today, year, month)).ceil();
}

/// `YYYY-MM`.
String pickerMonthKey(int year, int month) =>
    '$year-${month.toString().padLeft(2, '0')}';

/// The By when months: the four of the prototype from [today], plus [current]
/// (a `YYYY-MM`) when it is not one of them, in order.
List<(int, int)> pickerByWhenMonths(DateTime today, {String? current}) {
  final out = <(int, int)>[
    for (final n in kPickerByWhenMonthsOn)
      (
        DateTime.utc(today.year, today.month + n).year,
        DateTime.utc(today.year, today.month + n).month,
      ),
  ];
  final c = parsePickerMonthKey(current);
  if (c != null && !out.contains(c)) {
    out
      ..add(c)
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  }
  return out;
}

(int, int)? parsePickerMonthKey(String? key) {
  if (key == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
  if (m == null) return null;
  return (int.parse(m.group(1)!), int.parse(m.group(2)!));
}

// ------------------------------------------------- V3.14i: Which fund

/// One line on what a fund is (change 61; Figma Which fund `692:45908`),
/// read from the words in its name, or null when the name says nothing.
String? pickerFundKindLine(String name) {
  final n = name.toLowerCase();
  if (n.contains('small cap')) return 'Small cap, rides higher and lower';
  if (n.contains('flexi')) return 'Flexi cap';
  if (n.contains('liquid')) return 'Liquid, for the short term';
  if (n.contains('index') || n.contains('nifty 50')) return 'Index, the top 50';
  return null;
}

// --------------------------------------------------- V3.14i: Pause

/// The four lengths of Pause a habit (change 61), in days.
const List<int> kPickerPauseDays = [1, 3, 7, 14];

/// The days the Pause strip shows: today and the two weeks after it.
const int kPickerPauseStripDays = 15;

/// `1 day`, `3 days`, `1 week`, `2 weeks`.
String pickerPauseName(int days) => switch (days) {
  1 => '1 day',
  7 => '1 week',
  14 => '2 weeks',
  _ => '$days days',
};

/// `Back on Sat 24 Oct` (change 61).
String pickerPauseHero(DateTime back) =>
    'Back on ${pickerWeekdayDayMonth(back)}';

// ---------------------------------------------------- V3.14i: Move

/// The ways to move a plan (change 61; prototype `P3.move`).
enum PickerMove { laterToday, tomorrow, weekend }

/// `Later today`, `Tomorrow, same time`, `This weekend`.
String pickerMoveName(PickerMove m) => switch (m) {
  PickerMove.laterToday => 'Later today',
  PickerMove.tomorrow => 'Tomorrow, same time',
  PickerMove.weekend => 'This weekend',
};

/// Later today: an hour and a half after the plan, on the next half hour.
const int kPickerMoveLaterMinutes = 90;

/// Where [m] puts a plan that starts [start] minutes into [day]: the new
/// day and start, or null when it does not fit (Later today past midnight).
({DateTime day, int start})? pickerMoveSlot(
  PickerMove m,
  DateTime day,
  int start,
  int length,
) {
  final d = DateTime.utc(day.year, day.month, day.day);
  switch (m) {
    case PickerMove.laterToday:
      final raw = start + kPickerMoveLaterMinutes;
      final at = (raw + 29) ~/ 30 * 30;
      if (at + length > 24 * 60) return null;
      return (day: d, start: at);
    case PickerMove.tomorrow:
      return (day: d.add(const Duration(days: 1)), start: start);
    case PickerMove.weekend:
      // The next Saturday after the plan's day (a Saturday plan goes to
      // Sunday).
      final toSat = (DateTime.saturday - d.weekday) % 7;
      final ahead = toSat == 0 ? 1 : toSat;
      return (day: d.add(Duration(days: ahead)), start: start);
  }
}

/// `Wed 21 · 9 PM` (prototype `P3.move`).
String pickerMoveWhen(DateTime day, int start) =>
    '${formatDayShort(day)} · ${formatClock(start)}';

/// `Now Wed 21 Oct, 7:30 PM. Ancy gets told once you pick.` (change 61);
/// without the second sentence when the plan is the viewer's own.
String pickerMoveLine(DateTime day, int start, {String? tells}) {
  final now = 'Now ${pickerWeekdayDayMonth(day)}, ${formatClock(start)}.';
  return tells == null ? now : '$now $tells gets told once you pick.';
}
