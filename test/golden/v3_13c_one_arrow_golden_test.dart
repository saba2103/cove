// V3.13c: one back arrow beside the title on every page reached from a tab
// (change log 14, 45, 72). Each page is checked by the guard (exactly one
// arrow, beside the title, title top within 2 of the arrow) at 393, and at
// 200% text on 320 x 568; the 393 renders are the compare goldens.
import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/one_arrow_audit.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import 'golden_harness.dart';
import 'v3_documents_golden_test.dart' show documentsGoldenOverrides;
import 'v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;
import 'v3_todo_page_golden_test.dart' show todoGoldenOverrides;

class _Locked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.locked;
  @override
  Future<bool> unlock() async => false;
}

class _NoScreenLock extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.noScreenLock;
}

typedef _Case = ({
  String name,
  String title,
  Widget page,
  List<Override> Function() overrides,
  DateTime now,
  double height,
  PaperLockController Function()? lock,
});

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final more = V3MoreFixture.today();
  final cases = <_Case>[
    (
      name: 'routines',
      title: 'Routines',
      page: const V3RoutinesPage(hasBottomNav: false),
      overrides: () => routinesOverrides(
          timeBought: timeBoughtFromRows(V3TimeFixture.today().bills)),
      now: V3TimeFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'habits',
      title: 'Habits',
      page: const V3HabitsPage(hasBottomNav: false),
      overrides: () => habitsOverrides(),
      now: V3TimeFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'todo',
      title: 'To-do',
      page: const V3TodoPage(),
      overrides: () => todoGoldenOverrides(more),
      now: V3MoreFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'mood',
      title: 'Mood',
      page: const V3MoodPage(),
      overrides: () => moodGoldenOverrides(moodFrameEntries()),
      now: V3MoreFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'documents',
      title: 'Documents',
      page: const V3DocumentsPage(),
      overrides: () => documentsGoldenOverrides(more),
      now: V3MoreFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'documents_locked',
      title: 'Documents',
      page: const V3DocumentsPage(),
      overrides: () => documentsGoldenOverrides(more),
      lock: _Locked.new,
      now: V3MoreFixture.now,
      height: 852,
    ),
    (
      name: 'documents_no_screen_lock',
      title: 'Documents',
      page: const V3DocumentsPage(),
      overrides: () => documentsGoldenOverrides(more),
      lock: _NoScreenLock.new,
      now: V3MoreFixture.now,
      height: 852,
    ),
    (
      name: 'accounts',
      title: 'Accounts and cards',
      page: const V3AccountsAndCardsPage(),
      overrides: () => V3AccountFixtures.today().providerOverrides(),
      now: V3AccountFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'categories',
      title: 'Categories',
      page: const V3CategoriesPage(),
      overrides: () => V3SpendFixtures.today().providerOverrides(),
      now: V3SpendFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'all_loans',
      title: 'All loans',
      page: const V3AllLoansPage(),
      overrides: () => V3CommitmentFixtures.today().providerOverrides(),
      now: V3CommitmentFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'close_early',
      title: 'Close early',
      page: const V3CloseEarlyPage(),
      overrides: () => V3CommitmentFixtures.today().providerOverrides(),
      now: V3CommitmentFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'spend_category',
      title: 'Eating out',
      page: const V3SpendCategoryDetailPage(categoryLabel: 'Eating out'),
      overrides: () => V3SpendFixtures.today().providerOverrides(),
      now: V3SpendFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'spends',
      title: 'Spends',
      page: const V3SpendsPage(),
      overrides: () => V3SpendFixtures.today().providerOverrides(),
      now: V3SpendFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'bills',
      title: 'Bills',
      page: const V3BillsPage(),
      overrides: () => V3CommitmentFixtures.today().providerOverrides(),
      now: V3CommitmentFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'loans',
      title: 'Loans',
      page: const V3LoansPage(),
      overrides: () => V3CommitmentFixtures.today().providerOverrides(),
      now: V3CommitmentFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'savings',
      title: 'Savings',
      page: const V3SavingsPage(),
      overrides: () => V3SavingsFixtures.today().providerOverrides(),
      now: V3SavingsFixtures.today().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'income',
      title: 'Income',
      page: const V3IncomePage(),
      overrides: () => V3IncomeFixtures.today().providerOverrides(),
      now: V3IncomeFixtures.today().now,
      height: 852,
      lock: null,
    ),
    // Day one, opened from a tab.
    (
      name: 'spends_day_one',
      title: 'Spends',
      page: const V3SpendsPage(),
      overrides: () => V3SpendFixtures.dayOne().providerOverrides(),
      now: V3SpendFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'bills_day_one',
      title: 'Bills',
      page: const V3BillsPage(),
      overrides: () => V3CommitmentFixtures.dayOne().providerOverrides(),
      now: V3CommitmentFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'loans_day_one',
      title: 'Loans',
      page: const V3LoansPage(),
      overrides: () => V3CommitmentFixtures.dayOne().providerOverrides(),
      now: V3CommitmentFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'savings_day_one',
      title: 'Savings',
      page: const V3SavingsPage(),
      overrides: () => V3SavingsFixtures.dayOne().providerOverrides(),
      now: V3SavingsFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'income_day_one',
      title: 'Income',
      page: const V3IncomePage(),
      overrides: () => V3IncomeFixtures.dayOne().providerOverrides(),
      now: V3IncomeFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
    (
      name: 'mood_day_one',
      title: 'Mood',
      page: const V3MoodPage(),
      overrides: () => moodGoldenOverrides(const []),
      now: V3MoreFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'documents_day_one',
      title: 'Documents',
      page: const V3DocumentsPage(),
      overrides: () => documentsGoldenOverrides(V3MoreFixture.dayOne()),
      now: V3MoreFixture.now,
      height: 852,
      lock: null,
    ),
    (
      name: 'accounts_day_one',
      title: 'Accounts and cards',
      page: const V3AccountsAndCardsPage(showDayOneBackButton: true),
      overrides: () => V3AccountFixtures.dayOne().providerOverrides(),
      now: V3AccountFixtures.dayOne().now,
      height: 852,
      lock: null,
    ),
  ];

  // Goldens at 393 for the frames named in the prompt; the rest are guard-only.
  const goldens = {
    'routines', 'habits', 'todo', 'mood', 'documents', 'documents_locked',
    'accounts', 'categories', 'all_loans', 'spends', 'bills', 'loans',
    'savings',
  };

  for (final c in cases) {
    testWidgets('${c.name}: one arrow beside the title at 393', (tester) async {
      final semantics = tester.ensureSemantics();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13c_${c.name}',
        c.page,
        widths: [Size(393, c.height), if (c.name == 'spends') const Size(320, 700)],
        textScales: const [1.0],
        overrides: c.overrides(),
        wrap: c.lock == null
            ? null
            : (w) => ProviderScope(
                  overrides: [paperLockProvider.overrideWith(c.lock!)],
                  child: w,
                ),
        clock: Clock.fixed(c.now),
        onCapture: (tester, path, size, scale) async {
          expectOneArrowBesideTitle(tester, title: c.title);
          expectBackFirstInHeader(tester, c.title);
          if (goldens.contains(c.name)) {
            await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
          }
        },
      );
      semantics.dispose();
    });

    testWidgets('${c.name}: 200% text on 320 x 568', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13c_${c.name}',
        c.page,
        widths: const [Size(320, 568)],
        textScales: const [2.0],
        overrides: c.overrides(),
        wrap: c.lock == null
            ? null
            : (w) => ProviderScope(
                  overrides: [paperLockProvider.overrideWith(c.lock!)],
                  child: w,
                ),
        clock: Clock.fixed(c.now),
        onCapture: (tester, path, size, scale) async {
          expect(tester.takeException(), isNull);
          expectOneArrowBesideTitle(tester);
        },
      );
    });
  }
}
