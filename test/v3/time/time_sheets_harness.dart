import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'time_page_harness.dart';

/// Records what the plan and routine sheets wrote.
class FakeTimeSheetWriter implements V3TimeSheetWriter {
  final List<LocalCalendarEvent> plans = [];
  final List<String> cancelled = [];
  final List<String> uncancelled = [];
  final List<({LocalRoutineEvent routine, String? daysJson})> routines = [];
  final List<({String id, String date, String by})> skips = [];
  final List<({String id, String date})> unskips = [];
  final List<({String id, String to, DateTime start})> asks = [];

  @override
  Future<void> updatePlan(LocalCalendarEvent plan) async => plans.add(plan);

  @override
  Future<void> cancelPlan(String planId) async => cancelled.add(planId);

  @override
  Future<void> undoCancelPlan(String planId) async => uncancelled.add(planId);

  @override
  Future<void> updateRoutine(
    LocalRoutineEvent routine, {
    LocalRoutine? parent,
    String? daysJson,
  }) async => routines.add((routine: routine, daysJson: daysJson));

  @override
  Future<void> skipRoutine({
    required String routineEventId,
    required String date,
    required String memberId,
  }) async => skips.add((id: routineEventId, date: date, by: memberId));

  @override
  Future<void> unskipRoutine({
    required String routineEventId,
    required String date,
  }) async => unskips.add((id: routineEventId, date: date));

  @override
  Future<String> askHandoverTonight({
    required String routineEventId,
    required String fromMember,
    required String toMember,
    required DateTime proposedStart,
    required DateTime proposedEnd,
  }) async {
    asks.add((id: routineEventId, to: toMember, start: proposedStart));
    return 'ask_1';
  }
}

/// Records "Done for today".
class FakeTickWriter implements V3RoutineTickWriter {
  final List<String> ticked = [];
  final List<String> unticked = [];

  @override
  Future<void> tick({
    required String routineEventId,
    required String date,
    required String memberId,
    DateTime? at,
  }) async => ticked.add('$routineEventId|$date|$memberId');

  @override
  Future<void> untick({
    required String routineEventId,
    required String date,
    required String memberId,
    DateTime? at,
  }) async => unticked.add('$routineEventId|$date|$memberId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Override> timeSheetOverrides({
  V3TimeSources? sources,
  FakeTimeSheetWriter? writer,
  FakeTickWriter? tick,
}) => [
  ...timePageOverrides(
    sources: sources == null ? null : AsyncValue.data(sources),
  ),
  v3TimeSheetWriterProvider.overrideWithValue(writer ?? FakeTimeSheetWriter()),
  v3RoutineTickWriterProvider.overrideWithValue(tick ?? FakeTickWriter()),
];

/// A page that opens a sheet from a button, under a toast host.
class TimeSheetLauncher extends StatelessWidget {
  static const ValueKey<String> openKey = ValueKey<String>('open_sheet');
  final void Function(BuildContext context) open;
  const TimeSheetLauncher({super.key, required this.open});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: V3Colors.bg,
    body: V3ToastHost(
      child: Builder(
        builder: (ctx) => Center(
          child: TextButton(
            key: openKey,
            onPressed: () => open(ctx),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

/// The sheet over a dim, for goldens.
Widget timeSheetBackdrop(Widget sheet) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: V3Colors.bg),
      const ColoredBox(color: V3Colors.scrim),
      sheet,
    ],
  ),
);

Widget planSheetFor(String id) => V3PlanSheet(planId: id);
Widget routineSheetFor(String id, {bool fromList = false}) =>
    V3RoutineSheet(routineEventId: id, fromList: fromList);
