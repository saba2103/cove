// Time labels shared by the Time maths (`V3.7b`). Forms come from the
// Phase 7 frames: "7 PM", "7:30 PM", "5:30 to 7:30 PM", "3h 30 min",
// "Fri 23".

const List<String> _weekdayShort = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// `7 PM`, `7:30 PM`, `12 AM` for wall minutes from midnight.
String formatClock(int minutes, {bool withPeriod = true}) {
  final m = ((minutes % 1440) + 1440) % 1440;
  final h24 = m ~/ 60;
  final min = m % 60;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final base = min == 0 ? '$h12' : '$h12:${min.toString().padLeft(2, '0')}';
  if (!withPeriod) return base;
  return '$base ${h24 < 12 ? 'AM' : 'PM'}';
}

/// `5:30 to 7:30 PM`, or `10 AM to 1 PM` when the halves differ.
String formatClockRange(int start, int end) {
  final samePeriod =
      ((start % 1440) < 720) == ((end % 1440) < 720) && end - start < 720;
  return '${formatClock(start, withPeriod: !samePeriod)} to ${formatClock(end)}';
}

/// `3h 30 min`, `1h`, `45 min`.
String formatDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '${h}h';
  return '${h}h $m min';
}

/// `Fri 23` for a civil date.
String formatDayShort(DateTime day) =>
    '${_weekdayShort[day.weekday - 1]} ${day.day}';

/// `7:00 PM`, `9:30` (always with minutes), as the plan and routine sheets
/// show a time (486:28606, 486:31426).
String formatClockFull(int minutes, {bool withPeriod = true}) {
  final m = ((minutes % 1440) + 1440) % 1440;
  final h24 = m ~/ 60;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final base = '$h12:${(m % 60).toString().padLeft(2, '0')}';
  if (!withPeriod) return base;
  return '$base ${h24 < 12 ? 'AM' : 'PM'}';
}

/// `7:00 to 7:30 PM`, or `10:00 AM to 1:00 PM` when the halves differ.
String formatClockRangeFull(int start, int end) {
  final samePeriod =
      ((start % 1440) < 720) == ((end % 1440) < 720) && end - start < 720;
  return '${formatClockFull(start, withPeriod: !samePeriod)} to '
      '${formatClockFull(end)}';
}

/// `17:00`, for a phone set to the 24-hour clock.
String formatClock24(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';
}

/// `13:00 to 17:00`, for a phone set to the 24-hour clock (V3.21o).
String formatClockRange24(int start, int end) =>
    '${formatClock24(start)} to ${formatClock24(end)}';
