import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../time/calendar/calendar_day_data.dart' show CalendarParsed;
import '../time/calendar/calendar_range_data.dart' show freeWeekFigure;
import '../time/free_together.dart';
import '../time/time_format.dart';
import '../time/time_occurrences.dart';
import '../time/time_page_data.dart';
import '../time/time_page_providers.dart';
import '../widgets/v3_avatar_stack.dart' show V3AvatarPerson;
import 'home_headline.dart'
    show
        homeClockNowProvider,
        homeNowFrom,
        homeTimeZoneOffsetProvider,
        homeTodayProvider;
import 'v3_home_data.dart' show v3HomeHeaderProvider;

// Data for the Routines and Free together Home widgets (`V3.12j`, change
// 18). Pure builders, so the widgets, the Add a widget previews and the tests
// read the same words. Only a routine's name, time and owner come onto Home.

/// Under this, every window left today is "short" (change 18, PROPOSED).
const int kFreeShortGapMinutes = 120;

/// "1 hour 30 minutes", for screen readers.
String spokenDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  String unit(int n, String w) => '$n $w${n == 1 ? '' : 's'}';
  if (h == 0) return unit(m, 'minute');
  if (m == 0) return unit(h, 'hour');
  return '${unit(h, 'hour')} ${unit(m, 'minute')}';
}

/// The Routines widget (Figma 692:12912).
@immutable
class V3RoutinesWidgetData {
  /// Any active routine at all (no-data state when false).
  final bool hasRoutines;

  /// Routines still to do today (the Time page's "Routines today ... left").
  final int left;

  /// Routines ticked done today.
  final int doneToday;

  /// The next one: its name, start (minutes from midnight) and owner.
  final String? nextTitle;
  final int? nextStartMinute;
  final V3TimeOwner? nextOwner;

  /// The owner's photo(s): one person, both of you, or empty (unknown).
  final List<V3AvatarPerson> ownerPeople;
  final String? partnerName;

  const V3RoutinesWidgetData({
    required this.hasRoutines,
    this.left = 0,
    this.doneToday = 0,
    this.nextTitle,
    this.nextStartMinute,
    this.nextOwner,
    this.ownerPeople = const <V3AvatarPerson>[],
    this.partnerName,
  });

  bool get hasNext => nextStartMinute != null;

  /// "4 left today". NO-FRAME (PROPOSED): "Nothing set up yet" (prototype
  /// `routinesWidget()`), "All done today" (prototype), "0 left today".
  String get line {
    if (!hasRoutines) return 'Nothing set up yet';
    if (left == 0) return doneToday > 0 ? 'All done today' : '0 left today';
    return '$left left today';
  }

  /// `6:35`.
  String? get timeMain => nextStartMinute == null
      ? null
      : formatClockFull(nextStartMinute!, withPeriod: false);

  /// `AM` / `PM`.
  String? get timePeriod => nextStartMinute == null
      ? null
      : (nextStartMinute! % kMinutesPerDay < 720 ? 'AM' : 'PM');

  /// The routine's name, upper-cased by the widget. NO-FRAME (PROPOSED):
  /// "Add a routine" (prototype) with none; "See all routines" (the Time
  /// page's link) with none to do today; no label when all are done.
  String? get label {
    if (!hasRoutines) return 'Add a routine';
    if (hasNext) return nextTitle;
    return doneToday > 0 ? null : 'See all routines';
  }

  String? get _ownerWord => switch (nextOwner) {
    V3TimeOwner.viewer => 'yours',
    V3TimeOwner.partner => partnerName == null ? null : '$partnerName’s',
    V3TimeOwner.both => 'together',
    _ => null,
  };

  /// "Routines: next, Lyla and Cabo's dinner at 6:35 PM, together. 4 left
  /// today." (prototype `routinesWidget()` aria-label).
  String get semanticLabel {
    if (!hasNext) return 'Routines: ${line.toLowerCase()}.';
    final who = _ownerWord == null ? '' : ', $_ownerWord';
    return 'Routines: next, $nextTitle at $timeMain $timePeriod$who. '
        '$left left today.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3RoutinesWidgetData &&
      other.hasRoutines == hasRoutines &&
      other.left == left &&
      other.doneToday == doneToday &&
      other.nextTitle == nextTitle &&
      other.nextStartMinute == nextStartMinute &&
      other.nextOwner == nextOwner &&
      other.partnerName == partnerName &&
      listEquals(
        other.ownerPeople.map((p) => '${p.name}|${p.avatarUrl}').toList(),
        ownerPeople.map((p) => '${p.name}|${p.avatarUrl}').toList(),
      );

  @override
  int get hashCode => Object.hash(
    hasRoutines,
    left,
    doneToday,
    nextTitle,
    nextStartMinute,
    nextOwner,
    partnerName,
    Object.hashAll(ownerPeople.map((p) => p.name)),
  );
}

/// [left] is the Time page's `routinesLeft` (today's routines not ticked,
/// soonest first). The next one is the first still ahead of [nowMinute];
/// when every one left is earlier, the earliest of them.
V3RoutinesWidgetData buildRoutinesWidgetData({
  required bool hasRoutines,
  required List<V3RoutineToday> left,
  required int doneToday,
  required int nowMinute,
  required V3AvatarPerson viewer,
  V3AvatarPerson? partner,
  String? partnerName,
}) {
  if (!hasRoutines || left.isEmpty) {
    return V3RoutinesWidgetData(
      hasRoutines: hasRoutines,
      doneToday: doneToday,
      partnerName: partnerName,
    );
  }
  final next = left.firstWhere(
    (r) => r.startMinute >= nowMinute,
    orElse: () => left.first,
  );
  final people = switch (next.owner) {
    V3TimeOwner.viewer => [viewer],
    V3TimeOwner.partner => [?partner],
    V3TimeOwner.both => [viewer, ?partner],
    V3TimeOwner.other => const <V3AvatarPerson>[],
  };
  return V3RoutinesWidgetData(
    hasRoutines: true,
    left: left.length,
    doneToday: doneToday,
    nextTitle: next.title,
    nextStartMinute: next.startMinute,
    nextOwner: next.owner,
    ownerPeople: people,
    partnerName: partnerName,
  );
}

/// The Routines widget's data; null while the routines load.
final v3RoutinesWidgetDataProvider = Provider<V3RoutinesWidgetData?>((ref) {
  final page = ref.watch(v3TimePageDataProvider).value;
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (page == null || sources == null) return null;
  final header = ref.watch(v3HomeHeaderProvider);
  final people = ref.watch(v3TimePeopleProvider);
  return buildRoutinesWidgetData(
    hasRoutines: sources.routineEvents.any((e) => e.isActive ?? true),
    left: page.routinesLeft,
    doneToday: page.routinesDoneToday,
    nowMinute: page.nowMinute,
    viewer: header.viewer,
    partner: header.partner,
    partnerName: people.partnerName,
  );
});

/// The Free together widget (Figma 692:12913).
///
/// V3.21o (Ancy, 14 Dec): the big thing is the window both of you are free,
/// as its own start and end: the window containing now, else the next one
/// today. It keeps its real start after it has begun ("1 to 5 PM" all
/// afternoon) and moves on only when it ends. NO-FRAME (PROPOSED 1): the
/// range in the widget's monospace. The line counts that window and the ones
/// after it; the label is the free-together time left this week (the
/// calendar Week page's "Rest of the week" figure).
@immutable
class V3FreeTogetherWidgetData {
  /// Any plan or routine on the calendar (no-data state when false).
  final bool hasCalendar;

  /// Whole lengths of the shown window and the ones after it today.
  final List<int> windowsToday;

  /// The shown window: its start (rounded up to 5 minutes) and end, in wall
  /// minutes from midnight; null with no window left today.
  final int? startMinute;
  final int? endMinute;

  /// Free-together minutes from now to Sunday.
  final int weekMinutes;

  const V3FreeTogetherWidgetData({
    required this.hasCalendar,
    this.windowsToday = const <int>[],
    this.startMinute,
    this.endMinute,
    this.weekMinutes = 0,
  });

  int get gaps => windowsToday.length;

  bool get hasWindow => startMinute != null && endMinute != null;

  /// Every window left today is under 2 hours.
  bool get allShort =>
      windowsToday.isNotEmpty &&
      windowsToday.every((m) => m < kFreeShortGapMinutes);

  /// "Today · 3 short gaps", "Today · 1 gap", "Today · 0 gaps" (PROPOSED).
  /// No plans or routines: "Add your plans" (prototype `freeWidget()`).
  String get line {
    if (!hasCalendar) return 'Add your plans';
    final word = gaps == 1 ? 'gap' : 'gaps';
    return 'Today · $gaps ${allShort ? 'short ' : ''}$word';
  }

  /// The big thing: the shown window, `1 to 5 PM`, `10 AM to 1 PM`, or
  /// `13:00 to 17:00` on a 24-hour phone. No window left: `0 min`, as
  /// before V3.21o (PROPOSED 2). No calendar: null.
  String? big({bool use24Hour = false}) {
    if (!hasCalendar) return null;
    if (!hasWindow) return '0 min';
    return use24Hour
        ? formatClockRange24(startMinute!, endMinute!)
        : formatClockRange(startMinute!, endMinute!);
  }

  /// "23h this week" (upper-cased by the widget). No plans or routines:
  /// "Cove finds the gaps" (prototype, PROPOSED).
  String get label => hasCalendar
      ? '${freeWeekFigure(weekMinutes)} this week'
      : 'Cove finds the gaps';

  /// The range spoken in full: "1 PM to 5 PM", "13:00 to 17:00".
  String semanticLabel({bool use24Hour = false}) {
    if (!hasCalendar) {
      return 'Free together: add your plans. Cove finds the gaps.';
    }
    final gapWord = gaps == 1 ? 'gap' : 'gaps';
    final today = 'today, $gaps ${allShort ? 'short ' : ''}$gapWord left';
    final window = !hasWindow
        ? ''
        : use24Hour
        ? ', ${formatClockRange24(startMinute!, endMinute!)}'
        : ', ${formatClock(startMinute!)} to ${formatClock(endMinute!)}';
    return 'Free together: $today$window. '
        '${spokenDuration(weekMinutes >= 60 ? weekMinutes ~/ 60 * 60 : weekMinutes)} this week.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3FreeTogetherWidgetData &&
      other.hasCalendar == hasCalendar &&
      listEquals(other.windowsToday, windowsToday) &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.weekMinutes == weekMinutes;

  @override
  int get hashCode => Object.hash(
    hasCalendar,
    Object.hashAll(windowsToday),
    startMinute,
    endMinute,
    weekMinutes,
  );
}

/// The window shown at [wallNow]: today's windows of the one rule counted
/// from 06:00 (not from now), the first that has not ended. Null with none.
FreeWindow? shownFreeWindow(FreeDay wholeDay, DateTime wallNow) {
  final nowSeconds = (wallNow.hour * 60 + wallNow.minute) * 60 + wallNow.second;
  for (final w in wholeDay.windows) {
    if (w.rawEndMinutes * 60 > nowSeconds) return w;
  }
  return null;
}

/// Free together from [now] (an instant) to Sunday, through the one rule in
/// `free_together.dart` that Home's headline, the Time page and the calendar
/// use (06:00 to Lights out or 23:00, windows of at least 30 minutes, both of
/// you). The week is the calendar's Monday-to-Sunday week. The shown window
/// is [shownFreeWindow].
V3FreeTogetherWidgetData buildFreeTogetherWidgetData({
  required V3TimeSources sources,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final parsed = CalendarParsed.of(sources);
  if (parsed.plans.isEmpty && parsed.routines.isEmpty) {
    return const V3FreeTogetherWidgetData(hasCalendar: false);
  }
  final wallNow = zone.toWall(now);
  final today = civilDate(wallNow);
  final sunday = addDays(weekStartOf(today), 6);
  final days = freeDaysBetween(
    now: now,
    from: today,
    days: daysBetween(today, sunday) + 1,
    plans: parsed.plans,
    routines: parsed.routines,
    zone: zone,
  );
  // Today counted from 06:00, so a window that has begun keeps its start.
  final wholeDay = freeDayFor(
    day: today,
    wallNow: today,
    occurrences: occurrencesForDay(
      day: today,
      plans: parsed.plans,
      routines: parsed.routines,
      zone: zone,
    ),
    zone: zone,
  );
  final shown = shownFreeWindow(wholeDay, wallNow);
  return V3FreeTogetherWidgetData(
    hasCalendar: true,
    windowsToday: shown == null
        ? const <int>[]
        : [
            for (final w in wholeDay.windows)
              if (w.rawEndMinutes >= shown.rawEndMinutes) w.lengthMinutes,
          ],
    startMinute: shown?.displayStartMinutes,
    endMinute: shown?.rawEndMinutes,
    weekMinutes: days.fold<int>(0, (s, d) => s + d.totalMinutes),
  );
}

/// The Free together widget's data; null while the calendar loads.
///
/// It rebuilds when plans change and when the day changes (the Home clock),
/// and once more just after the shown window ends, so it moves to the next
/// window then and never before.
final v3FreeTogetherWidgetDataProvider = Provider<V3FreeTogetherWidgetData?>((
  ref,
) {
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (sources == null) return null;
  ref.watch(homeClockNowProvider);
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  final wall = homeNowFrom(ref.read);
  final zone = offset == null
      ? CoveTimeZone.device
      : CoveTimeZone.fixed(offset);
  final now = offset == null ? wall : wall.subtract(offset);
  final data = buildFreeTogetherWidgetData(
    sources: sources,
    now: now,
    zone: zone,
  );
  final end = data.endMinute;
  // Only while the live clock drives Home (a pinned clock never moves).
  if (end != null && ref.exists(homeTodayProvider)) {
    final d = civilDate(zone.toWall(now));
    final endAt = zone.toInstant(
      DateTime.utc(d.year, d.month, d.day).add(Duration(minutes: end)),
    );
    final wait = endAt.difference(now.toUtc());
    final timer = Timer(
      (wait.isNegative ? Duration.zero : wait) + const Duration(seconds: 1),
      ref.invalidateSelf,
    );
    ref.onDispose(timer.cancel);
  }
  return data;
});
