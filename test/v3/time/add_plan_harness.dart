import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/add_plan/add_plan_writer.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

/// Records what Add plan wrote.
class FakeAddPlanWriter implements V3AddPlanWriter {
  final List<LocalCalendarEvent> rows = [];
  final List<bool> remindHere = [];
  int _n = 0;

  @override
  String homeId() => V3TimeFixture.homeId;

  @override
  String newId() => 'new_plan_${_n++}';

  @override
  Future<void> addPlan(
    LocalCalendarEvent plan, {
    required bool remindHere,
    required int startWallMinute,
  }) async {
    rows.add(plan);
    this.remindHere.add(remindHere);
  }
}

List<Override> addPlanOverrides({
  V3TimeSources? sources,
  FakeAddPlanWriter? writer,
}) => [
  ...timeSheetOverrides(sources: sources),
  v3AddPlanWriterProvider.overrideWithValue(writer ?? FakeAddPlanWriter()),
];

/// Opens Add plan (optionally on [day]) at 411 wide.
Future<void> openAddPlan(
  WidgetTester tester, {
  DateTime? day,
  V3TimeSources? sources,
  FakeAddPlanWriter? writer,
  double textScale = 1,
  void Function(BuildContext)? open,
}) async {
  tester.view
    ..physicalSize = const Size(411, 900) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: addPlanOverrides(sources: sources, writer: writer),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: TimeSheetLauncher(
            open: open ?? (ctx) => V3AddPlanFlow.show(ctx, day: day),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(TimeSheetLauncher.openKey));
    await tester.pumpAndSettle();
  });
}

Future<void> tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// Types [name] and goes to step 2.
Future<void> nameAndNext(
  WidgetTester tester, {
  String name = 'Coffee with Meera and Arjun',
}) async {
  await tester.enterText(find.byKey(V3AddPlanFlow.nameKey), name);
  await tester.pumpAndSettle();
  await tapKey(tester, V3AddPlanFlow.nextKey);
}
