import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/routines/routine_writer.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_bought/time_bought_providers.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'time_sheets_harness.dart';

/// Records what the routine form wrote.
class FakeRoutineWriter implements V3RoutineWriter {
  final List<RoutineDraft> created = [];
  final List<({String id, RoutineDraft draft, int siblings})> updated = [];
  final List<({String id, bool active})> active = [];

  @override
  Future<String> create(RoutineDraft draft, V3TimePeople people) async {
    created.add(draft);
    return 'new_routine';
  }

  @override
  Future<void> update(
    LocalRoutineEvent was,
    RoutineDraft draft,
    V3TimePeople people, {
    LocalRoutine? parent,
    int siblings = 1,
  }) async => updated.add((id: was.id, draft: draft, siblings: siblings));

  @override
  Future<void> setActive(
    LocalRoutineEvent routine, {
    required bool active,
  }) async => this.active.add((id: routine.id, active: active));
}

List<Override> routinesOverrides({
  V3TimeSources? sources,
  FakeRoutineWriter? writer,
  FakeTickWriter? tick,
  TimeBought timeBought = const TimeBought([]),
}) => [
  v3TimeBoughtProvider.overrideWithValue(timeBought),
  ...timeSheetOverrides(sources: sources, tick: tick),
  v3AsksNowProvider.overrideWithValue(const <LocalTimeAsk>[]),
  v3RoutineWriterProvider.overrideWithValue(writer ?? FakeRoutineWriter()),
];
