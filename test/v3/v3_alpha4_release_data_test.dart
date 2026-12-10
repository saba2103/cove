// V3.13i item 2: the 3.1.0-alpha.4 real-data check.
// The lived-in v22 phone (`phase12V22File`: V3.10i's seed of v2 and v3 data
// plus Phase 12's missed items; no phone database was read) opened by this
// build:
// 1. nothing is lost, the schema is still 22;
// 2. every page reached from a tab draws its one back arrow beside the title;
// 3. the month menu lists the real months with their real states, and a past
//    month picked from the pill opens on Spends and on Money;
// 4. a spend added for another day keeps that day;
// 5. the income graph and the Expenses split draw with real numbers and say
//    Spends.
// Set COVE_SHOTS=1 to also write 393-wide screenshots to
// build/compare/V3.13i/real_data/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/expenses/expense_controller.dart' show expenseControllerProvider;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/add/v3_spend_when_picker_sheet.dart';
import 'package:cove/v3/bills/v3_bills_page.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans_page.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/reports/v3_month_report_sheet.dart';
import 'package:cove/v3/savings/v3_savings_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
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
    final f = File('build/compare/V3.13i/real_data/$name.png')..createSync(recursive: true);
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

/// The lived-in copy, its container at a fixed clock, and the row count it opened with.
class _Phone {
  late Directory dir;
  late AppDatabase db;
  late ProviderContainer c;
  late int rowsBefore;
}

Future<_Phone> _open(WidgetTester tester, DateTime now) async {
  final p = _Phone();
  await tester.runAsync(() async {
    p.dir = await Directory.systemTemp.createTemp('cove_v313i_');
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

final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

/// A root screen with the page pushed on top, as a tap from a tab does.
Future<void> _push(WidgetTester tester, ProviderContainer c, Widget page) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        navigatorKey: _nav,
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: const V3ToastHost(autoDismiss: false, child: Scaffold(body: SizedBox.expand())),
      ),
    ),
  );
  _nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => V3ToastHost(autoDismiss: false, child: page)));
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

  testWidgets('1 and 2. nothing lost; one back arrow beside the title on every '
      'page reached from a tab', (tester) async {
    final p = await _open(tester, _nov28);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(22),
        reason: 'no migration in Phase 13; v23 came in V3.18b');
    final pages = <String, Widget Function()>{
      'Spends': () => const V3SpendsPage(hasBottomNav: false),
      'Income': () => const V3IncomePage(hasBottomNav: false),
      'Bills': () => const V3BillsPage(hasBottomNav: false),
      'Loans': () => const V3LoansPage(hasBottomNav: false),
      'Savings': () => const V3SavingsPage(hasBottomNav: false),
      'Routines': () => const V3RoutinesPage(hasBottomNav: false),
      'Habits': () => const V3HabitsPage(hasBottomNav: false),
      'To-do': () => const V3TodoPage(hasBottomNav: false),
      'Mood': () => const V3MoodPage(hasBottomNav: false),
      'Documents': () => const V3DocumentsPage(hasBottomNav: false),
      'Accounts': () => const V3AccountsAndCardsPage(hasBottomNav: false),
    };
    await withClock(Clock.fixed(_nov28), () async {
      for (final e in pages.entries) {
        await _push(tester, p.c, e.value());
        if (find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(V3DocumentsLockGate.unlockKey));
          await _wait(tester, () => false, tries: 30);
        }
        expect(tester.takeException(), isNull, reason: e.key);
        final backs = find.byType(V3BackButton);
        expect(backs, findsOneWidget, reason: '${e.key}: one back arrow');
        final back = tester.getRect(backs);
        // The title is the topmost text with the page's name.
        final titles = find.text(e.key).evaluate().map((el) => tester.getRect(find.byWidget(el.widget))).toList()
          ..sort((a, b) => a.top.compareTo(b.top));
        expect(titles, isNotEmpty, reason: '${e.key}: title');
        final title = titles.first;
        // Beside the title's first line (a two-line title wraps under itself).
        expect(back.center.dy, inInclusiveRange(title.top, title.top + 48), reason: '${e.key}: arrow beside the title');
        expect(back.center.dx, lessThan(title.left), reason: '${e.key}: arrow before the title');
        await _shot(tester, 'header_${e.key.replaceAll(' ', '_').toLowerCase()}');
      }
    });
    await _end(tester);
    await tester.runAsync(() async {
      expect(await _rows(p.db), p.rowsBefore, reason: 'drawing every page wrote nothing');
    });
  });

  testWidgets('3. the month menu lists the real months with their real states', (tester) async {
    final p = await _open(tester, _nov28);
    await withClock(Clock.fixed(_nov28), () async {
      await _push(tester, p.c, const V3SpendsPage(hasBottomNav: false));
      final items = p.c.read(v3MonthPickerItemsProvider);
      final spends = p.c.read(v3AllDayToDaySpendsProvider);
      String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
      final spendMonths = {for (final s in spends) key(s.expenseDate)}
        ..removeWhere((m) => m.compareTo(key(_nov28)) > 0);
      final keys = items.map((i) => i.month).toList();
      expect(keys.length, greaterThan(3), reason: 'the seed holds months of spends');
      expect(keys, [...keys]..sort((a, b) => b.compareTo(a)), reason: 'newest first');
      expect(keys.toSet().containsAll(spendMonths), isTrue, reason: 'every month with spends is listed');
      final now = items.where((i) => i.isCurrentMonth).toList();
      expect(now, hasLength(1));
      expect(now.single.month, key(_nov28));
      expect(now.single.statusLine, startsWith('Now'));
      for (final i in items.where((i) => !i.isCurrentMonth && i.budget.total != null && i.budget.total! > 0)) {
        final b = i.budget.total!;
        final over = i.spent > b;
        expect(
          i.statusLine,
          '₹${formatCoveAmount((i.spent - b).abs())} ${over ? 'over' : 'under'} budget',
          reason: '${i.month}: real state',
        );
      }
      // ignore: avoid_print
      print(
        'V3.13i month menu: ${[for (final i in items) '${i.title}: ${i.statusLine} (₹${i.spent.round()})'].join(' | ')}',
      );

      // Pick a past month from the pill on Spends.
      final past = items.firstWhere((i) => !i.isCurrentMonth && i.spent > 0);
      await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
      await _wait(tester, () => find.byKey(V3MonthMenu.menuKey).evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, 'month_menu_spends');
      await tester.ensureVisible(find.byKey(V3MonthMenu.rowKey(past.month)));
      await tester.tap(find.byKey(V3MonthMenu.rowKey(past.month)));
      await _wait(tester, () => find.byKey(V3MonthMenu.menuKey).evaluate().isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      // A past month opens its report.
      await _wait(tester, () => find.byType(V3MonthReportSheet).evaluate().isNotEmpty);
      expect(find.byType(V3MonthReportSheet), findsOneWidget);
      expect(tester.widget<V3MonthReportSheet>(find.byType(V3MonthReportSheet)).month, past.month);
      await tester.pump(const Duration(milliseconds: 600));
      await _shot(tester, 'spends_past_month');

      // And on Money.
      await _push(tester, p.c, const V3MoneyPage(hasBottomNav: false));
      expect(find.byKey(V3MoneyPage.monthPillKey), findsOneWidget);
      await tester.tap(find.byKey(V3MoneyPage.monthPillKey));
      await _wait(tester, () => find.byKey(V3MonthMenu.menuKey).evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, 'month_menu_money');
      expect(find.byKey(V3MonthMenu.rowKey(past.month)), findsOneWidget);
      V3MenuHost.close();
      await tester.pump(const Duration(milliseconds: 400));
    });
    await _end(tester);
  });

  testWidgets('4. a spend added for another day keeps its day', (tester) async {
    final p = await _open(tester, _nov28);
    final picked = DateTime(2026, 11, 25);
    final when = v3SpendDayWithQuietTime(picked, keepTimeOf: _nov28, now: _nov28);
    late String id;
    await withClock(Clock.fixed(_nov28), () async {
      await _push(tester, p.c, const V3SpendsPage(hasBottomNav: false));
      // The writer Add a spend's Save calls, with the day the picker returns.
      String? saved;
      p.c
          .read(expenseControllerProvider)
          .logExpense(
            title: 'Chai',
            amount: 120,
            currency: 'INR',
            expenseDate: when,
            paidBy: p12Saba,
            category: 'Eating out',
          )
          .then((v) => saved = v);
      await _wait(tester, () => saved != null, tries: 200);
      expect(saved, isNotNull, reason: 'the spend saved');
      id = saved!;
      await _wait(tester, () => p.c.read(v3MonthSpendsProvider('2026-11')).any((e) => e.id == id));
    });
    final row = (await tester.runAsync(
      () => (p.db.select(p.db.localExpenses)..where((e) => e.id.equals(id))).getSingle(),
    ))!;
    expect(DateUtils.dateOnly(row.expenseDate), picked, reason: 'stored on the day picked');
    final groups = p.c.read(v3ActiveMonthSpendSnapshotProvider).dayGroups;
    final g = groups.firstWhere((g) => g.spends.any((e) => e.id == id));
    expect(g.spends.firstWhere((e) => e.id == id).expenseDate.day, 25, reason: 'listed under 25 Nov');
    await _end(tester);
    await tester.runAsync(() async {
      expect(await _rows(p.db), greaterThan(p.rowsBefore), reason: 'the spend was written');
    });
  });

  testWidgets('5. the income graph and the Expenses split draw with real numbers '
      'and say Spends', (tester) async {
    final p = await _open(tester, _nov28);
    await withClock(Clock.fixed(_nov28), () async {
      await _push(tester, p.c, const V3MoneyPage(hasBottomNav: false));
      final split = p.c.read(v3CurrentMonthOverviewSplitProvider);
      expect(split.incomeLanded, greaterThan(0), reason: 'the seed holds November pay');
      expect(split.others, greaterThan(0), reason: 'November has spends');
      expect(split.expenses, closeTo(split.others + split.loans + split.bills, 0.01));
      expect(split.billsSharePercent + split.loansSharePercent + split.otherSharePercent, 100);
      expect(MoneyOverviewSliceKind.others.label, 'Spends');
      final graph = find.byType(V3SplitBars);
      expect(graph, findsWidgets);
      expect(tester.widget<V3SplitBars>(graph.first).items.map((i) => i.label), contains('Spends'));
      await tester.dragUntilVisible(find.text('SPENDS'), find.byType(Scrollable).first, const Offset(0, -200));
      expect(find.text('SPENDS'), findsOneWidget);
      expect(find.text('OTHER'), findsNothing);
      expect(find.text('Others'), findsNothing);
      await _shot(tester, 'money_split');
      // ignore: avoid_print
      print(
        'V3.13i Money Nov: income ${split.incomeLanded} spends ${split.others} loans ${split.loans} '
        'bills ${split.bills} saved ${split.saved} left ${split.left}; shares '
        '${split.billsSharePercent}/${split.loansSharePercent}/${split.otherSharePercent}',
      );

      await _push(tester, p.c, const V3IncomePage(hasBottomNav: false));
      expect(find.byType(V3SplitBars), findsOneWidget, reason: 'Where the pay goes');
      final items = tester.widget<V3SplitBars>(find.byType(V3SplitBars)).items;
      expect(items.any((i) => i.amount > 0), isTrue);
      await tester.dragUntilVisible(find.byType(V3SplitBars), find.byType(Scrollable).first, const Offset(0, -300));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, 'income_graph');
    });
    await _end(tester);
  });
}
