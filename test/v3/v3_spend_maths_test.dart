import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

class _ActiveHomeStub extends ActiveHomeNotifier {
  final String id;
  _ActiveHomeStub(this.id);

  @override
  String? build() => id;
}

class _AuthStub extends AuthNotifier {
  final CoveUser user;
  _AuthStub(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _ShellFlagStub extends V3ShellFlagNotifier {
  final bool enabled;
  _ShellFlagStub(this.enabled);

  @override
  bool build() => enabled;
}

LocalExpense _makeExpense({
  required String id,
  String homeId = V3SpendFixture.homeId,
  required String title,
  required double amount,
  required DateTime date,
  String paidBy = V3SpendFixture.viewerUserId,
  double splitRatio = 0.5,
  String? category = 'Groceries',
  String? paymentMethod = 'upi',
  bool isTransfer = false,
  DateTime? createdAt,
}) {
  return LocalExpense(
    id: id,
    homeId: homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: paidBy,
    splitRatio: splitRatio,
    expenseDate: date,
    category: category,
    paymentMethod: paymentMethod,
    isTransfer: isTransfer,
    createdAt: createdAt ?? date,
  );
}

MonthBudget _makeBudget({
  String month = '2026-10',
  double? total = 50000,
  Map<String, double> categories = const <String, double>{},
}) {
  return MonthBudget(
    month: month,
    source: total == null ? BudgetMonthSource.none : BudgetMonthSource.exactMonth,
    sourceMonth: total == null ? null : month,
    total: total,
    categories: categories,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('1. Month totals (spent, budget, left, pace, keepTo, runsOut, over)', () {
    test('matches Figma 486:13469 (Today, Wed 21 Oct 2026, heading over)', () {
      final fixture = V3SpendFixtures.today();
      final snap = fixture.snapshotForMonth('2026-10');
      final t = snap.totals;

      expect(t.month, '2026-10');
      expect(t.monthName, 'October');
      expect(t.monthShort, 'Oct');
      expect(t.daysInMonth, 31);
      expect(t.daysElapsed, 21);
      expect(t.daysRemaining, 10);
      expect(t.spendCount, 39);
      expect(t.spent, 38420);
      expect(formatCoveAmount(t.spent), '38,420');
      expect(t.budget, 50000);
      expect(formatCoveAmount(t.budget!), '50,000');
      expect(t.dailyBudget, 1613); // round(50000 / 31)
      expect(t.left, 11580);
      expect(formatCoveAmount(t.left!, compact: true), '11.6K');
      expect(t.pace, 1830); // round(38420 / 21)
      expect(formatCoveAmount(t.pace, compact: true), '1.8K');
      expect(t.keepTo, 1158); // floor(11580 / 10)
      expect(formatCoveAmount(t.keepTo!, compact: true), '1.2K');
      expect(t.runsOutDate, DateTime(2026, 10, 27)); // floor(50000 / 1830)
      expect(t.ranOutDate, isNull);
      expect(t.budgetDepletionDate, DateTime(2026, 10, 27));
      expect(t.isHeadingOver, isTrue);
      expect(t.isAheadOfProRataPace, isTrue);
      expect(t.isOverBudget, isFalse);
      expect(t.overBy, 0.0);
      expect(t.hasReachedWarnThreshold, isFalse); // 76.84% < 80%
    });

    test('matches Figma 486:14549 (Over budget, Fri 30 Oct 2026)', () {
      final fixture = V3SpendFixtures.overBudget();
      final snap = fixture.snapshotForMonth('2026-10');
      final t = snap.totals;

      expect(t.daysInMonth, 31);
      expect(t.daysElapsed, 30);
      expect(t.daysRemaining, 1);
      expect(t.spendCount, 57);
      expect(t.spent, 52340);
      expect(formatCoveAmount(t.spent), '52,340');
      expect(t.budget, 50000);
      expect(t.left, -2340);
      expect(
        formatCoveAmount(t.left!, compact: true, symbol: '₹'),
        '$kCoveTrueMinus₹2.3K',
      );
      expect(t.overBy, 2340);
      expect(formatCoveAmount(t.overBy, compact: true), '2.3K');
      expect(formatCoveAmount(t.overBy), '2,340');
      expect(t.pace, 1745); // round(52340 / 30)
      expect(formatCoveAmount(t.pace, compact: true), '1.7K');
      expect(t.keepTo, 0);
      expect(t.isOverBudget, isTrue);
      expect(t.isHeadingOver, isFalse);
      expect(t.runsOutDate, isNull);
      expect(t.ranOutDate, DateTime(2026, 10, 27)); // crossed 50,000 on 27 Oct
      expect(t.budgetDepletionDate, DateTime(2026, 10, 27));
      expect(t.nextMonthStart, DateTime(2026, 11, 1));
      expect(t.hasReachedWarnThreshold, isTrue);
    });

    test('matches Figma 486:15440 (Celebration: budget held in September)', () {
      final fixture = V3SpendFixtures.today();
      final sep = fixture.snapshotForMonth('2026-09').totals;

      expect(sep.monthName, 'September');
      expect(sep.daysInMonth, 30);
      expect(sep.daysElapsed, 30);
      expect(sep.daysRemaining, 0);
      expect(sep.isCompletedMonth, isTrue);
      expect(sep.spent, 46180);
      expect(sep.budget, 50000);
      expect(sep.left, 3820);
      expect(formatCoveAmount(sep.spent), '46,180');
      expect(formatCoveAmount(sep.left!), '3,820');
      expect(sep.isOverBudget, isFalse);
      expect(sep.isBudgetHeld, isTrue);
    });

    test('handles no budget set and budget 0 identically as unset', () {
      final now = DateTime(2026, 10, 15, 10, 30);
      final expenses = <LocalExpense>[
        _makeExpense(
          id: 'e1',
          title: 'Coffee',
          amount: 420,
          date: DateTime(2026, 10, 10, 9, 0),
        ),
      ];

      final unsetTotals = computeMonthSpendTotals(
        month: '2026-10',
        expenses: expenses,
        monthBudget: _makeBudget(total: null),
        now: now,
      );
      final zeroTotals = computeMonthSpendTotals(
        month: '2026-10',
        expenses: expenses,
        monthBudget: _makeBudget(total: 0),
        now: now,
      );

      for (final t in <MonthSpendTotals>[unsetTotals, zeroTotals]) {
        expect(t.spent, 420);
        expect(t.hasBudget, isFalse);
        expect(t.budget, isNull);
        expect(t.dailyBudget, isNull);
        expect(t.left, isNull);
        expect(t.keepTo, isNull);
        expect(t.runsOutDate, isNull);
        expect(t.ranOutDate, isNull);
        expect(t.isOverBudget, isFalse);
        expect(t.isHeadingOver, isFalse);
        expect(t.pace, 28); // round(420 / 15)
      }
    });

    test('handles the 1st day of the month across zero, calm, fast, and over spends', () {
      final oct1 = DateTime(2026, 10, 1, 9, 30);
      final budget = _makeBudget(month: '2026-10', total: 50000);

      // 0 spent on 1 Oct
      final emptyDay1 = computeMonthSpendTotals(
        month: '2026-10',
        expenses: const <LocalExpense>[],
        monthBudget: budget,
        now: oct1,
      );
      expect(emptyDay1.daysElapsed, 1);
      expect(emptyDay1.daysRemaining, 30);
      expect(emptyDay1.pace, 0);
      expect(emptyDay1.left, 50000);
      expect(emptyDay1.keepTo, 1666); // floor(50000 / 30)
      expect(emptyDay1.runsOutDate, isNull);
      expect(emptyDay1.isOverBudget, isFalse);

      // Calm ₹820 spent on 1 Oct (under ₹1,613/day)
      final calmDay1 = computeMonthSpendTotals(
        month: '2026-10',
        expenses: <LocalExpense>[
          _makeExpense(id: 'a', title: 'Milk', amount: 820, date: oct1),
        ],
        monthBudget: budget,
        now: oct1,
      );
      expect(calmDay1.pace, 820);
      expect(calmDay1.keepTo, 1639); // floor(49180 / 30)
      expect(calmDay1.runsOutDate, isNull);
      expect(calmDay1.isHeadingOver, isFalse);

      // Fast ₹2,500 spent on 1 Oct -> pace 2,500 -> runs out 20 Oct
      final fastDay1 = computeMonthSpendTotals(
        month: '2026-10',
        expenses: <LocalExpense>[
          _makeExpense(id: 'b', title: 'Dinner', amount: 2500, date: oct1),
        ],
        monthBudget: budget,
        now: oct1,
      );
      expect(fastDay1.pace, 2500);
      expect(fastDay1.runsOutDate, DateTime(2026, 10, 20));
      expect(fastDay1.isHeadingOver, isTrue);

      // Over budget on 1 Oct (₹55,000)
      final overDay1 = computeMonthSpendTotals(
        month: '2026-10',
        expenses: <LocalExpense>[
          _makeExpense(id: 'c', title: 'Trip', amount: 55000, date: oct1),
        ],
        monthBudget: budget,
        now: oct1,
      );
      expect(overDay1.isOverBudget, isTrue);
      expect(overDay1.ranOutDate, DateTime(2026, 10, 1));
      expect(overDay1.keepTo, 0);
    });

    test('handles 31-day, 28-day, and 29-day leap-year months and last-day boundary', () {
      // 28-day Feb 2026 on day 14
      final febNow = DateTime(2026, 2, 14, 12, 0);
      final febTotals = computeMonthSpendTotals(
        month: '2026-02',
        expenses: <LocalExpense>[
          _makeExpense(
            id: 'f1',
            title: 'Groceries',
            amount: 14000,
            date: DateTime(2026, 2, 10, 10, 0),
          ),
        ],
        monthBudget: _makeBudget(month: '2026-02', total: 28000),
        now: febNow,
      );
      expect(febTotals.daysInMonth, 28);
      expect(febTotals.dailyBudget, 1000);
      expect(febTotals.daysElapsed, 14);
      expect(febTotals.daysRemaining, 14);
      expect(febTotals.pace, 1000);
      expect(febTotals.keepTo, 1000);
      expect(febTotals.runsOutDate, isNull); // 1000 * 28 == 28000 (lasts month)

      // 29-day leap Feb 2028
      final leapTotals = computeMonthSpendTotals(
        month: '2028-02',
        expenses: const <LocalExpense>[],
        monthBudget: _makeBudget(month: '2028-02', total: 29000),
        now: DateTime(2028, 2, 1, 8, 0),
      );
      expect(leapTotals.daysInMonth, 29);
      expect(leapTotals.daysRemaining, 28);
      expect(leapTotals.dailyBudget, 1000);

      // Last day of 31-day month (31 Oct) with ₹10 left (pace rounds up to 1613)
      final oct31 = computeMonthSpendTotals(
        month: '2026-10',
        expenses: <LocalExpense>[
          _makeExpense(
            id: 'o31',
            title: 'Groceries',
            amount: 49990,
            date: DateTime(2026, 10, 31, 18, 0),
          ),
        ],
        monthBudget: _makeBudget(month: '2026-10', total: 50000),
        now: DateTime(2026, 10, 31, 20, 0),
      );
      expect(oct31.daysRemaining, 0);
      expect(oct31.left, 10);
      expect(oct31.isOverBudget, isFalse);
      expect(oct31.runsOutDate, isNull); // never predicts a past day on day 31
      expect(oct31.keepTo, 0);
    });

    test('excludes other-month spends, deleted spends, transfers, and bill/EMI mirrors', () {
      final now = DateTime(2026, 10, 15, 10, 30);
      final mixed = <LocalExpense>[
        _makeExpense(
          id: 'valid_1',
          title: 'Fruits',
          amount: 550.25,
          date: DateTime(2026, 10, 5, 10, 0),
        ),
        _makeExpense(
          id: 'valid_2',
          title: 'Bread',
          amount: 99.75,
          date: DateTime(2026, 10, 12, 18, 0),
        ),
        // Dated in September
        _makeExpense(
          id: 'other_sep',
          title: 'Old spend',
          amount: 5000,
          date: DateTime(2026, 9, 30, 23, 50),
        ),
        // Dated in November
        _makeExpense(
          id: 'other_nov',
          title: 'Future spend',
          amount: 4000,
          date: DateTime(2026, 11, 1, 0, 10),
        ),
        // Deleted spend
        _makeExpense(
          id: 'deleted_1',
          title: 'Deleted dinner',
          amount: 1200,
          date: DateTime(2026, 10, 8, 20, 0),
        ),
        // Partner transfer
        _makeExpense(
          id: 'transfer_1',
          title: 'Transfer',
          amount: 15000,
          date: DateTime(2026, 10, 9, 12, 0),
          isTransfer: true,
        ),
        // Legacy bill renewal & EMI mirror rows from SubscriptionController
        _makeExpense(
          id: 'bill_mirror',
          title: 'Netflix (Renewal)',
          amount: 649,
          category: 'Utilities • Recurring subscription renewal',
          date: DateTime(2026, 10, 11, 9, 0),
        ),
        _makeExpense(
          id: 'emi_mirror',
          title: 'MacBook EMI (EMI Installment 6/12)',
          amount: 8500,
          category: 'Loan • EMI payment via HDFC',
          date: DateTime(2026, 10, 12, 9, 0),
        ),
      ];

      final totals = computeMonthSpendTotals(
        month: '2026-10',
        expenses: mixed,
        monthBudget: _makeBudget(month: '2026-10', total: 600.0),
        now: now,
        deletedIds: const <String>{'deleted_1'},
      );

      expect(totals.spendCount, 2);
      expect(totals.spent, 650.0); // 550.25 + 99.75
      expect(totals.left, -50.0);
      expect(totals.overBy, 50.0);
      expect(totals.isOverBudget, isTrue);
    });

    test('preserves paise accuracy and avoids IEEE-754 float drift', () {
      final now = DateTime(2026, 10, 10, 12, 0);
      final expenses = <LocalExpense>[
        _makeExpense(id: 'p1', title: 'A', amount: 100.10, date: now),
        _makeExpense(id: 'p2', title: 'B', amount: 200.20, date: now),
        _makeExpense(id: 'p3', title: 'C', amount: 700.45, date: now),
      ];
      final totals = computeMonthSpendTotals(
        month: '2026-10',
        expenses: expenses,
        monthBudget: _makeBudget(month: '2026-10', total: 1000.00),
        now: now,
      );

      expect(totals.spent, 1000.75);
      expect(totals.left, -0.75);
      expect(totals.overBy, 0.75);
      expect(totals.isOverBudget, isTrue);
      expect(formatCoveAmount(totals.spent), '1,000.75');
      expect(
        formatCoveAmount(totals.left!, symbol: '₹'),
        '$kCoveTrueMinus₹0.75',
      );
    });
  });

  group('2. Who spent (largest-remainder shares summing to 100)', () {
    test('matches Today (56% / 44%) and Over budget (55% / 45%) fixtures', () {
      final todayWho = V3SpendFixtures.today().snapshotForMonth().whoSpent;
      expect(todayWho.viewer.label, 'You');
      expect(todayWho.viewer.amount, 21560);
      expect(todayWho.viewer.sharePercent, 56);
      expect(todayWho.viewer.spendCount, 16);
      expect(todayWho.partner.label, 'Ancy');
      expect(todayWho.partner.amount, 16860);
      expect(todayWho.partner.sharePercent, 44);
      expect(todayWho.partner.spendCount, 23);
      expect(todayWho.viewer.sharePercent + todayWho.partner.sharePercent, 100);

      final overWho = V3SpendFixtures.overBudget().snapshotForMonth().whoSpent;
      expect(overWho.viewer.amount, 28900);
      expect(overWho.viewer.sharePercent, 55);
      expect(overWho.partner.amount, 23440);
      expect(overWho.partner.sharePercent, 45);
      expect(overWho.viewer.sharePercent + overWho.partner.sharePercent, 100);
    });

    test('rounds 52.5% / 47.5% tie to 53 + 47 = 100 and returns 0 / 0 when empty', () {
      final now = DateTime(2026, 10, 15);
      final tieWho = computeWhoSpent(
        monthSpends: <LocalExpense>[
          _makeExpense(
            id: '1',
            title: 'Snack',
            amount: 105,
            date: now,
            paidBy: 'u_me',
          ),
          _makeExpense(
            id: '2',
            title: 'Tea',
            amount: 95,
            date: now,
            paidBy: 'u_partner',
          ),
        ],
        currentUserId: 'u_me',
        partnerLabel: 'Ancy',
      );
      expect(tieWho.viewer.sharePercent, 53);
      expect(tieWho.partner.sharePercent, 47);
      expect(tieWho.viewer.sharePercent + tieWho.partner.sharePercent, 100);

      final emptyWho = computeWhoSpent(
        monthSpends: const <LocalExpense>[],
        currentUserId: 'u_me',
      );
      expect(emptyWho.viewer.sharePercent, 0);
      expect(emptyWho.partner.sharePercent, 0);
      expect(emptyWho.totalSpent, 0.0);
    });
  });

  group('3. Per-category rows & category mapping', () {
    test('sorts by total desc, sums shares to 100, and computes left/over/unbudgeted', () {
      final rows = V3SpendFixtures.today().snapshotForMonth().categories;
      expect(rows.length, 8);
      expect(
        rows.map((r) => r.label).toList(),
        <String>[
          'Travel',
          'Groceries',
          'Health',
          'Eating out',
          'Home',
          'Fuel',
          'Gifts',
          'Pets',
        ],
      );
      expect(
        rows.map((r) => r.total).toList(),
        <double>[9200, 8630, 4480, 4350, 3780, 3180, 2491, 2309],
      );
      // Largest-remainder ensures the 8 sibling shares sum to 100 (fixing naive 99% in 486:13469)
      final shareSum = rows.fold<int>(0, (s, r) => s + r.sharePercent);
      expect(shareSum, 100);
      expect(
        rows.map((r) => r.sharePercent).toList(),
        <int>[24, 22, 12, 11, 10, 8, 7, 6],
      );

      // Unbudgeted category (Travel)
      final travel = rows[0];
      expect(travel.spendCount, 1);
      expect(travel.hasBudget, isFalse);
      expect(travel.budget, isNull);
      expect(travel.left, isNull);
      expect(travel.overAmount, isNull);
      expect(travel.isOverBudget, isFalse);

      // Within-budget category (Groceries: 8,630 of 12,000 -> 3,370 left)
      final groceries = rows[1];
      expect(groceries.spendCount, 10);
      expect(groceries.budget, 12000);
      expect(groceries.left, 3370);
      expect(groceries.isOverBudget, isFalse);
      expect(groceries.overAmount, isNull);

      // Over-budget category (Eating out: 4,350 vs 4,000 -> 350 over)
      final eatingOut = rows[3];
      expect(eatingOut.spendCount, 9);
      expect(eatingOut.budget, 4000);
      expect(eatingOut.left, -350);
      expect(eatingOut.overAmount, 350);
      expect(eatingOut.isOverBudget, isTrue);

      // Over-budget fixture shares also sum to 100 (fixing naive 101% in 486:14549)
      final overRows =
          V3SpendFixtures.overBudget().snapshotForMonth().categories;
      expect(overRows.fold<int>(0, (s, r) => s + r.sharePercent), 100);
    });

    test('keeps legacy v2 and custom categories unmerged, orders others by spend count, and resolves v2 vs neutral mid colours', () {
      final now = DateTime(2026, 10, 15);
      final expenses = <LocalExpense>[
        _makeExpense(
          id: '1',
          title: 'Electricity',
          amount: 1000,
          category: 'Home & Utilities • October bill',
          date: now,
        ),
        _makeExpense(
          id: '2',
          title: 'Bistro',
          amount: 600,
          category: 'Dining Out',
          date: now,
        ),
        _makeExpense(
          id: '3',
          title: 'Metro',
          amount: 200,
          category: 'Travel & Transport',
          date: now,
        ),
        _makeExpense(
          id: '4',
          title: 'Vitamins',
          amount: 300,
          category: 'Health & Personal',
          date: now,
        ),
        _makeExpense(
          id: '5',
          title: 'Movie tickets',
          amount: 500,
          category: 'Entertainment',
          date: now,
        ),
        _makeExpense(
          id: '6',
          title: 'Shoes',
          amount: 1400,
          category: 'Shopping',
          date: now,
        ),
        _makeExpense(
          id: '7',
          title: 'Jacket',
          amount: 800,
          category: 'Shopping',
          date: now,
        ),
        _makeExpense(
          id: '8',
          title: 'Notebook',
          amount: 200,
          category: 'General',
          date: now,
        ),
      ];

      // Only the 8 v3 categories resolve to V3SpendCategory; legacy v2 names are never merged or remapped.
      expect(resolveV3SpendCategory('Groceries'), V3SpendCategory.groceries);
      expect(resolveV3SpendCategory('eatingOut'), V3SpendCategory.eatingOut);
      expect(resolveV3SpendCategory('Home & Utilities'), isNull);
      expect(resolveV3SpendCategory('Dining Out'), isNull);
      expect(resolveV3SpendCategory('Travel & Transport'), isNull);
      expect(resolveV3SpendCategory('Health & Personal'), isNull);
      expect(resolveV3SpendCategory('Entertainment'), isNull);
      expect(resolveV3SpendCategory('Shopping'), isNull);
      expect(resolveV3SpendCategory('General'), isNull);

      final unmapped = findUnmappedSpendCategories(expenses);
      expect(
        unmapped,
        <String>{
          'Home & Utilities',
          'Dining Out',
          'Travel & Transport',
          'Health & Personal',
          'Entertainment',
          'Shopping',
          'General',
        },
      );

      // Unified category list: 8 v3 in frame order first, then others by spend count desc.
      final options = buildV3SpendCategoryOptions(
        expenses: expenses,
        customCategories: const <String>['Books'],
      );
      expect(
        options.take(8).map((o) => o.label).toList(),
        <String>[
          'Groceries',
          'Home',
          'Eating out',
          'Pets',
          'Health',
          'Fuel',
          'Travel',
          'Gifts',
        ],
      );
      // Shopping has 2 spends, so it leads the non-v3 tail; Books has 0 spends so it trails 1-spend items.
      final others = options.skip(8).toList();
      expect(others.first.label, 'Shopping');
      expect(others.first.spendCount, 2);
      expect(others.last.label, 'Books');
      expect(others.last.spendCount, 0);

      // Colours: custom/General with no v2 hue use neutral V3Colors.mid (never an invented hue).
      expect(resolveV3SpendCategoryColor('General'), V3Colors.mid);
      expect(resolveV3SpendCategoryColor('Books'), V3Colors.mid);
      expect(resolveV3SpendCategoryMarkColor('General'), V3Colors.midMark);
      expect(resolveV3SpendCategoryColor('Entertainment'), isNot(V3Colors.mid));
      expect(resolveV3SpendCategoryColor('Shopping'), isNot(V3Colors.mid));

      final rows = computeCategorySpendRows(
        monthSpends: expenses,
        monthBudget: _makeBudget(
          categories: const <String, double>{'Dining Out': 500},
        ),
      );
      expect(rows.fold<double>(0.0, (s, r) => s + r.total), 5000.0);
      expect(rows.fold<int>(0, (s, r) => s + r.sharePercent), 100);
      final diningRow = rows.firstWhere((r) => r.label == 'Dining Out');
      expect(diningRow.isOverBudget, isTrue);
      expect(diningRow.overAmount, 100);
    });
  });

  group('4. Biggest spends & See all / All lists', () {
    test('computes top three, 43% / 32% share labels, and full sorted lists', () {
      final todayBig = V3SpendFixtures.today().snapshotForMonth().biggest;
      expect(todayBig.hasMinimumForSection, isTrue);
      expect(todayBig.topThree.length, 3);
      expect(
        todayBig.topThree.map((e) => e.title).toList(),
        <String>[
          'Flight tickets to Chennai',
          'Dentist, both of us',
          'Monthly stock-up',
        ],
      );
      expect(todayBig.topThreeTotal, 16540);
      expect(todayBig.topThreeSharePercent, 43);
      expect(todayBig.shareLabel, '43% of all spends');
      expect(todayBig.allByAmount.length, 39);
      expect(todayBig.allByDateDesc.length, 39);
      expect(todayBig.allByAmount.first.amount, 9200);
      expect(todayBig.allByDateDesc.first.expenseDate.day, 21);

      final overBig = V3SpendFixtures.overBudget().snapshotForMonth().biggest;
      expect(overBig.topThreeSharePercent, 32);
      expect(overBig.shareLabel, '32% of all spends');
      expect(overBig.allByAmount.length, 57);

      // Fewer than 3 spends
      final twoOnly = computeBiggestSpends(
        monthSpends: todayBig.topThree.take(2),
      );
      expect(twoOnly.hasMinimumForSection, isFalse);
      expect(twoOnly.topThree.length, 2);
      expect(twoOnly.topThreeSharePercent, 100);
    });
  });

  group('5. Daily series (day totals & cumulative line)', () {
    test('builds 31-day October series with weekday offset, today, future, and cumulative line', () {
      final series = V3SpendFixtures.today().snapshotForMonth().dailySeries;
      expect(series.daysInMonth, 31);
      expect(series.leadingWeekdayOffset, 3); // 1 Oct 2026 is Thursday (Mon=0..Thu=3)
      expect(series.dailyBudget, 1613);
      expect(series.days.length, 31);

      final day1 = series.days[0];
      expect(day1.day, 1);
      expect(day1.dayTotal, 820);
      expect(day1.cumulativeTotal, 820);
      expect(day1.elapsedCumulativeTotal, 820);
      expect(day1.isOverDailyBudget, isFalse);

      final day7 = series.days[6];
      expect(day7.dayTotal, 9200);
      expect(day7.isOverDailyBudget, isTrue);

      final day21 = series.days[20];
      expect(day21.day, 21);
      expect(day21.isToday, isTrue);
      expect(day21.isFuture, isFalse);
      expect(day21.dayTotal, 5631);
      expect(day21.cumulativeTotal, 38420);
      expect(day21.elapsedCumulativeTotal, 38420);
      expect(day21.isOverDailyBudget, isTrue);

      final day22 = series.days[21];
      expect(day22.isFuture, isTrue);
      expect(day22.isQuiet, isTrue);
      expect(day22.dayTotal, 0);
      expect(day22.cumulativeTotal, 38420);
      expect(day22.elapsedCumulativeTotal, isNull);
    });
  });

  group('6. Add-time hints (big spend, month/category over, last time, same spend)', () {
    test('(6a) Big spend pause uses threshold >= 3 * dailyBudget and exact frame copy', () {
      // October: 50,000 / 31 -> dailyBudget = 1,613; threshold = 3 * 1,613 = 4,839
      expect(
        computeBigSpendHint(
          amount: 4838.99,
          monthlyBudget: 50000,
          daysInMonth: 31,
        ),
        isNull,
      );

      final atThreshold = computeBigSpendHint(
        amount: 4839,
        monthlyBudget: 50000,
        daysInMonth: 31,
      );
      expect(atThreshold, isNotNull);
      expect(atThreshold!.daysOfBudget, 3);
      expect(
        atThreshold.text,
        'That’s 3 days of budget. Worth it? Then go ahead.',
      );
      expect(atThreshold.isWarning, isFalse);

      // Frame 486:15924: ₹6,500 -> 4 days
      final frame6500 = computeBigSpendHint(
        amount: 6500,
        monthlyBudget: 50000,
        daysInMonth: 31,
      );
      expect(frame6500!.daysOfBudget, 4);
      expect(
        frame6500.text,
        'That’s 4 days of budget. Worth it? Then go ahead.',
      );

      // No budget or zero budget -> null
      expect(
        computeBigSpendHint(amount: 25000, monthlyBudget: null, daysInMonth: 31),
        isNull,
      );
      expect(
        computeBigSpendHint(amount: 25000, monthlyBudget: 0, daysInMonth: 31),
        isNull,
      );
    });

    test('(6b) Month over budget (486:14414) and Category over budget (486:14477)', () {
      // Frame 486:14414: spentSoFar = 38,420, amount = 12,420, budget = 50,000 -> ₹840 over
      final monthHint = computeMonthOverBudgetHint(
        amount: 12420,
        spentSoFar: 38420,
        monthlyBudget: 50000,
        monthName: 'October',
      );
      expect(monthHint, isNotNull);
      expect(monthHint!.kind, AddSpendHintKind.takesMonthOverBudget);
      expect(monthHint.overAmount, 840);
      expect(monthHint.text, 'This takes October ₹840 over budget.');
      expect(monthHint.isWarning, isTrue);

      // Frame 486:14477: Eating out spentSoFar = 3,730 (before Toit ₹620), amount = 620, budget = 4,000 -> ₹350 over
      final catHint = computeCategoryOverBudgetHint(
        amount: 620,
        categoryLabel: 'Eating out',
        categorySpentSoFar: 3730,
        categoryBudget: 4000,
      );
      expect(catHint, isNotNull);
      expect(catHint!.kind, AddSpendHintKind.takesCategoryOverBudget);
      expect(catHint.overAmount, 350);
      expect(
        catHint.text,
        'This takes Eating out ₹350 over its ₹4,000 budget.',
      );

      // Category note wins over month note when both apply (V3.2d rule 3)
      final todayFixture = V3SpendFixtures.today();
      final octSpends = todayFixture.expenses
          .where((e) => e.expenseDate.month == 10)
          .toList();
      final bothApply = resolveAddSpendHint(
        amount: 12420,
        monthSpends: octSpends,
        monthBudget: todayFixture.budgetForMonth('2026-10'),
        month: '2026-10',
        selectedCategory: 'Groceries', // 8,630 + 12,420 = 21,050 > 12,000 AND 38,420 + 12,420 > 50,000
      );
      expect(bothApply!.kind, AddSpendHintKind.takesCategoryOverBudget);
      expect(
        bothApply.text,
        'This takes Groceries ₹9,050 over its ₹12,000 budget.',
      );

      // Unbudgeted category (Gifts) crossing month budget shows month-over note
      final giftsCrossesMonth = resolveAddSpendHint(
        amount: 12420,
        monthSpends: octSpends,
        monthBudget: todayFixture.budgetForMonth('2026-10'),
        month: '2026-10',
        selectedCategory: 'Gifts',
      );
      expect(giftsCrossesMonth!.text, 'This takes October ₹840 over budget.');

      // Unbudgeted category (Gifts) at ₹6,500 under month budget shows big-spend pause
      final giftsBigPause = resolveAddSpendHint(
        amount: 6500,
        monthSpends: octSpends,
        monthBudget: todayFixture.budgetForMonth('2026-10'),
        month: '2026-10',
        selectedCategory: 'Gifts',
      );
      expect(
        giftsBigPause!.text,
        'That’s 4 days of budget. Worth it? Then go ahead.',
      );

      // Nothing shows when no budget is set
      expect(
        resolveAddSpendHint(
          amount: 25000,
          monthSpends: octSpends,
          monthBudget: _makeBudget(total: null),
          month: '2026-10',
          selectedCategory: 'Groceries',
        ),
        isNull,
      );
    });

    test('(6c) Repeated title finds latest spend and formats "Last time ₹842"', () {
      final fixture = V3SpendFixtures.today();
      final hint = computeLastTimeHint(
        title: '  namdhari’s ',
        expenses: fixture.expenses,
      );
      expect(hint, isNotNull);
      expect(hint!.amount, 842);
      expect(hint.text, 'Last time ₹842');

      // Multiple "Auto" spends across October -> picks latest one (18 Oct, ₹164)
      final autoHint = computeLastTimeHint(
        title: 'auto',
        expenses: fixture.expenses,
      );
      expect(autoHint, isNotNull);
      expect(autoHint!.previousSpend.id, 's31');
      expect(autoHint.text, 'Last time ₹164');

      // Paise formatting
      final paiseHint = computeLastTimeHint(
        title: 'Third Wave',
        expenses: <LocalExpense>[
          _makeExpense(
            id: 'tw1',
            title: 'Third   Wave',
            amount: 385.50,
            date: DateTime(2026, 10, 20),
          ),
        ],
      );
      expect(paiseHint!.text, 'Last time ₹385.50');
    });

    test('(6d) Same-spend detection matches case/space/apostrophe-insensitively today only', () {
      final fixture = V3SpendFixtures.today(); // now = 21 Oct 2026
      // s37 on 21 Oct: "Diwali gifts for Amma, Appa", ₹2,491 by Ancy
      final dup = detectSameSpend(
        title: '  diwali   gifts for amma, appa ',
        amount: 2491,
        expenses: fixture.expenses,
        now: fixture.now,
      );
      expect(dup, isNotNull);
      expect(dup!.id, 's37');
      expect(
        hasSameSpendToday(
          title: 'DIWALI GIFTS FOR AMMA,APPA',
          amount: 2491.0,
          expenses: fixture.expenses,
          now: fixture.now,
        ),
        isTrue,
      );

      // Different amount today -> null
      expect(
        detectSameSpend(
          title: 'Diwali gifts for Amma, Appa',
          amount: 2490,
          expenses: fixture.expenses,
          now: fixture.now,
        ),
        isNull,
      );

      // Same title & amount from an earlier day (Vegetables ₹400 on 10 Oct) -> null today
      expect(
        detectSameSpend(
          title: 'vegetables',
          amount: 400,
          expenses: fixture.expenses,
          now: fixture.now,
        ),
        isNull,
      );

      // Edits never trigger same-spend guard on themselves
      expect(
        detectSameSpend(
          title: 'Diwali gifts for Amma, Appa',
          amount: 2491,
          expenses: fixture.expenses,
          now: fixture.now,
          editingExpenseId: 's37',
        ),
        isNull,
      );

      // Deleted spends and transfers never match
      final extra = <LocalExpense>[
        _makeExpense(
          id: 'tr_today',
          title: 'Rent split',
          amount: 5000,
          date: fixture.now,
          isTransfer: true,
        ),
      ];
      expect(
        detectSameSpend(
          title: 'Rent split',
          amount: 5000,
          expenses: extra,
          now: fixture.now,
        ),
        isNull,
      );
      expect(
        detectSameSpend(
          title: 'Diwali gifts for Amma, Appa',
          amount: 2491,
          expenses: fixture.expenses,
          now: fixture.now,
          deletedIds: const <String>{'s37'},
        ),
        isNull,
      );
    });

    test('Money left is absent from lib/v3/spends/ (deferred to Income Phase 3)', () {
      final dir = Directory('lib/v3/spends');
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = entity
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        expect(
          lines.contains('moneyLeft'),
          isFalse,
          reason: '${entity.path} must not implement Money left in Phase 2.',
        );
      }
    });
  });

  group('7. Five canonical state fixtures & Riverpod providers', () {
    test('all five canonical states mount cleanly via Riverpod overrides', () async {
      final states = V3SpendFixtures.allFiveStates();
      expect(
        states.map((f) => f.scenario).toList(),
        <V3SpendScenario>[
          V3SpendScenario.today,
          V3SpendScenario.dayOne,
          V3SpendScenario.missedPayment,
          V3SpendScenario.overBudget,
          V3SpendScenario.monthEnd,
        ],
      );

      // 1. Today
      final cToday = ProviderContainer(overrides: states[0].providerOverrides());
      addTearDown(cToday.dispose);
      expect(cToday.read(v3EffectiveSpendMonthProvider), '2026-10');
      expect(cToday.read(v3ActiveMonthSpendTotalsProvider).spent, 38420);
      expect(cToday.read(v3ActiveWhoSpentProvider).viewer.sharePercent, 56);
      expect(cToday.read(v3ActiveCategorySpendRowsProvider).length, 8);
      expect(cToday.read(v3ActiveBiggestSpendsProvider).topThreeSharePercent, 43);
      expect(cToday.read(v3ActiveDailySpendSeriesProvider).days.length, 31);
      expect(cToday.read(v3ActiveDaySpendGroupsProvider).first.isToday, isTrue);
      expect(cToday.read(v3RepeatableSpendsProvider), isNotEmpty);

      // Pending-delete override hides Goa stay (s12 = ₹9,200) immediately
      final cTodayDeleted = ProviderContainer(
        overrides: states[0].providerOverrides(
          pendingDeleteExpenseIds: const <String>{'s12'},
        ),
      );
      addTearDown(cTodayDeleted.dispose);
      expect(cTodayDeleted.read(v3ActiveMonthSpendTotalsProvider).spent, 29220);

      // 2. Day one
      final cDayOne =
          ProviderContainer(overrides: states[1].providerOverrides());
      addTearDown(cDayOne.dispose);
      final d1 = cDayOne.read(v3ActiveMonthSpendSnapshotProvider);
      expect(d1.month, '2026-06');
      expect(d1.totals.spent, 0);
      expect(d1.totals.hasBudget, isFalse);
      expect(d1.categories, isEmpty);
      expect(d1.biggest.topThree, isEmpty);
      expect(d1.dailySeries.days.length, 30);

      // 3. Missed a payment (EMI ₹25,201 excluded from day-to-day spends)
      final cMissed =
          ProviderContainer(overrides: states[2].providerOverrides());
      addTearDown(cMissed.dispose);
      final missed = cMissed.read(v3ActiveMonthSpendTotalsProvider);
      expect(missed.spent, 47961);
      expect(missed.spendCount, 50);
      expect(missed.isOverBudget, isFalse);
      expect(missed.runsOutDate, DateTime(2026, 10, 27));
      expect(missed.keepTo, 407); // floor(2039 / 5)

      // 4. Over budget
      final cOver = ProviderContainer(overrides: states[3].providerOverrides());
      addTearDown(cOver.dispose);
      final over = cOver.read(v3ActiveMonthSpendTotalsProvider);
      expect(over.spent, 52340);
      expect(over.isOverBudget, isTrue);
      expect(over.overBy, 2340);
      expect(over.ranOutDate, DateTime(2026, 10, 27));

      // 5. Month end (1 Nov carries forward ₹50,000; switching to 2026-09 shows Budget held)
      final cMonthEnd =
          ProviderContainer(overrides: states[4].providerOverrides());
      addTearDown(cMonthEnd.dispose);
      final nov = cMonthEnd.read(v3ActiveMonthSpendTotalsProvider);
      expect(nov.month, '2026-11');
      expect(nov.spent, 0);
      expect(nov.budget, 50000);
      expect(nov.keepTo, 1724); // floor(50000 / 29)

      cMonthEnd.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-09');
      final sep = cMonthEnd.read(v3ActiveMonthSpendTotalsProvider);
      expect(sep.month, '2026-09');
      expect(sep.spent, 46180);
      expect(sep.isBudgetHeld, isTrue);
      // Current month provider stays pinned to November even while viewing September
      expect(cMonthEnd.read(v3CurrentMonthSpendTotalsProvider).month, '2026-11');

      cMonthEnd.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      expect(cMonthEnd.read(v3EffectiveSpendMonthProvider), '2026-11');
    });

    test('integrates live with Drift AppDatabase + V3.2a BudgetMonthsController and pending deletes', () async {
      final db = AppDatabase(NativeDatabase.memory());

      const homeId = 'home_live';
      final keyStore = _InMemoryKeyStore();
      await keyStore.saveKey(homeId, Uint8List.fromList(List<int>.filled(32, 7)));
      final crypto = SodiumCryptoService();
      final localStore = LocalStateStoreImpl(db);
      final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
      final engine = SyncEngineImpl(
        eventStore: eventStore,
        localStateStore: localStore,
        encryptionService: crypto,
        keyStore: keyStore,
        supabaseClient: null,
        getCurrentUserId: () => 'user_saba',
        getActiveHomeId: () => homeId,
      );

      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our home',
              createdAt: DateTime(2026, 9, 1),
              createdBy: 'user_saba',
              currency: const Value<String>('INR'),
            ),
          );
      await db.into(db.localExpenses).insert(
            LocalExpensesCompanion.insert(
              id: 'sep_exp',
              homeId: homeId,
              title: 'Goa stay',
              amount: 42000,
              paidBy: 'user_saba',
              expenseDate: DateTime(2026, 9, 14, 12, 0),
              category: const Value<String?>('Travel'),
              createdAt: DateTime(2026, 9, 14, 12, 0),
            ),
          );
      await db.into(db.localExpenses).insert(
            LocalExpensesCompanion.insert(
              id: 'oct_exp_1',
              homeId: homeId,
              title: 'Dinner',
              amount: 4500,
              paidBy: 'user_saba',
              expenseDate: DateTime(2026, 10, 10, 20, 0),
              category: const Value<String?>('Eating out'),
              createdAt: DateTime(2026, 10, 10, 20, 0),
            ),
          );

      final fixedNow = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock.fixed(fixedNow), () async {
        final container = ProviderContainer(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            homeKeyStoreProvider.overrideWithValue(keyStore),
            sodiumCryptoServiceProvider.overrideWithValue(crypto),
            localStateStoreProvider.overrideWithValue(localStore),
            eventStoreProvider.overrideWithValue(eventStore),
            syncEngineProvider.overrideWithValue(engine),
            activeHomeIdProvider.overrideWith(() => _ActiveHomeStub(homeId)),
            authProvider.overrideWith(
              () => _AuthStub(
                const CoveUser(
                  id: 'user_saba',
                  email: 'saba@cove.local',
                  displayName: 'Saba',
                ),
              ),
            ),
            v3ShellProvider.overrideWith(() => _ShellFlagStub(true)),
            homeClockNowProvider.overrideWithValue(fixedNow),
          ],
        );
        addTearDown(() async {
          container.dispose();
          engine.stop();
          await db.close();
        });

        container.listen(activeHomeProvider, (_, _) {});
        container.listen(activeHomeExpensesProvider, (_, _) {});
        container.listen(activeHomeBudgetMonthsProvider, (_, _) {});
        await pumpEventQueue();

        // Set September budget to ₹50,000, then edit October to ₹60,000 with Eating out ₹4,000
        await container.read(budgetMonthsControllerProvider).setMonthBudget(
              month: '2026-09',
              total: 50000,
              nowOverride: DateTime(2026, 9, 1, 9, 0),
            );
        await container.read(budgetMonthsControllerProvider).setMonthBudget(
              month: '2026-10',
              total: 60000,
              categories: const <String, double>{'Eating out': 4000},
              nowOverride: fixedNow,
            );
        await pumpEventQueue();

        // Past month September keeps its ₹50,000 budget (left = 8,000, budget held)
        final sepTotals = container.read(v3MonthSpendTotalsProvider('2026-09'));
        expect(sepTotals.budget, 50000);
        expect(sepTotals.spent, 42000);
        expect(sepTotals.left, 8000);
        expect(sepTotals.isBudgetHeld, isTrue);

        // October uses ₹60,000 and flags Eating out ₹500 over ₹4,000
        final octTotals = container.read(v3ActiveMonthSpendTotalsProvider);
        expect(octTotals.budget, 60000);
        expect(octTotals.spent, 4500);
        final octCats = container.read(v3ActiveCategorySpendRowsProvider);
        expect(octCats.single.isOverBudget, isTrue);
        expect(octCats.single.overAmount, 500);
      });
    });
  });

  group('8. V3.2g Categories ordering, Bills foot block & Category detail maths', () {
    test('computeCategorySpendRows orders canonical 8 first (by total desc) and unmapped categories after (by count desc)', () {
      final now = DateTime(2026, 10, 21, 18, 30);
      final expenses = <LocalExpense>[
        _makeExpense(
          id: 'u1',
          title: 'Mall',
          amount: 15000,
          category: 'Shopping',
          date: now,
        ),
        _makeExpense(
          id: 'u2',
          title: 'Sneakers',
          amount: 5000,
          category: 'Shopping',
          date: now,
        ),
        _makeExpense(
          id: 'u3',
          title: 'Cinema',
          amount: 1000,
          category: 'Entertainment',
          date: now,
        ),
        _makeExpense(
          id: 'c1',
          title: 'Milk',
          amount: 2000,
          category: 'Groceries',
          date: now,
        ),
        _makeExpense(
          id: 'c2',
          title: 'Petrol',
          amount: 3000,
          category: 'Fuel',
          date: now,
        ),
      ];

      final rows = computeCategorySpendRows(
        monthSpends: expenses,
        monthBudget: _makeBudget(
          categories: const <String, double>{'Groceries': 5000},
        ),
      );

      // Canonical v3 categories come first (Fuel ₹3,000 > Groceries ₹2,000),
      // followed by categories outside the 8 ordered by spend count desc
      // (Shopping 2 spends, Entertainment 1 spend) — even though Shopping's
      // rupee total (₹20,000) exceeds Fuel's.
      expect(
        rows.map((r) => r.label).toList(),
        <String>['Fuel', 'Groceries', 'Shopping', 'Entertainment'],
      );
      expect(rows.fold<int>(0, (s, r) => s + r.sharePercent), 100);
      expect(rows[0].hasBudget, isFalse);
      expect(rows[1].hasBudget, isTrue);
      expect(rows[1].left, 3000);
    });

    test('computeSpendsBillsFootData matches Today (21/22, ₹3,600 Car insurance Tomorrow), Over budget (All paid), Day one (null), and historical months', () {
      final today = V3SpendFixtures.today();
      final todayBills = computeSpendsBillsFootData(
        subscriptions: today.subscriptions,
        month: '2026-10',
        now: today.now,
      );
      expect(todayBills, isNotNull);
      expect(todayBills!.monthlyTotal, 145907);
      expect(todayBills.hasMonthProgress, isTrue);
      expect(todayBills.paidCount, 21);
      expect(todayBills.totalScheduledCount, 22);
      expect(todayBills.toGoAmount, 3600);
      expect(todayBills.isAllPaid, isFalse);
      expect(todayBills.nextBill, isNotNull);
      expect(todayBills.nextBill!.subscription.name, 'Car insurance');
      expect(todayBills.nextBill!.dueLabel, 'Tomorrow');
      expect(todayBills.nextBill!.isUrgentDue, isTrue);
      expect(todayBills.nextBill!.kindLabel, 'Insurance');
      expect(todayBills.nextBill!.subscription.amount, 3600);

      // Over budget (30 Oct): all 22 scheduled October bills paid
      final over = V3SpendFixtures.overBudget();
      final overBills = computeSpendsBillsFootData(
        subscriptions: over.subscriptions,
        month: '2026-10',
        now: over.now,
      );
      expect(overBills, isNotNull);
      expect(overBills!.monthlyTotal, 145907);
      expect(overBills.hasMonthProgress, isTrue);
      expect(overBills.paidCount, 22);
      expect(overBills.totalScheduledCount, 22);
      expect(overBills.toGoAmount, 0);
      expect(overBills.isAllPaid, isTrue);
      expect(overBills.nextBill, isNull);

      // Day one: zero subscriptions -> null
      final dayOne = V3SpendFixtures.dayOne();
      expect(
        computeSpendsBillsFootData(
          subscriptions: dayOne.subscriptions,
          month: dayOne.activeMonth,
          now: dayOne.now,
        ),
        isNull,
      );

      // Historical month (2026-09 viewed on 21 Oct): hides rolling progress/nextBill
      final sepBills = computeSpendsBillsFootData(
        subscriptions: today.subscriptions,
        month: '2026-09',
        now: today.now,
      );
      expect(sepBills, isNotNull);
      expect(sepBills!.monthlyTotal, 145907);
      expect(sepBills.hasMonthProgress, isFalse);
      expect(sepBills.nextBill, isNull);

      // Annual bill divides by 12 rounded half-up, blank category yields null kindLabel
      final annualOnly = computeSpendsBillsFootData(
        subscriptions: <LocalSubscription>[
          today.subscriptions.first.copyWith(
            id: 'ann_1',
            name: 'Domain renewal',
            amount: 1200,
            billingCycle: 'yearly',
            nextBillingDate: DateTime(2026, 10, 21),
            category: const Value<String?>('   '),
          ),
        ],
        month: '2026-10',
        now: today.now,
      );
      expect(annualOnly, isNotNull);
      expect(annualOnly!.monthlyTotal, 100);
      expect(annualOnly.nextBill!.dueLabel, 'Today');
      expect(annualOnly.nextBill!.isUrgentDue, isTrue);
      expect(annualOnly.nextBill!.kindLabel, isNull);
    });

    test('computeCategoryDetailData computes Eating out (over budget + vs Sep), Groceries (within budget), and Travel (no budget)', () {
      final today = V3SpendFixtures.today();
      final octBudget = today.budgetForMonth('2026-10');

      final eatingOut = computeCategoryDetailData(
        categoryLabel: 'Eating out',
        month: '2026-10',
        allExpenses: today.expenses,
        monthBudget: octBudget,
        now: today.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
        viewerProfileName: 'Saba',
      );
      expect(eatingOut.label, 'Eating out');
      expect(eatingOut.spendCount, 9);
      expect(eatingOut.total, 4350);
      expect(eatingOut.budget, 4000);
      expect(eatingOut.isOverBudget, isTrue);
      expect(eatingOut.overAmount, 350);
      expect(eatingOut.daysRemaining, 10);
      expect(eatingOut.vsPreviousMonthDelta, 1230);
      expect(eatingOut.vsPreviousHeadline, '₹1,230 more than September');
      expect(
        eatingOut.vsPreviousSubline,
        'Raise the budget, or keep the rest of October light.',
      );
      expect(eatingOut.personGroups.length, 2);
      expect(eatingOut.personGroups[0].label, 'You');
      expect(eatingOut.personGroups[0].spendCount, 4);
      expect(eatingOut.personGroups[0].total, 1830);
      expect(eatingOut.personGroups[0].spends.first.title, 'Toit');
      expect(eatingOut.personGroups[1].label, 'Ancy');
      expect(eatingOut.personGroups[1].spendCount, 5);
      expect(eatingOut.personGroups[1].total, 2520);
      expect(eatingOut.personGroups[1].spends.first.title, 'Momos');

      final groceries = computeCategoryDetailData(
        categoryLabel: 'Groceries',
        month: '2026-10',
        allExpenses: today.expenses,
        monthBudget: octBudget,
        now: today.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
        viewerProfileName: 'Saba',
      );
      expect(groceries.spendCount, 10);
      expect(groceries.total, 8630);
      expect(groceries.budget, 12000);
      expect(groceries.left, 3370);
      expect(groceries.isOverBudget, isFalse);
      expect(groceries.vsPreviousHeadline, '₹2,770 less than September');
      expect(groceries.vsPreviousSubline, 'You’re on a lighter month here.');

      final travel = computeCategoryDetailData(
        categoryLabel: 'Travel',
        month: '2026-10',
        allExpenses: today.expenses,
        monthBudget: octBudget,
        now: today.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
        viewerProfileName: 'Saba',
      );
      expect(travel.spendCount, 1);
      expect(travel.total, 9200);
      expect(travel.hasBudget, isFalse);
      expect(travel.budget, isNull);
    });
  });
}
