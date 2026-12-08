import 'package:flutter/foundation.dart' show immutable;

import '../../../sync/db/app_database.dart';
import '../../bills/bill_sheet_helpers.dart' show formatBillOrdinal;
import '../asks/ask_data.dart' show askSentAbout;
import '../sheets/time_sheet_data.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../../view/v3_view.dart';

// Words and maths of the Routines page and the routine form (`V3.7i`).

/// The filter chips: All, Yours, Ancy's, Together.
enum RoutineFilter { all, yours, partner, together }

/// The three groups: Every day (every day and some days), Every week, Every
/// month.
enum RoutineGroup {
  day('Every day'),
  week('Every week'),
  month('Every month');

  final String label;
  const RoutineGroup(this.label);

  static RoutineGroup of(RoutineFrequency f) => switch (f) {
    RoutineFrequency.daily || RoutineFrequency.days => day,
    RoutineFrequency.weekly => week,
    RoutineFrequency.monthly => month,
  };
}

/// `Ancy's`.
String partnerPossessive(V3TimePeople people) =>
    "${people.partnerName ?? 'Partner'}'s";

/// The chip's word.
String routineFilterLabel(RoutineFilter f, V3TimePeople people) => switch (f) {
  RoutineFilter.all => 'All',
  RoutineFilter.yours => 'Yours',
  RoutineFilter.partner => partnerPossessive(people),
  RoutineFilter.together => 'Together',
};

bool routineMatches(RoutineFilter f, V3TimeOwner owner) => switch (f) {
  RoutineFilter.all => true,
  RoutineFilter.yours => owner == V3TimeOwner.viewer,
  RoutineFilter.partner =>
    owner == V3TimeOwner.partner || owner == V3TimeOwner.other,
  RoutineFilter.together => owner == V3TimeOwner.both,
};

/// Whether a job with [owner] shows in [view] (`V3.15b`, change 36): a
/// person's own jobs plus the shared ones; Together shows every job.
bool routineInView(V3View view, V3TimeOwner owner) => switch (view) {
  V3View.together => true,
  V3View.viewer => owner == V3TimeOwner.viewer || owner == V3TimeOwner.both,
  V3View.partner => owner != V3TimeOwner.viewer,
};

/// The sub-line in a person's view: "Saba's 7, with the shared ones"; null in
/// Together (the page keeps "Jobs at home. …").
String? routinesViewSub(V3View view, int count, {required String name}) =>
    view == V3View.together ? null : "$name's $count, with the shared ones";

/// One row of the list.
@immutable
class RoutineListRow {
  final String id;
  final String title;
  final RoutineInput input;
  final V3TimeOwner owner;

  /// `6:00` with `AM`, or `15` with `TH` for a monthly job.
  final String timeMain;
  final String timeSmall;

  /// `Every day · 30 min`.
  final String frequencyLine;

  /// `Skipped tonight`, `Ancy's tonight`, `Asked Ancy`; null for none.
  final String? status;
  final bool statusBurnt;

  const RoutineListRow({
    required this.id,
    required this.title,
    required this.input,
    required this.owner,
    required this.timeMain,
    required this.timeSmall,
    required this.frequencyLine,
    this.status,
    this.statusBurnt = false,
  });
}

/// The page.
@immutable
class RoutinesPageData {
  final Map<RoutineFilter, int> counts;
  final List<(RoutineGroup, List<RoutineListRow>)> groups;

  /// No routine at all (not just none under the chip).
  final bool isEmpty;

  const RoutinesPageData({
    required this.counts,
    required this.groups,
    required this.isEmpty,
  });
}

/// `ST`, `ND`, `RD`, `TH` for a day of the month.
String ordinalSuffix(int n) =>
    formatBillOrdinal(n).replaceFirst('$n', '').toUpperCase();

/// `Every day · 30 min`, `On the 1st · 5 min`.
String routineFrequencyLine(RoutineInput r) =>
    '${routineFrequencyLabel(r)} · ${formatDuration(routineTakes(r))}';

/// Builds the page from rows for [filter]. [today] is a civil date; [now] is
/// the instant (for the asks).
RoutinesPageData computeRoutinesPage({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime today,
  required DateTime now,
  RoutineFilter filter = RoutineFilter.all,
  V3View view = V3View.together,
  List<LocalTimeAsk> asks = const <LocalTimeAsk>[],
}) {
  final parents = {for (final r in sources.routines) r.id: r};
  final todayKey = isoDate(today);
  final all = <RoutineListRow>[];
  for (final e in sources.routineEvents) {
    if (!(e.isActive ?? true)) continue;
    final r = RoutineInput.fromRows(
      e,
      parent: parents[e.routineId],
      skips: sources.skips,
      overrides: sources.ownerOverrides,
    );
    final owner = timeOwnerOf(r.owner, people);
    final monthly = r.frequency == RoutineFrequency.monthly;
    final dom = r.dayOfMonth ?? 1;

    String? status;
    var burnt = false;
    final runsToday = routineRunsOn(r, today);
    final override = r.ownerOverrides[todayKey];
    if (runsToday && r.skippedDates.contains(todayKey)) {
      status = 'Skipped tonight';
    } else if (runsToday && override != null && override != r.owner) {
      status = switch (timeOwnerOf(override, people)) {
        // NO-FRAME: a job handed to you for one night.
        V3TimeOwner.viewer => 'Yours tonight',
        V3TimeOwner.both => null,
        _ => '${partnerPossessive(people)} tonight',
      };
    } else if (people.partnerName != null &&
        askSentAbout(asks, e.id, people.viewerId, now) != null) {
      status = 'Asked ${people.partnerName}';
      burnt = true;
    }

    all.add(
      RoutineListRow(
        id: e.id,
        title: e.title,
        input: r,
        owner: owner,
        timeMain: monthly
            ? '$dom'
            : formatClockFull(r.startMinute, withPeriod: false),
        timeSmall: monthly
            ? ordinalSuffix(dom)
            : (r.startMinute % kMinutesPerDay < 720 ? 'AM' : 'PM'),
        frequencyLine: routineFrequencyLine(r),
        status: status,
        statusBurnt: burnt,
      ),
    );
  }

  final counts = {
    for (final f in RoutineFilter.values)
      f: all.where((row) => routineMatches(f, row.owner)).length,
  };
  int byTime(RoutineListRow a, RoutineListRow b) {
    if (a.input.frequency == RoutineFrequency.monthly &&
        b.input.frequency == RoutineFrequency.monthly) {
      final c = (a.input.dayOfMonth ?? 1).compareTo(b.input.dayOfMonth ?? 1);
      if (c != 0) return c;
    }
    final c = a.input.startMinute.compareTo(b.input.startMinute);
    return c != 0 ? c : a.title.compareTo(b.title);
  }

  final groups = <(RoutineGroup, List<RoutineListRow>)>[];
  for (final g in RoutineGroup.values) {
    final rows =
        all
            .where(
              (row) =>
                  RoutineGroup.of(row.input.frequency) == g &&
                  routineMatches(filter, row.owner) &&
                  routineInView(view, row.owner),
            )
            .toList()
          ..sort(byTime);
    if (rows.isNotEmpty) groups.add((g, rows));
  }
  return RoutinesPageData(counts: counts, groups: groups, isEmpty: all.isEmpty);
}

// ---------------------------------------------------------------------------
// The form
// ---------------------------------------------------------------------------

/// WHO OWNS IT.
enum RoutineWho { you, partner, together }

/// HOW OFTEN.
enum RoutineHowOften {
  everyDay('Every day'),
  someDays('Some days'),
  everyWeek('Every week'),
  everyMonth('Every month');

  final String label;
  const RoutineHowOften(this.label);
}

/// What the form holds.
@immutable
class RoutineDraft {
  final String name;
  final RoutineWho who;
  final RoutineHowOften howOften;

  /// Some days: 1 Mon to 7 Sun.
  final List<int> days;

  /// Every week: one weekday.
  final int weekday;

  /// Every month: 1 to 31 (the last day of a shorter month).
  final int dayOfMonth;
  final int startMinute;
  final int takes;
  final int? reminderMinutes;
  final bool reminderBoth;

  const RoutineDraft({
    this.name = '',
    this.who = RoutineWho.you,
    this.howOften = RoutineHowOften.everyDay,
    this.days = const [1, 2, 3, 4, 5, 6, 7],
    this.weekday = 6,
    this.dayOfMonth = 1,
    this.startMinute = 21 * 60,
    this.takes = 15,
    this.reminderMinutes = 10,
    this.reminderBoth = false,
  });

  RoutineDraft copyWith({
    String? name,
    RoutineWho? who,
    RoutineHowOften? howOften,
    List<int>? days,
    int? weekday,
    int? dayOfMonth,
    int? startMinute,
    int? takes,
    ({int? minutes})? reminder,
    bool? reminderBoth,
  }) => RoutineDraft(
    name: name ?? this.name,
    who: who ?? this.who,
    howOften: howOften ?? this.howOften,
    days: days ?? this.days,
    weekday: weekday ?? this.weekday,
    dayOfMonth: dayOfMonth ?? this.dayOfMonth,
    startMinute: startMinute ?? this.startMinute,
    takes: takes ?? this.takes,
    reminderMinutes: reminder == null ? reminderMinutes : reminder.minutes,
    reminderBoth: reminderBoth ?? this.reminderBoth,
  );

  /// The draft of an existing routine.
  factory RoutineDraft.of(
    RoutineInput r,
    V3TimePeople people, {
    int? reminderMinutes,
    bool reminderBoth = false,
  }) {
    final who = switch (timeOwnerOf(r.owner, people)) {
      V3TimeOwner.viewer => RoutineWho.you,
      V3TimeOwner.both => RoutineWho.together,
      _ => RoutineWho.partner,
    };
    final days = routineRunDays(r);
    final howOften = switch (r.frequency) {
      RoutineFrequency.daily => RoutineHowOften.everyDay,
      RoutineFrequency.days when days.length == 7 => RoutineHowOften.everyDay,
      RoutineFrequency.days => RoutineHowOften.someDays,
      RoutineFrequency.weekly when days.length == 1 =>
        RoutineHowOften.everyWeek,
      RoutineFrequency.weekly => RoutineHowOften.someDays,
      RoutineFrequency.monthly => RoutineHowOften.everyMonth,
    };
    return RoutineDraft(
      name: r.title,
      who: who,
      howOften: howOften,
      days: days.isEmpty ? const [1, 2, 3, 4, 5, 6, 7] : days,
      weekday: days.length == 1 ? days.single : 6,
      dayOfMonth: r.dayOfMonth ?? 1,
      startMinute: r.startMinute,
      takes: routineTakes(r),
      reminderMinutes: reminderMinutes,
      reminderBoth: reminderBoth,
    );
  }

  /// The stored frequency.
  String get frequency => switch (howOften) {
    RoutineHowOften.everyDay => 'daily',
    RoutineHowOften.someDays => days.length == 7 ? 'daily' : 'days',
    RoutineHowOften.everyWeek => 'weekly',
    RoutineHowOften.everyMonth => 'monthly',
  };

  /// The weekdays stored on the parent routine.
  List<int> get storedDays => switch (howOften) {
    RoutineHowOften.everyDay => const [1, 2, 3, 4, 5, 6, 7],
    RoutineHowOften.someDays => [...days]..sort(),
    RoutineHowOften.everyWeek => [weekday],
    RoutineHowOften.everyMonth => const <int>[],
  };

  int? get storedDayOfMonth =>
      howOften == RoutineHowOften.everyMonth ? dayOfMonth : null;

  int get endMinute => (startMinute + takes) % kMinutesPerDay;

  /// The owner value: a member id or [kOwnerBoth].
  String ownerValue(V3TimePeople people) => switch (who) {
    RoutineWho.you => people.viewerId,
    RoutineWho.partner => people.partnerId ?? people.viewerId,
    RoutineWho.together => kOwnerBoth,
  };

  /// Something to save: a name, and at least one day on Some days.
  bool get canSave =>
      name.trim().isNotEmpty &&
      !(howOften == RoutineHowOften.someDays && days.isEmpty);

  @override
  bool operator ==(Object other) =>
      other is RoutineDraft &&
      other.name == name &&
      other.who == who &&
      other.howOften == howOften &&
      other.days.join() == days.join() &&
      other.weekday == weekday &&
      other.dayOfMonth == dayOfMonth &&
      other.startMinute == startMinute &&
      other.takes == takes &&
      other.reminderMinutes == reminderMinutes &&
      other.reminderBoth == reminderBoth;

  @override
  int get hashCode => Object.hash(
    name,
    who,
    howOften,
    days.join(),
    weekday,
    dayOfMonth,
    startMinute,
    takes,
    reminderMinutes,
    reminderBoth,
  );
}

/// `Just you`, `Just Ancy`, `Both of you` (prototype `addRoutine`).
String routineRemindWho(RoutineDraft d, V3TimePeople people) {
  if (d.who == RoutineWho.together || d.reminderBoth) return 'Both of you';
  return d.who == RoutineWho.you
      ? 'Just you'
      : 'Just ${people.partnerName ?? 'your partner'}';
}

/// `Just you, 10 min before`.
String routineRemindLine(RoutineDraft d, V3TimePeople people) =>
    d.reminderMinutes == null
    ? formatTimeReminder(null)
    : '${routineRemindWho(d, people)}, '
          '${formatTimeReminder(d.reminderMinutes, start: d.startMinute)}';

/// The line under WHO OWNS IT (prototype `addRoutine`).
String routineWhoLine(RoutineWho who) => who == RoutineWho.together
    ? 'For things you do side by side, like dinner.'
    : 'One owner notices it, plans it and sees it through.';

/// The toast after saving (prototype `rtsave`).
String routineSavedToast(String name, RoutineWho who, V3TimePeople people) =>
    switch (who) {
      RoutineWho.you => '$name is yours',
      RoutineWho.partner => '$name is ${partnerPossessive(people)}',
      RoutineWho.together => '$name is on for both of you',
    };
