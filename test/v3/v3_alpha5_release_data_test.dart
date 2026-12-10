// V3.14k item 2: the 3.1.0-alpha.5 real-data check.
// The lived-in v22 phone (`phase12V22File`: V3.10i's seed of v2 and v3 data
// plus Phase 12's missed items; no phone database was read) opened by this
// build:
// 1. nothing is lost, the schema is still 22; a spend, a bill, a loan, a goal,
//    a card, a habit, a paper and a category each open as a sheet over the
//    page (no pushed page) with their real name, and opening them writes no
//    row;
// 2. a category with spends is deleted (its spends moved) and Undo puts every
//    spend back;
// 3. the pickers show real days, times and people, and the Time picker's
//    grey bands are the day's real plans.
// Set COVE_SHOTS=1 to also write 393-wide screenshots to
// build/compare/V3.14k/real_data/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_account_item_sheet.dart';
import 'package:cove/v3/bills/v3_bill_item_sheet.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart' show CommitmentKind;
import 'package:cove/v3/commitments/commitment_data.dart' show resolveEffectiveCommitmentKind;
import 'package:cove/v3/commitments/commitment_providers.dart' show v3SafeActiveHomeCreatorIdProvider;
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_paper_item_sheet.dart';
import 'package:cove/v3/home/v3_home_data.dart' show v3HomeHeaderProvider;
import 'package:cove/v3/loans/v3_loan_view.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/savings/v3_goal_view.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart' show CalendarParsed;
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/time_occurrences.dart' show occurrencesForDay;
import 'package:cove/v3/time/time_page_providers.dart' show v3TimeSourcesProvider;
import 'package:cove/v3/time/time_picker_context.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart';
import 'item_sheet_harness.dart';

final DateTime _nov28 = p12Clocks[1];
const Size _size = Size(393, 852);
final bool _shots = Platform.environment['COVE_SHOTS'] == '1';

Future<void> _wait(WidgetTester tester, bool Function() done, {int tries = 80}) async {
  for (var i = 0; i < tries && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final f = File('build/compare/V3.14k/real_data/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

Future<int> _rows(AppDatabase db) async {
  var n = 0;
  for (final r
      in await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' "
            "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%';",
          )
          .get()) {
    n += (await db.customSelect('SELECT COUNT(*) AS n FROM "${r.read<String>('name')}";').getSingle()).read<int>('n');
  }
  return n;
}

class _Phone {
  late Directory dir;
  late AppDatabase db;
  late ProviderContainer c;
  late int rowsBefore;
}

Future<_Phone> _open(WidgetTester tester, DateTime now) async {
  final p = _Phone();
  await tester.runAsync(() async {
    p.dir = await Directory.systemTemp.createTemp('cove_v314k_');
    final file = await phase12V22File(p.dir, 'phone.sqlite');
    p.db = AppDatabase(NativeDatabase(file));
    p.rowsBefore = await _rows(p.db);
    p.c = await phase12Container(
      p.db,
      now,
      extra: [deviceLockProvider.overrideWithValue(_Lock()), paperLockIsWebProvider.overrideWithValue(false)],
    );
  });
  addTearDown(() async {
    await tester.runAsync(() async {
      p.c.dispose();
      await p.db.close();
      await p.dir.delete(recursive: true);
    });
  });
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  return p;
}

Future<void> _host(WidgetTester tester, ProviderContainer c, Widget home) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: home,
      ),
    ),
  );
  await _wait(tester, () => false, tries: 30);
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  testWidgets('1. nothing lost; eight kinds open as sheets with real data', (tester) async {
    final p = await _open(tester, _nov28);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(22),
        reason: 'no migration in Phase 14; v23 came in V3.18b');
    final db = p.db;
    final creator = p.c.read(v3SafeActiveHomeCreatorIdProvider);
    late final Map<String, (V3ItemPage, String)> kinds;
    await tester.runAsync(() async {
      final spend = (await db.select(db.localExpenses).get()).firstWhere((e) => e.title.trim().isNotEmpty);
      final subs = await db.select(db.localSubscriptions).get();
      final bill = subs.firstWhere((s) {
        final k = resolveEffectiveCommitmentKind(s, homeCreatorId: creator);
        return k != null && k != CommitmentKind.loan && s.name.trim().isNotEmpty;
      });
      final loan = subs.firstWhere(
        (s) => resolveEffectiveCommitmentKind(s, homeCreatorId: creator) == CommitmentKind.loan,
      );
      final goal = (await db.select(db.localSavingGoals).get()).first;
      final card = (await db.select(db.localAccounts).get()).firstWhere((a) => a.kind == 'card');
      final habit = (await db.select(db.localHabits).get()).firstWhere((h) => h.name.trim().isNotEmpty);
      final paper = (await db.select(db.localPapers).get()).first;
      final category = spend.category!;
      kinds = {
        'spend': (V3SpendSheet.page(spend), spend.title.trim()),
        'bill': (V3BillItem.page(bill), bill.name.trim()),
        'loan': (V3LoanItem.page(loan), loan.name.trim()),
        'goal': (V3GoalItem.pageById(goal.id, name: goal.name), goal.name.trim()),
        'card': (V3AccountItem.page(card), card.nickname.trim()),
        'habit': (V3HabitItem.page(habit.id, name: habit.name), habit.name.trim()),
        'paper': (V3PaperItem.page(paper.id, name: paper.name), paper.name.trim()),
        'category': (V3SpendCategorySheet.page(categoryLabel: category), category.trim()),
      };
    });
    await p.c.read(paperLockProvider.notifier).unlock();
    await withClock(Clock.fixed(_nov28), () async {
      for (final e in kinds.entries) {
        await _host(tester, p.c, ItemSheetHost(page: e.value.$1));
        await _wait(tester, () => find.byKey(V3ItemSheet.sheetKey).evaluate().isNotEmpty);
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull, reason: e.key);
        expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget, reason: '${e.key}: a sheet');
        final ctx = tester.element(find.byType(V3ItemSheet));
        expect(ModalRoute.of(ctx), isNot(isA<PageRoute<dynamic>>()), reason: '${e.key}: no pushed page');
        expect(find.byKey(itemSheetHostPageKey), findsOneWidget, reason: '${e.key}: over its page');
        expect(tester.state<V3ItemSheetState>(find.byType(V3ItemSheet)).editing, isFalse, reason: e.key);
        expect(
          find.descendant(of: find.byKey(V3ItemSheet.sheetKey), matching: find.textContaining(RegExp(RegExp.escape(e.value.$2), caseSensitive: false))),
          findsWidgets,
          reason: '${e.key}: the real name "${e.value.$2}"',
        );
        await _shot(tester, 'sheet_${e.key}');
        // ignore: avoid_print
        print('V3.14k sheet ${e.key}: ${e.value.$2}');
      }
    });
    await _end(tester);
    await tester.runAsync(() async {
      expect(await _rows(p.db), p.rowsBefore, reason: 'opening every sheet wrote nothing');
    });
  });

  testWidgets('2. a category with spends is deleted and Undo puts it all back', (tester) async {
    final p = await _open(tester, _nov28);
    final db = p.db;
    late Map<String, String?> before;
    late String label;
    late String moveTo;
    late V3CategoryUndo undo;
    await tester.runAsync(() async {
      final spends = await db.select(db.localExpenses).get();
      before = {for (final e in spends) e.id: e.category};
      final counts = <String, int>{};
      for (final e in spends) {
        final c = e.category?.trim() ?? '';
        if (c.isNotEmpty) counts[c] = (counts[c] ?? 0) + 1;
      }
      final ranked = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
      label = ranked.first;
      moveTo = ranked[1];
      final editor = p.c.read(v3CategoryEditorProvider);
      final usage = await editor.usage(label);
      expect(usage.spends, greaterThan(0), reason: '$label has spends');
      undo = await editor.remove(label, moveTo: moveTo);
      expect((await editor.usage(label)).spends, 0, reason: 'deleted: its spends moved');
      // ignore: avoid_print
      print('V3.14k category: deleted $label (${usage.spends} spends moved to $moveTo), then Undo');
      await undo.undo();
      final after = await db.select(db.localExpenses).get();
      expect({for (final e in after) e.id: e.category}, before, reason: 'Undo puts every spend back');
      expect((await editor.usage(label)).spends, usage.spends);
    });
  });

  testWidgets('3. the pickers show real days, times and people; grey bands are '
      'the day\'s real plans', (tester) async {
    final p = await _open(tester, _nov28);
    // Wait for the Time sources to load from the copy.
    await tester.runAsync(() async {
      p.c.listen(v3TimeSourcesProvider, (_, _) {});
      for (var i = 0; i < 200 && !p.c.read(v3TimeSourcesProvider).hasValue; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    final parsed = CalendarParsed.of(p.c.read(v3TimeSourcesProvider).value!);
    expect(parsed.plans, isNotEmpty, reason: 'the seed holds plans');

    // A day with a timed plan: the bands are exactly that day's plans and routines.
    DateTime? day;
    for (var i = 0; i < 60 && day == null; i++) {
      final d = DateTime(2026, 11, 1).add(Duration(days: i));
      if (timePickerBusy(parsed, d).isNotEmpty) day = d;
    }
    expect(day, isNotNull, reason: 'a day with timed plans');
    final busy = timePickerBusy(parsed, day!);
    final real = {
      for (final o in occurrencesForDay(day: day, plans: parsed.plans, routines: parsed.routines))
        if (!o.isAllDay) o.title,
    };
    expect(busy.map((b) => b.name).toSet(), real, reason: 'bands come from real plans');
    final often = timePickerOften(parsed, TimePickerKind.plan);
    expect(often, isNotEmpty);
    // ignore: avoid_print
    print(
      'V3.14k Time picker ${day.toIso8601String().substring(0, 10)}: '
      '${[for (final b in busy) '${b.name} ${b.start}-${b.end}'].join(', ')}; often $often',
    );

    final header = p.c.read(v3HomeHeaderProvider);
    expect(header.viewer.name, 'Saba');
    expect(header.partner?.name, 'Ancy');
    final bill = (await tester.runAsync(
      () => (p.db.select(p.db.localSubscriptions)..where((s) => s.dueDay.isNotNull())).get(),
    ))!.first;

    final pickers = <String, Widget Function(BuildContext)>{
      'time': (_) => V3TimePicker(minutes: busy.first.start, busy: busy, often: often),
      'who': (c) => v3WhoPicker(c, current: V3WhoPick.both, you: header.viewer, partner: header.partner!),
      'day': (_) => V3DayOfMonthPicker(day: bill.dueDay!, today: _nov28),
    };
    await withClock(Clock.fixed(_nov28), () async {
      for (final e in pickers.entries) {
        await _host(
          tester,
          p.c,
          Scaffold(
            body: Center(child: Builder(builder: (c) => Material(child: e.value(c)))),
          ),
        );
        expect(tester.takeException(), isNull, reason: e.key);
        await _shot(tester, 'picker_${e.key}');
      }
      // Who shows the real people.
      await _host(
        tester,
        p.c,
        Scaffold(body: Builder(builder: (c) => v3WhoPicker(c, current: V3WhoPick.both, you: header.viewer, partner: header.partner!))),
      );
      expect(find.text('Saba'), findsOneWidget);
      expect(find.text('Ancy'), findsOneWidget);
      // Time shows the bands it was given (the day's real plans).
      await _host(tester, p.c, Scaffold(body: V3TimePicker(minutes: busy.first.start, busy: busy, often: often)));
      expect(tester.widget<V3TimePicker>(find.byType(V3TimePicker)).busy, busy);
      expect(find.byKey(V3TimePicker.rulerKey), findsOneWidget);
      // Day shows the real bill's day and the real month.
      await _host(tester, p.c, Scaffold(body: V3DayOfMonthPicker(day: bill.dueDay!, today: _nov28)));
      expect(find.byKey(V3DayOfMonthPicker.monthKey), findsOneWidget);
      // ignore: avoid_print
      print('V3.14k Day picker: ${bill.name} on day ${bill.dueDay}; Who: ${header.viewer.name}, ${header.partner!.name}');
    });
    await _end(tester);
  });
}
