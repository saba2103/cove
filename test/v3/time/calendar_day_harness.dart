import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/fill_the_gaps.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'time_page_harness.dart';

/// Bills due in the fixture week (placeholder names and dates).
final List<V3CalendarBill> kCalendarBills = [
  V3CalendarBill(
    id: 'bill_ac',
    name: 'AC instalment',
    dueDay: DateTime.utc(2026, 10, 22),
    amount: 8874,
  ),
  V3CalendarBill(
    id: 'bill_net',
    name: 'Internet',
    dueDay: DateTime.utc(2026, 10, 25),
    amount: 44201,
  ),
];

/// Spends on Wed 21 Oct: yours ₹3,140, Ancy's ₹2,491 (placeholder).
final List<V3CalendarSpend> kCalendarSpends = [
  V3CalendarSpend(
    day: DateTime.utc(2026, 10, 21),
    amount: 3140,
    byViewer: true,
  ),
  V3CalendarSpend(
    day: DateTime.utc(2026, 10, 21),
    amount: 2491,
    byViewer: false,
  ),
  V3CalendarSpend(
    day: DateTime.utc(2026, 10, 20),
    amount: 2250,
    byViewer: true,
  ),
];

/// Records what Fill the gaps wrote.
class FakeGapPlanWriter implements V3GapPlanWriter {
  final List<({String title, DateTime start, DateTime end, String owner})>
  added = [];
  final List<String> removed = [];

  @override
  Future<String> add({
    required String title,
    required DateTime start,
    required DateTime end,
    required String owner,
  }) async {
    added.add((title: title, start: start, end: end, owner: owner));
    return 'gap_plan_${added.length}';
  }

  @override
  Future<void> remove(String id) async => removed.add(id);
}

/// The phone's own store for a who choice and the chips.
Map<String, Object> calendarPrefs({
  V3CalendarWho who = V3CalendarWho.both,
  V3CalendarShow show = V3CalendarShow.all,
}) => {
  '${V3CalendarWhoNotifier.prefsPrefix}${V3TimeFixture.youId}': who.name,
  '${V3CalendarShowNotifier.prefsPrefix}${V3TimeFixture.youId}': show.encode(),
};

/// Overrides for the Day page.
List<Override> calendarDayOverrides({
  AsyncValue<V3TimeSources>? sources,
  DateTime? now,
  List<V3CalendarBill>? bills,
  List<V3CalendarSpend>? spends,
  V3GapPlanWriter? writer,
  List<GapTodo> todos = const [],
}) => [
  v3TimeSourcesProvider.overrideWithValue(
    sources ?? AsyncValue.data(V3TimeFixture.today().toSources()),
  ),
  v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
  v3HomeHeaderProvider.overrideWithValue(kTimePageHeader),
  homeClockNowProvider.overrideWithValue(now ?? kTimePageNow),
  v3CalendarBillsProvider.overrideWithValue(bills ?? kCalendarBills),
  v3CalendarSpendsProvider.overrideWithValue(spends ?? kCalendarSpends),
  v3GapPlanWriterProvider.overrideWithValue(writer ?? FakeGapPlanWriter()),
  v3CalendarGapTodosProvider.overrideWithValue(todos),
];

/// The pure inputs, for maths tests.
V3CalendarInputs calendarInputs({
  V3TimeSources? sources,
  List<GapTodo> todos = const [],
}) => V3CalendarInputs(
  sources: sources ?? V3TimeFixture.today().toSources(),
  people: kTimePagePeople,
  bills: kCalendarBills,
  spends: kCalendarSpends,
  todos: todos,
);
