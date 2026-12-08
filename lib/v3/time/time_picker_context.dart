import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../home/home_headline.dart' show HomeNowWidgetRef;
import '../home/home_today.dart' show homeTimeZoneOffsetProvider;
import '../pickers/picker_maths.dart';
import '../pickers/v3_time_picker.dart';
import 'calendar/calendar_day_data.dart' show CalendarParsed;
import 'time_occurrences.dart';
import 'time_page_providers.dart';

/// Which kind of thing a time is for: OFTEN offers the times used most for
/// the same kind (PROPOSED 5).
enum TimePickerKind { plan, routine, habit }

/// The grey bands of the Time picker: the plans and routines already on
/// [day], without [exceptId] (the thing being edited) and all-day plans
/// (PROPOSED 5).
List<V3BusyBand> timePickerBusy(
  CalendarParsed? parsed,
  DateTime day, {
  String? exceptId,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  if (parsed == null) return const [];
  return [
    for (final o in occurrencesForDay(
      day: day,
      plans: parsed.plans,
      routines: parsed.routines,
      zone: zone,
    ))
      if (!o.isAllDay &&
          o.sourceId != exceptId &&
          o.endMinute > o.startMinute &&
          civilDate(o.day) == civilDate(day))
        V3BusyBand(o.startMinute, o.endMinute.clamp(0, 24 * 60), o.title),
  ];
}

/// The five start times used most for [kind], most used first.
List<int> timePickerOften(
  CalendarParsed? parsed,
  TimePickerKind kind, {
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  if (parsed == null) return kPickerOftenFallback;
  final used = switch (kind) {
    TimePickerKind.plan => [
      for (final p in parsed.plans)
        if (!p.isAllDay) _wallMinute(zone.toWall(p.start)),
    ],
    TimePickerKind.routine => [
      for (final r in parsed.routines) r.startMinute,
    ],
    TimePickerKind.habit => [
      for (final h in parsed.habits)
        if (h.whenMinutes != null) h.whenMinutes!,
    ],
  };
  return pickerOftenTimes(used);
}

int _wallMinute(DateTime w) => w.hour * 60 + w.minute;

/// Opens the Time picker for something on [day] with the day's bands and
/// the usual times for [kind] from the Time sources.
Future<int?> pickTimeFor(
  BuildContext context,
  WidgetRef ref, {
  required int minutes,
  required DateTime day,
  required TimePickerKind kind,
  String? exceptId,
  CoveTimeZone zone = CoveTimeZone.device,
  String label = 'Pick a time',
  String? foot,
}) {
  final sources = ref.read(v3TimeSourcesProvider).value;
  final parsed = sources == null ? null : CalendarParsed.of(sources);
  return showV3TimePicker(
    context,
    minutes: minutes,
    busy: timePickerBusy(parsed, day, exceptId: exceptId, zone: zone),
    often: timePickerOften(parsed, kind, zone: zone),
    label: label,
    foot: foot,
  );
}

/// Today's civil date on the app's clock (read, for a tap handler).
DateTime timePickerToday(WidgetRef ref) {
  final wall = ref.homeNow();
  final offset = ref.read(homeTimeZoneOffsetProvider);
  final zone = offset == null
      ? CoveTimeZone.device
      : CoveTimeZone.fixed(offset);
  final instant = offset == null ? wall : wall.subtract(offset);
  return civilDate(zone.toWall(instant));
}
