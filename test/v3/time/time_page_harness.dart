import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/spend_fixtures.dart' show kV3FixtureAvatarImage;
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// "Now" on the Time page fixtures: Wed 21 Oct 2026, 6:30 PM (placeholder).
final DateTime kTimePageNow = V3TimeFixture.now;

const V3TimePeople kTimePagePeople = V3TimePeople(
  viewerId: V3TimeFixture.youId,
  partnerId: V3TimeFixture.ancyId,
  partnerName: 'Ancy',
);

final V3HomeHeaderData kTimePageHeader = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba', imageProvider: kV3FixtureAvatarImage),
  partner: V3AvatarPerson(name: 'Ancy', imageProvider: kV3FixtureAvatarImage),
  currentUserId: V3TimeFixture.youId,
  partnerUserId: V3TimeFixture.ancyId,
);

/// Overrides for the Time page from [sources] (or a loading / error value).
List<Override> timePageOverrides({
  AsyncValue<V3TimeSources>? sources,
  DateTime? now,
  V3RoutineTickWriter? writer,
}) => [
  v3TimeSourcesProvider.overrideWithValue(
    sources ?? AsyncValue.data(V3TimeFixture.today().toSources()),
  ),
  v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
  v3HomeHeaderProvider.overrideWithValue(kTimePageHeader),
  homeClockNowProvider.overrideWithValue(now ?? kTimePageNow),
  if (writer != null) v3RoutineTickWriterProvider.overrideWithValue(writer),
];

/// A Time fixture with only [plans] changed.
V3TimeSources timeSourcesWith({
  List<LocalCalendarEvent>? plans,
  bool noRoutines = false,
  bool noHabits = false,
}) {
  final s = V3TimeFixture.today().toSources();
  return V3TimeSources(
    plans: plans ?? s.plans,
    routines: noRoutines ? const [] : s.routines,
    routineEvents: noRoutines ? const [] : s.routineEvents,
    ticks: noRoutines ? const [] : s.ticks,
    skips: noRoutines ? const [] : s.skips,
    ownerOverrides: noRoutines ? const [] : s.ownerOverrides,
    habits: noHabits ? const [] : s.habits,
    checkins: noHabits ? const [] : s.checkins,
    restDays: noHabits ? const [] : s.restDays,
  );
}
