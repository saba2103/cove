import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../free_together.dart';
import '../habit_maths.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import 'calendar_day_data.dart';

// The Calendar Week and Month pages (`V3.7e`, Figma 486:26934, 486:27237,
// 486:29282, 486:29576) as plain values. Pure: the providers pass rows in.
// The free-time maths runs once per day here, never while drawing.

/// Each bar line on the week chart is half an hour (486:26965, "30 min lines").
const int kWeekBarLineMinutes = 30;

/// The most lines a bar can hold before the week is scaled to fit (64dp of
/// 3dp lines in the frame).
const int kWeekBarMaxLines = 21;

/// From this minute today's free line says "tonight" rather than "today".
const int kTonightFromMinute = 17 * 60;

const List<String> _monthLong = <String>[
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

/// `October`.
String monthLong(int month) => _monthLong[month - 1];

/// `MON`.
String weekdayCaps(DateTime day) =>
    weekdayLong(day).substring(0, 3).toUpperCase();

/// `Wed 21 Oct`.
String dayMonthShort(DateTime day) =>
    '${formatDayShort(day)} ${monthShort(day.month)}';

/// `19 to 25 Oct`, `28 Sep to 4 Oct`, `29 Dec to 4 Jan`.
String dayRangeLabel(DateTime from, DateTime to) {
  if (from == to) return '${to.day} ${monthShort(to.month)}';
  final sameMonth = from.month == to.month && from.year == to.year;
  final start = sameMonth
      ? '${from.day}'
      : '${from.day} ${monthShort(from.month)}';
  return '$start to ${to.day} ${monthShort(to.month)}';
}

/// `This week`, `Next week`, `Last week`, `Week of 2 Nov`.
// NO-FRAME: the titles of weeks other than this one.
String weekTitle(DateTime monday, DateTime today) {
  final diff = daysBetween(weekStartOf(today), monday) ~/ 7;
  return switch (diff) {
    0 => 'This week',
    1 => 'Next week',
    -1 => 'Last week',
    _ => 'Week of ${monday.day} ${monthShort(monday.month)}',
  };
}

/// `8 plans`, `1 plan`.
String plansCount(int n) => '$n ${n == 1 ? 'plan' : 'plans'}';

// =============================================================================
// One day as a row
// =============================================================================

/// A plan card on a day row.
@immutable
class V3AgendaPlan {
  final String planId;
  final String title;

  /// Null for an all-day plan.
  final int? startMinute;
  final int? endMinute;
  final V3TimeOwner owner;
  final bool isBigDay;
  final bool isOver;

  const V3AgendaPlan({
    required this.planId,
    required this.title,
    required this.startMinute,
    required this.endMinute,
    required this.owner,
    required this.isBigDay,
    required this.isOver,
  });

  /// `10 AM`, `5:30 PM`; empty for all day.
  String get timeLabel => startMinute == null ? '' : formatClock(startMinute!);

  /// Tinted only for a plan for both of you that is still ahead.
  bool get isTinted => owner == V3TimeOwner.both && !isOver;

  @override
  bool operator ==(Object other) =>
      other is V3AgendaPlan &&
      other.planId == planId &&
      other.title == title &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.owner == owner &&
      other.isBigDay == isBigDay &&
      other.isOver == isOver;

  @override
  int get hashCode => Object.hash(
    planId,
    title,
    startMinute,
    endMinute,
    owner,
    isBigDay,
    isOver,
  );
}

/// A gift row: a big day that takes the whole day (a birthday).
@immutable
class V3AgendaGift {
  final String planId;
  final String title;

  const V3AgendaGift({required this.planId, required this.title});

  @override
  bool operator ==(Object other) =>
      other is V3AgendaGift && other.planId == planId && other.title == title;

  @override
  int get hashCode => Object.hash(planId, title);
}

enum V3AgendaLineKind { habits, spent, free, due }

/// A small line under a day.
@immutable
class V3AgendaLine {
  final V3AgendaLineKind kind;

  /// `All habits kept · ₹2,250 spent`, `Both free after 7 PM`, `Due`.
  final String text;

  /// Habits: how the circle looks.
  final V3HabitMark habitMark;
  final int done;
  final int target;

  /// Due: the amount on the right.
  final double? amount;
  final String? amountText;

  const V3AgendaLine({
    required this.kind,
    required this.text,
    this.habitMark = V3HabitMark.empty,
    this.done = 0,
    this.target = 0,
    this.amount,
    this.amountText,
  });

  @override
  bool operator ==(Object other) =>
      other is V3AgendaLine &&
      other.kind == kind &&
      other.text == text &&
      other.habitMark == habitMark &&
      other.done == done &&
      other.target == target &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(kind, text, habitMark, done, target, amount);
}

/// One day of the week list, or the selected day under the month grid.
@immutable
class V3AgendaDay {
  final DateTime day;
  final bool isToday;
  final bool isPast;
  final List<V3AgendaGift> gifts;
  final List<V3AgendaPlan> plans;
  final List<V3AgendaLine> lines;

  /// Free minutes left on the day (from now on today; 0 on a past day).
  final int freeMinutes;

  /// Unpaid bills and EMIs that fall due on the day.
  final double due;

  const V3AgendaDay({
    required this.day,
    required this.isToday,
    required this.isPast,
    required this.gifts,
    required this.plans,
    required this.lines,
    required this.freeMinutes,
    required this.due,
  });

  /// `MON`, `TODAY`.
  String get weekdayLabel => isToday ? 'TODAY' : weekdayCaps(day);

  /// What a screen reader says for the whole row.
  String get semantics {
    final parts = <String>[
      '${weekdayLong(day)} ${day.day} ${monthShort(day.month)}'
          '${isToday ? ', today' : ''}',
      for (final g in gifts) g.title,
      for (final p in plans)
        [
          if (p.isBigDay) 'Big day',
          p.title,
          if (p.startMinute != null) 'at ${formatClock(p.startMinute!)}',
          if (p.isOver) 'over',
        ].join(', '),
      for (final l in lines)
        l.kind == V3AgendaLineKind.due ? 'Due ${l.amountText}' : l.text,
    ];
    return '${parts.join('. ')}.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3AgendaDay &&
      other.day == day &&
      other.isToday == isToday &&
      other.isPast == isPast &&
      _listEq(other.gifts, gifts) &&
      _listEq(other.plans, plans) &&
      _listEq(other.lines, lines) &&
      other.freeMinutes == freeMinutes &&
      other.due == due;

  @override
  int get hashCode => Object.hash(
    day,
    Object.hashAll(gifts),
    Object.hashAll(plans),
    Object.hashAll(lines),
    freeMinutes,
    due,
  );
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Formats an amount for a line; the page passes `formatCoveAmount`.
typedef AmountFormat = String Function(double amount);

/// The days `[from, from + days)` as rows, the free time of each worked out
/// once.
List<V3AgendaDay> computeAgendaDays({
  required V3CalendarInputs inputs,
  required DateTime from,
  required int days,
  required DateTime now,
  required V3CalendarWho who,
  required AmountFormat amount,
  CoveTimeZone zone = CoveTimeZone.device,
  CalendarParsed? parsed,
}) {
  final p = parsed ?? CalendarParsed.of(inputs.sources);
  final people = inputs.people;
  final members = inputs.membersFor(who);
  final wallNow = zone.toWall(now);
  final today = civilDate(wallNow);
  final nowMinute = wallNow.hour * 60 + wallNow.minute;
  final start = civilDate(from);
  final together = who == V3CalendarWho.together;

  final occurrences = occurrencesBetween(
    from: start,
    toExclusive: addDays(start, days),
    plans: p.plans,
    routines: p.routines,
    members: members,
    zone: zone,
  );

  // Habits shown for this who (the Day page's rule).
  String memberFor(HabitInput h) => switch (who) {
    V3CalendarWho.viewer => people.viewerId,
    V3CalendarWho.partner => people.partnerId ?? people.viewerId,
    V3CalendarWho.together =>
      h.isFor(people.viewerId)
          ? people.viewerId
          : (people.partnerId ?? people.viewerId),
  };
  bool shownHabit(HabitInput h) => switch (who) {
    V3CalendarWho.together =>
      h.isFor(people.viewerId) ||
          (people.partnerId != null && h.isFor(people.partnerId!)),
    _ => h.isFor(memberFor(h)),
  };
  final dayHabits = [
    for (final h in p.habits)
      if (h.isDayHabit && shownHabit(h)) h,
  ];

  final spentByDay = <DateTime, double>{};
  for (final s in inputs.spends) {
    final ok = switch (who) {
      V3CalendarWho.together => true,
      V3CalendarWho.viewer => s.byViewer,
      V3CalendarWho.partner => !s.byViewer,
    };
    if (!ok) continue;
    final d = civilDate(s.day);
    spentByDay[d] = (spentByDay[d] ?? 0) + s.amount;
  }
  final dueByDay = <DateTime, double>{};
  for (final b in inputs.bills) {
    final part = b.amountFor(who);
    if (part <= 0) continue;
    final d = civilDate(b.dueDay);
    dueByDay[d] = (dueByDay[d] ?? 0) + part;
  }

  final out = <V3AgendaDay>[];
  for (var i = 0; i < days; i++) {
    final d = addDays(start, i);
    final isToday = d == today;
    final isPast = d.isBefore(today);

    final gifts = <V3AgendaGift>[];
    final plans = <V3AgendaPlan>[];
    for (final o in occurrences) {
      if (!o.isPlan) continue;
      if (o.isAllDay) {
        if (o.spanOn(d) == null) continue;
        if (o.isBigDay) {
          gifts.add(V3AgendaGift(planId: o.sourceId, title: o.title));
          continue;
        }
      } else if (o.day != d) {
        continue;
      }
      final over =
          isPast ||
          (isToday && !o.isAllDay && math.min(o.endMinute, 1440) <= nowMinute);
      plans.add(
        V3AgendaPlan(
          planId: o.sourceId,
          title: o.title,
          startMinute: o.isAllDay ? null : o.startMinute,
          endMinute: o.isAllDay ? null : o.endMinute,
          owner: timeOwnerOf(o.owner, people),
          isBigDay: o.isBigDay,
          isOver: over,
        ),
      );
    }
    plans.sort((a, b) => (a.startMinute ?? -1).compareTo(b.startMinute ?? -1));

    final lines = <V3AgendaLine>[];
    final due = dueByDay[d] ?? 0;
    if (due > 0) {
      lines.add(
        V3AgendaLine(
          kind: V3AgendaLineKind.due,
          text: 'Due',
          amount: due,
          amountText: amount(due),
        ),
      );
    }

    var freeMinutes = 0;
    if (!isPast) {
      final free = freeDayFor(
        day: d,
        wallNow: wallNow,
        occurrences: occurrences,
        members: members,
        zone: zone,
      );
      freeMinutes = free.totalMinutes;
      if (free.windows.isNotEmpty) {
        final String text;
        if (isToday) {
          final when = free.fromMinute >= kTonightFromMinute
              ? 'tonight'
              : 'today';
          text =
              '${formatDuration(freeMinutes)} free${together ? ' together' : ''} $when';
        } else {
          var best = free.windows.first;
          for (final w in free.windows) {
            if (w.lengthMinutes > best.lengthMinutes) best = w;
          }
          text = together
              ? 'Both free ${best.timeLabel}'
              : 'Free ${best.timeLabel}';
        }
        lines.add(V3AgendaLine(kind: V3AgendaLineKind.free, text: text));
      }
    }

    if (!d.isAfter(today)) {
      var n = 0;
      var keptCount = 0;
      for (final h in dayHabits) {
        if (!h.isActiveOn(d) || !h.isDueOn(d)) continue;
        final member = memberFor(h);
        if (isPausedOn(h, member, d, p.keeps)) continue;
        n++;
        if (p.keeps.kept(h.id, member, d)) keptCount++;
      }
      final spent = spentByDay[d] ?? 0;
      final parts = <String>[
        if (n > 0)
          keptCount == n ? 'All habits kept' : '$keptCount of $n habits',
        if (spent > 0) '${amount(spent)} spent${isToday ? ' so far' : ''}',
      ];
      if (parts.isNotEmpty) {
        lines.add(
          V3AgendaLine(
            kind: n > 0 ? V3AgendaLineKind.habits : V3AgendaLineKind.spent,
            text: parts.join(' · '),
            habitMark: n > 0 && keptCount == n
                ? V3HabitMark.kept
                : V3HabitMark.ring,
            done: keptCount,
            target: n,
          ),
        );
      }
    }

    out.add(
      V3AgendaDay(
        day: d,
        isToday: isToday,
        isPast: isPast,
        gifts: gifts,
        plans: plans,
        lines: lines,
        freeMinutes: freeMinutes,
        due: due,
      ),
    );
  }
  return out;
}

// =============================================================================
// Week
// =============================================================================

/// One bar of the week chart.
@immutable
class V3WeekBar {
  final DateTime day;
  final int minutes;
  final bool isPast;
  final bool isToday;

  /// Half-hour lines drawn (scaled so the longest fits).
  final int lines;

  const V3WeekBar({
    required this.day,
    required this.minutes,
    required this.isPast,
    required this.isToday,
    required this.lines,
  });

  @override
  bool operator ==(Object other) =>
      other is V3WeekBar &&
      other.day == day &&
      other.minutes == minutes &&
      other.isPast == isPast &&
      other.isToday == isToday &&
      other.lines == lines;

  @override
  int get hashCode => Object.hash(day, minutes, isPast, isToday, lines);
}

/// A week's free time in whole hours (`23h`, 486:26961); `45 min` under an
/// hour. The Week page and the Home Free together widget (`V3.12j`) share it.
String freeWeekFigure(int minutes) {
  final h = minutes ~/ 60;
  return h == 0 ? '$minutes min' : '${h}h';
}

/// Everything the Week page shows.
@immutable
class V3CalendarWeekData {
  final DateTime monday;
  final DateTime today;
  final V3CalendarWho who;
  final List<V3AgendaDay> days;
  final List<V3WeekBar> bars;

  const V3CalendarWeekData({
    required this.monday,
    required this.today,
    required this.who,
    required this.days,
    required this.bars,
  });

  DateTime get sunday => addDays(monday, 6);
  bool get isThisWeek => weekStartOf(today) == monday;
  bool get isPastWeek => sunday.isBefore(today);

  String get title => weekTitle(monday, today);

  /// `19 to 25 Oct`.
  String get range => dayRangeLabel(monday, sunday);

  /// Where the free count starts: today in this week, Monday ahead of it,
  /// null for a week that is over.
  DateTime? get freeFrom => isPastWeek ? null : (isThisWeek ? today : monday);

  /// `Rest of the week`, `The week`, or null.
  String? get freeLabel =>
      freeFrom == null ? null : (isThisWeek ? 'Rest of the week' : 'The week');

  /// `21 TO 25 OCT`.
  String? get freeRange =>
      freeFrom == null ? null : dayRangeLabel(freeFrom!, sunday).toUpperCase();

  int get freeMinutes => days.fold<int>(0, (s, d) => s + d.freeMinutes);

  /// The big figure in whole hours (`23h`, 486:26961); `45 min` under an
  /// hour.
  String get figure => freeWeekFigure(freeMinutes);

  /// `Most on Sunday: 10h`, or null with no free time.
  String? get mostLine {
    V3AgendaDay? best;
    for (final d in days) {
      if (d.freeMinutes > 0 &&
          (best == null || d.freeMinutes >= best.freeMinutes)) {
        best = d;
      }
    }
    if (best == null) return null;
    return 'Most on ${weekdayLong(best.day)}: ${formatDuration(best.freeMinutes)}';
  }

  int get planCount => days.fold<int>(0, (s, d) => s + d.plans.length);
  double get dueTotal => days.fold<double>(0, (s, d) => s + d.due);

  /// `8 plans · ₹53,075 due`; null when there is neither.
  String? readout(AmountFormat amount) {
    final parts = <String>[
      if (planCount > 0) plansCount(planCount),
      if (dueTotal > 0) '${amount(dueTotal)} due',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// What the chart says, for a screen reader.
  String get barsSemantics => [
    for (final b in bars)
      '${weekdayLong(b.day)} ${b.isPast ? 'over' : formatDuration(b.minutes)}',
  ].join(', ');

  @override
  bool operator ==(Object other) =>
      other is V3CalendarWeekData &&
      other.monday == monday &&
      other.today == today &&
      other.who == who &&
      _listEq(other.days, days) &&
      _listEq(other.bars, bars);

  @override
  int get hashCode => Object.hash(
    monday,
    today,
    who,
    Object.hashAll(days),
    Object.hashAll(bars),
  );
}

/// Builds the Week page for the Monday-to-Sunday week holding [day].
V3CalendarWeekData computeCalendarWeek({
  required V3CalendarInputs inputs,
  required DateTime day,
  required DateTime now,
  required V3CalendarWho who,
  required AmountFormat amount,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final monday = weekStartOf(civilDate(day));
  final today = civilDate(zone.toWall(now));
  final days = computeAgendaDays(
    inputs: inputs,
    from: monday,
    days: 7,
    now: now,
    who: who,
    amount: amount,
    zone: zone,
  );
  final most = days.fold<int>(0, (m, d) => math.max(m, d.freeMinutes));
  final mostLines = most ~/ kWeekBarLineMinutes;
  final bars = [
    for (final d in days)
      V3WeekBar(
        day: d.day,
        minutes: d.freeMinutes,
        isPast: d.isPast,
        isToday: d.isToday,
        lines: mostLines <= kWeekBarMaxLines
            ? d.freeMinutes ~/ kWeekBarLineMinutes
            : (d.freeMinutes / most * kWeekBarMaxLines).round(),
      ),
  ];
  return V3CalendarWeekData(
    monday: monday,
    today: today,
    who: who,
    days: days,
    bars: bars,
  );
}

// =============================================================================
// Month
// =============================================================================

/// Everything the Month grid shows.
@immutable
class V3CalendarMonthData {
  final int year;
  final int month;
  final DateTime today;

  /// One per date of the month, with its dots.
  final List<V3WeekStripDay> cells;
  final int planCount;
  final int birthdayCount;
  final bool hasDue;

  const V3CalendarMonthData({
    required this.year,
    required this.month,
    required this.today,
    required this.cells,
    required this.planCount,
    required this.birthdayCount,
    required this.hasDue,
  });

  /// Empty cells before the 1st (Monday first).
  int get leading => DateTime.utc(year, month).weekday - 1;

  /// `October`.
  String get title => monthLong(month);

  /// `2026 · 13 plans · 3 birthdays`.
  String get subtitle => [
    '$year',
    if (planCount > 0) plansCount(planCount),
    if (birthdayCount > 0)
      '$birthdayCount ${birthdayCount == 1 ? 'birthday' : 'birthdays'}',
  ].join(' · ');

  bool get isEmpty => planCount == 0 && birthdayCount == 0 && !hasDue;

  @override
  bool operator ==(Object other) =>
      other is V3CalendarMonthData &&
      other.year == year &&
      other.month == month &&
      other.today == today &&
      _listEq(other.cells, cells) &&
      other.planCount == planCount &&
      other.birthdayCount == birthdayCount &&
      other.hasDue == hasDue;

  @override
  int get hashCode => Object.hash(
    year,
    month,
    today,
    Object.hashAll(cells),
    planCount,
    birthdayCount,
    hasDue,
  );
}

/// Builds the Month grid for [month] of [year].
V3CalendarMonthData computeCalendarMonth({
  required V3CalendarInputs inputs,
  required int year,
  required int month,
  required DateTime today,
  required V3CalendarWho who,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final parsed = CalendarParsed.of(inputs.sources);
  final first = DateTime.utc(year, month);
  final n = daysInMonth(year, month);
  final cells = computeStripDays(
    inputs: inputs,
    from: first,
    days: n,
    today: today,
    who: who,
    zone: zone,
    parsed: parsed,
  );
  final yearly = {
    for (final p in parsed.plans)
      if (p.repeat == PlanRepeat.yearly) p.id,
  };
  var plans = 0;
  var birthdays = 0;
  for (final o in occurrencesBetween(
    from: first,
    toExclusive: addDays(first, n),
    plans: parsed.plans,
    members: inputs.membersFor(who),
    zone: zone,
  )) {
    if (o.day.isBefore(first)) continue;
    if (o.isBigDay && o.isAllDay && yearly.contains(o.sourceId)) {
      birthdays++;
    } else {
      plans++;
    }
  }
  return V3CalendarMonthData(
    year: year,
    month: month,
    today: today,
    cells: cells,
    planCount: plans,
    birthdayCount: birthdays,
    hasDue: cells.any((c) => c.hasPaymentDue),
  );
}

/// [day] moved by [months], keeping the date (clamped to the month's end).
DateTime addMonthsKeepingDay(DateTime day, int months) {
  final total = day.year * 12 + (day.month - 1) + months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  return DateTime.utc(y, m, math.min(day.day, daysInMonth(y, m)));
}
