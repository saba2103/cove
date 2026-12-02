import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthNotifier extends AuthNotifier {
  final CoveUser? _user;
  _TestAuthNotifier(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _TestActiveHomeNotifier extends ActiveHomeNotifier {
  final String? _homeId;
  _TestActiveHomeNotifier(this._homeId);

  @override
  String? build() => _homeId;
}

LocalExpense _testSpend({
  required String id,
  required DateTime date,
  required String category,
  required double amount,
  String homeId = V3SavingsFixture.homeId,
}) {
  return LocalExpense(
    id: id,
    homeId: homeId,
    title: category,
    amount: amount,
    currency: 'INR',
    paidBy: V3SavingsFixture.viewerUserId,
    splitRatio: 0.5,
    expenseDate: date,
    category: category,
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: date,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ===========================================================================
  // 1. PUT IN, USED, WORTH NOW, GROWN — PER KIND & IN TOTAL (`V3.6b` item 1)
  // ===========================================================================
  group('V3.6b item 1: put in, used, worth now, grown, portfolio order & active kinds', () {
    test('reproduces Portfolio frame 486-23678 & Mutual funds frame 486-24978 on Wed 21 Oct 2026', () {
      final fixture = V3SavingsFixtures.household(); // Wed 21 Oct 2026
      final summary = computePortfolioSummary(
        kindRows: fixture.kindRows,
        entries: fixture.entries,
        values: fixture.values,
        sips: fixture.resolvedSips,
        now: fixture.now,
      );

      // "9 kinds · worth now"
      expect(summary.activeKindCount, 9);
      expect(summary.kindsWorthHeaderLabel, '9 kinds · worth now');
      expect(summary.latestTypedDateKey, '2026-10-01');
      expect(summary.valuesFromLabel, 'Values from 1 Oct');
      expect(summary.isValuesStale, isFalse);

      // Total put in = ₹6,01,000 ("₹6.01L"), used = ₹0
      expect(summary.grossPutInPaise, 60100000);
      expect(summary.usedPaise, 0);
      expect(summary.putInPaise, 60100000);
      expect(summary.formattedPutInShort, '₹6.01L');

      // Portfolio order: strictly by worth descending (largest first)
      final keysInOrder = summary.holdings.map((h) => h.kindKey).toList();
      expect(keysInOrder, <String>[
        'mutual_funds', // ₹2,42,500
        'indian_stocks', // ₹1,10,000
        'ppf', // ₹74,693.03 (rate 7.1% compounded 11 months)
        'fixed_deposit', // ₹58,900.59 (rate 7.0% compounded from each entry)
        'nps', // ₹56,000
        'international_stocks', // ₹45,000
        'gold', // ₹40,000
        'silver', // ₹12,000
        'crypto', // ₹8,000
      ]);

      // Verify each kind's put-in, worth, and growth label from frame 486-23678:
      final byKey = <String, V3HoldingByKind>{
        for (final h in summary.holdings) h.kindKey: h,
      };

      final mf = byKey['mutual_funds']!;
      expect(mf.netPutInPaise, 22000000);
      expect(mf.worthNowPaise, 24250000);
      expect(mf.grownPaise, 2250000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: mf.grownPaise,
          putInPaise: mf.netPutInPaise,
        ),
        '+₹22,500 · +10%',
      );
      expect(
        formatHoldingGrowthLine(
          grownPaise: mf.grownPaise,
          putInPaise: mf.netPutInPaise,
          includeVerb: true,
        ),
        '+₹22,500 · +10% grew', // 486-24978
      );

      final ind = byKey['indian_stocks']!;
      expect(ind.netPutInPaise, 10000000);
      expect(ind.worthNowPaise, 11000000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: ind.grownPaise,
          putInPaise: ind.netPutInPaise,
        ),
        '+₹10,000 · +10%',
      );

      // PPF: ₹70,000 on 2025-11-15 @ 7.1% p.a. -> 11 completed months on 2026-10-21:
      // 70000 * (1 + 0.071 / 12)^11 = ₹74,693.03 (`7469303` paise)
      final ppf = byKey['ppf']!;
      expect(ppf.netPutInPaise, 7000000);
      expect(ppf.worthNowPaise, 7469303);
      expect(ppf.latestTypedValue, isNull);

      // Fixed deposit: ₹27,000 (11 mo) + ₹20,000 (1 mo) + ₹10,000 (0 mo) @ 7.0% p.a.:
      // = 28783.93 + 20116.67 + 10000 = ₹58,900.59 (`5890059` paise)
      final fd = byKey['fixed_deposit']!;
      expect(fd.netPutInPaise, 5700000);
      expect(fd.worthNowPaise, 5890059);
      expect(fd.latestTypedValue, isNull);
      expect(summary.worthNowPaise, 64709362); // ₹6,47,093.62 exact rate-compounded total

      final nps = byKey['nps']!;
      expect(nps.netPutInPaise, 5000000);
      expect(nps.worthNowPaise, 5600000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: nps.grownPaise,
          putInPaise: nps.netPutInPaise,
        ),
        '+₹6,000 · +12%',
      );

      final intl = byKey['international_stocks']!;
      expect(intl.netPutInPaise, 4800000);
      expect(intl.worthNowPaise, 4500000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: intl.grownPaise,
          putInPaise: intl.netPutInPaise,
        ),
        '−₹3,000 · −6%',
      );

      final gold = byKey['gold']!;
      expect(gold.netPutInPaise, 3400000);
      expect(gold.worthNowPaise, 4000000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: gold.grownPaise,
          putInPaise: gold.netPutInPaise,
        ),
        '+₹6,000 · +18%',
      );

      final silver = byKey['silver']!;
      expect(silver.netPutInPaise, 1000000);
      expect(silver.worthNowPaise, 1200000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: silver.grownPaise,
          putInPaise: silver.netPutInPaise,
        ),
        '+₹2,000 · +20%',
      );

      final crypto = byKey['crypto']!;
      expect(crypto.netPutInPaise, 1200000);
      expect(crypto.worthNowPaise, 800000);
      expect(
        formatHoldingGrowthLine(
          grownPaise: crypto.grownPaise,
          putInPaise: crypto.netPutInPaise,
        ),
        '−₹4,000 · −33%',
      );

      // Update values live preview on Mutual funds (`486:25491`):
      // Put in ₹2,20,000, typed ₹2,51,000 -> "+₹31,000 · +14%"
      final mfPreview = computeTypedValuePreview(
        putInPaise: mf.netPutInPaise,
        typedWorthPaise: 25100000,
      );
      expect(mfPreview.chipLabel, '+₹31,000 · +14%');
      expect(mfPreview.calmNegativeLine, isNull);
    });

    test('reproduces frame 486-24091 exact +₹47.5K · 7.9% and frame 486-25090 ₹6,63,500 worth when entries arrive after typed date', () {
      final todayFix = V3SavingsFixtures.household();
      // Add explicit 1 Oct snapshots of ₹75,000 (PPF) and ₹50,000 (FD before 2 Oct ₹10K)
      // to verify how the frame's ₹6,48,500 (21 Oct) and ₹6,63,500 (26 Oct) arise:
      final oct1Utc = DateTime.utc(2026, 10, 1, 8, 0);
      final valuesWithStaticRates = <LocalSavingValue>[
        ...todayFix.values,
        LocalSavingValue(
          id: 'val_ppf_oct1',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'ppf',
          worth: 75000,
          asOn: '2026-10-01',
          createdAt: oct1Utc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
        LocalSavingValue(
          id: 'val_fd_oct1',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'fixed_deposit',
          worth: 50000, // + ₹10,000 on 2 Oct = ₹60,000!
          asOn: '2026-10-01',
          createdAt: oct1Utc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      ];

      final oct21 = computePortfolioSummary(
        kindRows: todayFix.kindRows,
        entries: todayFix.entries,
        values: valuesWithStaticRates,
        sips: todayFix.resolvedSips,
        now: DateTime(2026, 10, 21),
      );
      expect(oct21.worthNowPaise, 64850000); // ₹6,48,500
      expect(oct21.formattedWorthHero, '₹6,48,500');
      expect(oct21.putInPaise, 60100000); // ₹6,01,000
      expect(oct21.grownPaise, 4750000); // +₹47,500
      expect(oct21.formattedGrownCardStat, '+₹47.5K · 7.9%');

      // On Mon 26 Oct (`486:25090`), ₹15,000 auto-debit SIP landed on 25 Oct
      // (strictly after `2026-10-01`), raising put-in to ₹6,16,000 and worth to ₹6,63,500!
      final missedFix = V3SavingsFixtures.missedPayment();
      final oct26 = computePortfolioSummary(
        kindRows: missedFix.kindRows,
        entries: missedFix.entries,
        values: <LocalSavingValue>[
          ...missedFix.values,
          valuesWithStaticRates[7],
          valuesWithStaticRates[8],
        ],
        sips: missedFix.resolvedSips,
        now: DateTime(2026, 10, 26),
      );
      expect(oct26.putInPaise, 61600000); // ₹6,16,000
      expect(oct26.worthNowPaise, 66350000); // ₹6,63,500
      expect(oct26.grownPaise, 4750000); // +₹47,500
      expect(oct26.formattedGrownVerbLine, '+₹47,500 · +8% grew');
    });

    test('reproduces Bring in frame 486-26022 negative growth (−₹35,000 · −11% down, for now) and untyped fallback to put in', () {
      final bi = V3SavingsFixtures.broughtInOnly();
      final summary = computePortfolioSummary(
        kindRows: bi.kindRows,
        entries: bi.entries,
        values: bi.values,
        sips: bi.resolvedSips,
        now: bi.now,
      );

      expect(summary.activeKindCount, 4);
      expect(summary.kindsWorthHeaderLabel, '4 kinds · worth now');
      expect(summary.putInPaise, 32000000); // ₹3,20,000
      expect(summary.worthNowPaise, 28500000); // ₹2,85,000
      expect(summary.grownPaise, -3500000); // −₹35,000
      expect(summary.isNegativeGrowth, isTrue);
      expect(summary.formattedGrownVerbLine, '−₹35,000 · −11% down, for now');
      expect(
        summary.negativeGrowthCalmLine,
        'Down for now. That’s normal for markets.',
      );

      // Order by worth: Mutual funds (₹1,04,000), Indian stocks (₹92,000), Gold (₹61,000), Crypto (₹28,000)
      expect(
        summary.holdings.map((h) => h.kindKey).toList(),
        <String>['mutual_funds', 'indian_stocks', 'gold', 'crypto'],
      );
      expect(
        formatHoldingGrowthLine(
          grownPaise: summary.holdings[0].grownPaise,
          putInPaise: summary.holdings[0].netPutInPaise,
        ),
        '−₹16,000 · −13%',
      );
      expect(
        formatHoldingGrowthLine(
          grownPaise: summary.holdings[1].grownPaise,
          putInPaise: summary.holdings[1].netPutInPaise,
        ),
        '−₹8,000 · −8%',
      );
      expect(
        formatHoldingGrowthLine(
          grownPaise: summary.holdings[2].grownPaise,
          putInPaise: summary.holdings[2].netPutInPaise,
        ),
        '+₹5,000 · +9%',
      );
      expect(
        formatHoldingGrowthLine(
          grownPaise: summary.holdings[3].grownPaise,
          putInPaise: summary.holdings[3].netPutInPaise,
        ),
        '−₹16,000 · −36%',
      );

      // No typed value falls back to put in (`worthFallsBackToPutIn == true`):
      final untyped = computePortfolioSummary(
        kindRows: const <LocalSavingKind>[],
        entries: <LocalSavingEntry>[bi.entries.first], // ₹1,20,000 mutual_funds
        values: const <LocalSavingValue>[],
        sips: const <ResolvedSavingSip>[],
        now: DateTime(2026, 10, 21),
      );
      expect(untyped.holdings.single.worthNowPaise, 12000000);
      expect(untyped.holdings.single.worthFallsBackToPutIn, isTrue);
      expect(untyped.grownPaise, 0);

      // Marking a kind's entire money as `'used'` reduces putIn, worthNow, and activeKindCount:
      final usedAll = computePortfolioSummary(
        kindRows: const <LocalSavingKind>[],
        entries: <LocalSavingEntry>[
          bi.entries.first,
          LocalSavingEntry(
            id: 'used_1',
            homeId: V3SavingsFixture.homeId,
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            amount: -120000,
            onDate: '2026-10-21',
            source: SavingEntrySource.used.wireValue,
            putInBy: SavingPutInBy.both.wireValue,
            createdAt: DateTime.utc(2026, 10, 21, 12),
            createdBy: V3SavingsFixture.viewerUserId,
          ),
        ],
        values: const <LocalSavingValue>[],
        sips: const <ResolvedSavingSip>[],
        now: DateTime(2026, 10, 21),
      );
      expect(usedAll.putInPaise, 0);
      expect(usedAll.worthNowPaise, 0);
      expect(usedAll.activeKindCount, 0);
      expect(usedAll.kindsWorthHeaderLabel, '0 kinds · worth now');
    });
  });

  // ===========================================================================
  // 2. SAVED FROM PAY (`V3.6b` item 2)
  // ===========================================================================
  group('V3.6b item 2: saved from pay, 0/10/20% bar, and no regular pay', () {
    test('reproduces ₹19,000 (4% of ₹5,10,000 pay, 10% = ₹51K) and omits one-time savings', () {
      final fixture = V3SavingsFixtures.household();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      final oct = container.read(v3SavedFromPayForMonthProvider('2026-10'));
      // Note: October has a ₹10,000 one-time FD on 2 Oct, which MUST NOT count!
      expect(oct.savedPaise, 1900000); // ₹15,000 + ₹4,000 = ₹19,000
      expect(oct.regularPayPaise, 51000000); // ₹5,10,000
      expect(oct.tenPercentOfPayPaise, 5100000); // ₹51,000
      expect(oct.shareOfPayPct, 4);
      expect(oct.line, '4% of pay. 10% would be ₹51K a month.');
      expect(oct.yourPayLine, '4% of your pay. 10% would be ₹51K a month.');
      expect(oct.showBar, isTrue);
      expect(oct.bar!.marks, const <int>[0, 10, 20]);
      expect(oct.bar!.fillFraction, closeTo(0.20, 1e-6)); // 4 / 20
      expect(oct.bar!.targetMarkFraction, closeTo(0.50, 1e-6)); // 10 / 20

      // At >= 10% of pay (`₹60,000` on `₹5,10,000` = `12%`):
      final habitGrows = computeSavedFromPay(
        month: '2026-10',
        regularPay: 510000,
        sips: fixture.resolvedSips,
        payments: fixture.payments,
        entries: fixture.entries,
        extraAllocatedPerMonth: 41000,
      );
      expect(habitGrows.shareOfPayPct, 12);
      expect(habitGrows.line, '12% of pay. That’s the habit that grows.');
    });

    test('with no regular pay, returns "no pay set" and leaves the bar out', () {
      final fixture = V3SavingsFixtures.household();
      final noPay = computeSavedFromPay(
        month: '2026-10',
        regularPay: 0,
        sips: fixture.resolvedSips,
        payments: fixture.payments,
        entries: fixture.entries,
      );
      expect(noPay.isNoPaySet, isTrue);
      expect(noPay.hasRegularPay, isFalse);
      expect(noPay.showBar, isFalse);
      expect(noPay.bar, isNull);
      expect(noPay.shareOfPayPct, isNull);
      expect(noPay.line, 'no pay set');
      expect(noPay.savedPaise, 1900000); // SIP hero amount still available
    });
  });

  // ===========================================================================
  // 3. PROJECTION (`V3.6b` item 3)
  // ===========================================================================
  group('V3.6b item 3: 8% monthly compounding projection & started-SIPs rule', () {
    test('w0 = ₹6,48,500, sip = ₹19,000, m = 50 reproduces ₹20.3L by Dec ’30, and sip counts only SIPs that have started', () {
      final endRupees = projectCompoundWorthRupees(
        w0: 648500,
        monthlySip: 19000,
        months: 50,
      );
      expect(endRupees, closeTo(2027151.96, 1.0));
      expect('₹${formatCoveAmount(endRupees, compact: true)}', '₹20.3L');

      final fixture = V3SavingsFixtures.household(); // Wed 21 Oct 2026
      // Household has 3 active SIPs (₹15K started Dec '25, ₹4K started May '26,
      // and ₹10K Goa trip starting 25 Nov '26). Only the two started SIPs count!
      final startedSipPaise = computeStartedMonthlySipPaise(
        sips: fixture.resolvedSips,
        now: fixture.now,
      );
      expect(startedSipPaise, 1900000); // ₹19,000, NOT ₹29,000!

      final proj = computeSavingsProjection(
        kindRows: fixture.kindRows,
        entries: fixture.entries,
        values: fixture.values,
        sips: fixture.resolvedSips,
        now: fixture.now,
        w0OverridePaise: 64850000,
      );
      expect(proj.startMonthKey, '2025-11');
      expect(proj.startShortLabel, 'Nov ’25');
      expect(proj.startAsciiLabel, "Nov '25");
      expect(proj.todayMonthKey, '2026-10');
      expect(proj.horizonMonthKey, '2030-12');
      expect(proj.monthsAhead, 50);
      expect(proj.pastPoints, hasLength(12)); // Nov '25 .. Oct '26
      expect(proj.futurePoints, hasLength(50)); // Nov '26 .. Dec '30
      expect(proj.allPoints, hasLength(62));
      expect(proj.todayIndex, 11);
      expect(proj.allPoints[proj.todayIndex].isToday, isTrue);
      expect(proj.endShortAmount, '₹20.3L');
      expect(proj.endFigureLabel, '₹20.3L by Dec ’30');
      expect(proj.endFigureAsciiLabel, "₹20.3L by Dec '30");

      // Once 25 Nov 2026 arrives, Goa's ₹10,000 SIP has started -> ₹29,000/mo!
      final startedOnNov25 = computeStartedMonthlySipPaise(
        sips: fixture.resolvedSips,
        now: DateTime(2026, 11, 25),
      );
      expect(startedOnNov25, 2900000);
    });
  });

  // ===========================================================================
  // 4 & 5. GOALS, STRIP, CATCH-UP, NEW-GOAL HELPER & REACHED (`V3.6b` items 4 & 5)
  // ===========================================================================
  group('V3.6b items 4 & 5: goals on track, missed/skipped, catch-up, strip, new-goal helper, no date & reached', () {
    test('reproduces Goal on track (486-24469) and Goals tab statuses (486-24091) on Wed 21 Oct 2026', () {
      final fixture = V3SavingsFixtures.household();
      final goals = computeAllGoalsMaths(
        goals: fixture.goals,
        entries: fixture.entries,
        sips: fixture.resolvedSips,
        payments: fixture.payments,
        now: fixture.now,
      );
      final byId = <String, V3GoalMaths>{for (final g in goals) g.id: g};

      // 1. Emergency fund (`486:24091`): 60%, ₹1.8L of ₹3L, "By May 2027"
      final ef = byId[V3SavingsFixture.emergencyGoalId]!;
      expect(ef.percentThere, 60);
      expect(ef.putInPaise, 18000000);
      expect(ef.leftToPutInPaise, 12000000);
      expect(ef.everyMonthPaise, 1500000);
      expect(ef.monthsLeft, 8);
      expect(ef.doneByMonthKey, '2027-05');
      expect(ef.cardStatusLabel, 'By May 2027');
      expect(ef.ringCardStatusLabel, 'Done by May 2027');
      expect(ef.behindCount, 0);

      // 2. Amma & Appa’s gift (`486:24469`): 69%, ₹27,500 of ₹40,000, left ₹12,500,
      //    "4 more months", ₹4,000 every month, "5 of 9 in", "Put in ₹5,000 a month and it’s done by Dec."
      final gift = byId[V3SavingsFixture.giftGoalId]!;
      expect(gift.percentThere, 69);
      expect(gift.progressHeaderRightLabel, '69% THERE');
      expect(gift.putInPaise, 2750000);
      expect(gift.leftToPutInPaise, 1250000);
      expect(gift.everyMonthPaise, 400000);
      expect(gift.monthsLeft, 4);
      expect(gift.monthsLeftLabel, '4 more months');
      expect(gift.doneByMonthKey, '2027-01');
      expect(gift.cardStatusLabel, 'By Jan 2027');
      expect(gift.behindCount, 0);

      final strip = gift.monthStrip!;
      expect(strip.countLabel, '5 of 9 in');
      expect(strip.putInCount, 5);
      expect(strip.totalCount, 9);
      expect(
        strip.circles.map((c) => c.shortUpperLabel).toList(),
        <String>['MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC', 'JAN'],
      );
      expect(
        strip.circles.map((c) => c.state).toList(),
        <GoalMonthCircleState>[
          GoalMonthCircleState.putIn,
          GoalMonthCircleState.putIn,
          GoalMonthCircleState.putIn,
          GoalMonthCircleState.putIn,
          GoalMonthCircleState.putIn,
          GoalMonthCircleState.now,
          GoalMonthCircleState.ahead,
          GoalMonthCircleState.ahead,
          GoalMonthCircleState.ahead,
        ],
      );
      expect(strip.soonerSuggestion!.monthlyAmountPaise, 500000); // ₹5,000
      expect(
        strip.soonerSuggestion!.line,
        'Put in ₹5,000 a month and it’s done by Dec.',
      );
      expect(
        strip.soonerSuggestion!.asciiLine,
        "Put in ₹5,000 a month and it's done by Dec.",
      );

      // 3. Goa trip (`486:24091`): 0%, ₹0 of ₹50,000, "Starts 25 Nov"
      final goa = byId[V3SavingsFixture.goaGoalId]!;
      expect(goa.percentThere, 0);
      expect(goa.putInPaise, 0);
      expect(goa.everyMonthPaise, 1000000);
      expect(goa.startsLabel, 'Starts 25 Nov');
      expect(goa.cardStatusLabel, 'Starts 25 Nov');
    });

    test('reproduces Goal missed a month (486-24632), skipped month, catch-up ("Put in ₹8,000 in November to catch up. Done by Jan again."), and catching up back to Jan', () {
      final missedFix = V3SavingsFixtures.missedPayment(); // Mon 26 Oct 2026
      final giftGoal = missedFix.goals.firstWhere(
        (g) => g.id == V3SavingsFixture.giftGoalId,
      );

      final missed = computeGoalMaths(
        goal: giftGoal,
        entries: missedFix.entries,
        sips: missedFix.resolvedSips,
        payments: missedFix.payments,
        now: missedFix.now,
      );

      expect(missed.behindCount, 1);
      expect(missed.behindLabel, '1 behind');
      expect(missed.doneByMonthKey, '2027-02');
      expect(missed.doneByLabel, 'Done by Feb 2027');
      expect(missed.cardStatusLabel, '1 behind · Done by Feb 2027');
      expect(missed.monthsLeft, 5);
      expect(missed.monthsLeftLabel, '5 more months');

      final strip = missed.monthStrip!;
      expect(strip.countLabel, '5 of 10 in');
      expect(
        strip.circles.map((c) => c.state).toList(),
        <GoalMonthCircleState>[
          GoalMonthCircleState.putIn, // MAY
          GoalMonthCircleState.putIn, // JUN
          GoalMonthCircleState.putIn, // JUL
          GoalMonthCircleState.putIn, // AUG
          GoalMonthCircleState.putIn, // SEP
          GoalMonthCircleState.missed, // OCT (dashed)
          GoalMonthCircleState.now, // NOV (black ring)
          GoalMonthCircleState.ahead, // DEC
          GoalMonthCircleState.ahead, // JAN
          GoalMonthCircleState.ahead, // FEB
        ],
      );
      expect(missed.catchUp, isNotNull);
      expect(missed.catchUp!.amountPaise, 800000); // ₹8,000
      expect(
        missed.catchUp!.line,
        'Put in ₹8,000 in November to catch up. Done by Jan again.',
      );
      expect(
        strip.footerLine,
        'Put in ₹8,000 in November to catch up. Done by Jan again.',
      );

      // Explicit skipped record on Sun 25 Oct also marks "1 behind · Done by Feb 2027":
      final skippedFix = V3SavingsFixtures.household();
      final skippedPayments = <LocalCommitmentPayment>[
        ...skippedFix.payments,
        LocalCommitmentPayment(
          id: 'cp_skip_oct',
          subscriptionId: V3SavingsFixture.giftSipId,
          dueOn: '2026-10-25',
          state: CommitmentPaymentState.skipped.wireValue,
          paidOn: null,
          amount: null,
          source: CommitmentPaymentSource.exact.wireValue,
          markedBy: V3SavingsFixture.partnerUserId,
          markedAt: DateTime.utc(2026, 10, 25, 10),
        ),
      ];
      final skipped = computeGoalMaths(
        goal: giftGoal,
        entries: skippedFix.entries,
        sips: skippedFix.resolvedSips,
        payments: skippedPayments,
        now: DateTime(2026, 10, 25),
      );
      expect(skipped.behindCount, 1);
      expect(skipped.doneByMonthKey, '2027-02');
      expect(skipped.monthStrip!.circles[5].isSkipped, isTrue);

      // Catching up with ₹8,000 on 25 Nov restores `behindCount == 0` and `doneBy == Jan 2027`:
      final caughtUpEntries = <LocalSavingEntry>[
        ...skippedFix.entries,
        LocalSavingEntry(
          id: 'se_catchup_nov',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'gold',
          heldWith: '',
          amount: 8000,
          onDate: '2026-11-25',
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.giftSipId,
          dueOn: '2026-11-25',
          goalRef: V3SavingsFixture.giftGoalId,
          putInBy: SavingPutInBy.ancy.wireValue,
          createdAt: DateTime.utc(2026, 11, 25, 10),
          createdBy: V3SavingsFixture.partnerUserId,
        ),
      ];
      final caughtUp = computeGoalMaths(
        goal: giftGoal,
        entries: caughtUpEntries,
        sips: skippedFix.resolvedSips,
        payments: skippedPayments,
        now: DateTime(2026, 11, 26),
      );
      expect(caughtUp.behindCount, 0);
      expect(caughtUp.doneByMonthKey, '2027-01');
      expect(caughtUp.doneByLabel, 'Done by Jan 2027');
    });

    test('reproduces New-goal helper (486-25831), Goal with no date, and Goal reached (486-24808)', () {
      // 1. New goal helper (`486:25831`): ₹3,00,000 by Dec 2027, Both, on 21 Oct 2026
      final helper = computeNewGoalHelper(
        targetAmount: 300000,
        targetMonth: '2027-12',
        putInBy: SavingPutInBy.both,
        now: DateTime(2026, 10, 21),
      );
      expect(helper.hasTargetDate, isTrue);
      expect(helper.months, 14);
      expect(helper.everyMonthPaise, 2142900); // ₹21,429
      expect(helper.eachPaise, 1071500); // ₹10,715
      expect(helper.subline, '14 months, from November. Done by Dec 2027.');
      expect(
        helper.summaryLine,
        'Put in every month ₹21,429, each ₹10,715, 14 months, from November. Done by Dec 2027.',
      );

      // 2. Goal with no date and no SIP:
      final noDateHelper = computeNewGoalHelper(
        targetAmount: 100000,
        targetMonth: null,
        putInBy: SavingPutInBy.you,
        now: DateTime(2026, 10, 21),
      );
      expect(noDateHelper.hasTargetDate, isFalse);
      expect(
        noDateHelper.subline,
        'No date? Leave it, and Cove just counts what goes in.',
      );

      final noDateGoal = LocalSavingGoal(
        id: 'goal_nodate',
        homeId: V3SavingsFixture.homeId,
        name: 'Rainy day pot',
        targetAmount: 80000,
        targetMonth: null,
        putInBy: SavingPutInBy.both.wireValue,
        isEmergencyFund: false,
        startedOn: '2026-10-01',
        createdAt: DateTime.utc(2026, 10, 1),
        createdBy: V3SavingsFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      final noDateMaths = computeGoalMaths(
        goal: noDateGoal,
        entries: const <LocalSavingEntry>[],
        sips: const <ResolvedSavingSip>[],
        payments: const <LocalCommitmentPayment>[],
        now: DateTime(2026, 10, 21),
      );
      expect(noDateMaths.hasNoDate, isTrue);
      expect(noDateMaths.cardStatusLabel, 'No date');
      expect(noDateMaths.monthStrip, isNull);
      expect(noDateMaths.monthsLeft, isNull);

      // 3. Goal reached (`486:24808` & `486:26221` on Mon 25 Jan 2027):
      final reachedFix = V3SavingsFixtures.oneGoalReached();
      // Clear stored `reachedOn` on a copy to prove `computeGoalMaths` derives
      // the exact date `'2027-01-25'` purely from the entries!
      final rawGoal = reachedFix.goals
          .firstWhere((g) => g.id == V3SavingsFixture.giftGoalId)
          .copyWith(reachedOn: const Value<String?>(null));
      final reached = computeGoalMaths(
        goal: rawGoal,
        entries: reachedFix.entries,
        sips: reachedFix.resolvedSips,
        payments: reachedFix.payments,
        now: reachedFix.now,
      );
      expect(reached.isReached, isTrue);
      expect(reached.putInPaise, 4000000);
      expect(reached.leftToPutInPaise, 0);
      expect(reached.percentThere, 100);
      expect(reached.progressHeaderRightLabel, 'GOAL REACHED');
      expect(reached.reachedOnDateKey, '2027-01-25');
      expect(reached.reachedOnFormatted, '25 Jan 2027');
      expect(reached.whoPutIn.youPaise, 750000); // ₹7,500
      expect(reached.whoPutIn.ancyPaise, 3250000); // ₹32,500
      expect(reached.whoPutIn.youSharePct, 19);
      expect(reached.whoPutIn.ancySharePct, 81);
      expect(reached.monthStrip!.countLabel, '9 of 9 in');
      expect(
        reached.monthStrip!.footerLine,
        'Every month in. January needed just ₹500.',
      );
    });
  });

  // ===========================================================================
  // 6. EMERGENCY FUND (`V3.6b` item 6)
  // ===========================================================================
  group('V3.6b item 6: emergency fund essentials, Groceries 3-month avg, coverage & tap-only raise', () {
    test('reproduces ₹2,97,217 essentials, ₹8.92L Sized for you, "covers 3 weeks", and 3-month Groceries average fallback', () {
      final fixture = V3SavingsFixtures.household();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      final ess = container.read(v3MonthlyEssentialsProvider);
      expect(ess.billsPerMonthPaise, 14590700); // ₹1,45,907
      expect(ess.emisPerMonthPaise, 13931000); // ₹1,39,310
      expect(ess.groceriesPerMonthPaise, 1200000); // ₹12,000 budget
      expect(ess.groceriesSource, GroceriesEssentialSource.budget);
      expect(ess.totalPerMonthPaise, 29721700); // ₹2,97,217

      final ef = container.read(v3EmergencyFundSummaryProvider)!;
      expect(ef.sizedForYouPaise, 89165100); // ₹8,91,651 -> ₹8.92L
      expect(ef.savedPaise, 18000000); // ₹1.8L
      expect(ef.coverageLabel, 'covers 3 weeks');
      expect(ef.shouldSuggestRaise, isTrue);
      expect(
        ef.explanationLine,
        'Three months of rent, bills, EMIs and groceries is ₹8.92L for you two. '
        'Your ₹3L goal covers about one.',
      );
      expect(ef.raiseButtonLabel, 'Raise the goal to ₹8.92L');
      expect(ef.celebrationRaiseButtonLabel, 'Raise it to ₹8.92L');
      expect(ef.keepButtonLabel, 'Keep ₹3L');

      // Coverage under 2 months -> weeks; from 2 months -> months:
      expect(
        formatEmergencyCoverageLabel(
          savedPaise: 45000000, // ~1.51 months (< 2 months -> weeks)
          essentialsPerMonthPaise: 29721700,
        ),
        'covers 6 weeks',
      );
      expect(
        formatEmergencyCoverageLabel(
          savedPaise: 74304250, // 2.5 months (>= 2 months -> months)
          essentialsPerMonthPaise: 29721700,
        ),
        'covers 2.5 months',
      );
      expect(
        formatEmergencyCoverageLabel(
          savedPaise: 89165100, // 3.0 months
          essentialsPerMonthPaise: 29721700,
        ),
        'covers 3 months',
      );

      // When NO Groceries category budget is set, uses 3-month average of
      // Groceries spends across Jul (₹11,200), Aug (₹11,900), Sep (₹11,400) = ₹11,500:
      final noCatBudget = MonthBudget(
        month: '2026-10',
        source: BudgetMonthSource.exactMonth,
        sourceMonth: '2026-10',
        total: 50000,
        categories: const <String, double>{},
      );
      final avgEss = computeMonthlyEssentials(
        billsPerMonth: 145907,
        emisPerMonth: 139310,
        monthBudget: noCatBudget,
        allDayToDaySpends: <LocalExpense>[
          _testSpend(
            id: 'jul_g',
            date: DateTime(2026, 7, 10),
            category: 'Groceries',
            amount: 11200,
          ),
          _testSpend(
            id: 'aug_g',
            date: DateTime(2026, 8, 12),
            category: 'Groceries',
            amount: 11900,
          ),
          _testSpend(
            id: 'sep_g',
            date: DateTime(2026, 9, 14),
            category: 'Groceries',
            amount: 11400,
          ),
          // Non-groceries spend ignored:
          _testSpend(
            id: 'sep_e',
            date: DateTime(2026, 9, 18),
            category: 'Eating out',
            amount: 3000,
          ),
        ],
        now: DateTime(2026, 10, 21),
      );
      expect(avgEss.groceriesSource, GroceriesEssentialSource.threeMonthAverage);
      expect(avgEss.groceriesPerMonthPaise, 1150000); // ₹11,500
      expect(avgEss.totalPerMonthPaise, 29671700); // 145907 + 139310 + 11500
    });

    test('"Raise the goal to" changes the goal amount ONLY when tapped (writes through V3.6a with Undo)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: 'user_saba',
            ),
          );
      final crypto = SodiumCryptoService();
      final keyStore = HomeKeyStore();
      await keyStore.saveKey('home_1', crypto.generateHomeKey());
      final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
      final stateStore = LocalStateStoreImpl(db);
      final engine = SyncEngineImpl(
        eventStore: eventStore,
        localStateStore: stateStore,
        encryptionService: crypto,
        keyStore: keyStore,
        getCurrentUserId: () => 'user_saba',
        getActiveHomeId: () => 'home_1',
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeKeyStoreProvider.overrideWithValue(keyStore),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
          eventStoreProvider.overrideWithValue(eventStore),
          localStateStoreProvider.overrideWithValue(stateStore),
          syncEngineProvider.overrideWithValue(engine),
          activeHomeIdProvider.overrideWith(
            () => _TestActiveHomeNotifier('home_1'),
          ),
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const CoveUser(id: 'user_saba', email: 's@cove.app'),
            ),
          ),
          homeClockNowProvider.overrideWithValue(DateTime(2026, 10, 21)),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);
      await repo.addGoal(
        id: 'g_ef',
        name: 'Emergency fund',
        targetAmount: 300000,
        targetMonth: '2027-05',
        isEmergencyFund: true,
        alreadySavedAmount: 300000,
        nowOverride: DateTime.utc(2026, 10, 1, 9),
      );
      await repo.closeGoal(
        id: 'g_ef',
        reachedOn: '2026-10-01',
        closeGoalNow: false,
        nowOverride: DateTime.utc(2026, 10, 1, 9, 5),
      );

      final goalsBefore = await db.getSavingGoals('home_1');
      final entries = await db.getSavingEntries('home_1');

      // 1. Computing the Emergency fund summary does NOT mutate the database:
      final summary = computeEmergencyFundSummary(
        goals: goalsBefore,
        entries: entries,
        essentials: const V3MonthlyEssentials(
          billsPerMonthPaise: 14590700,
          emisPerMonthPaise: 13931000,
          groceriesPerMonthPaise: 1200000,
          groceriesSource: GroceriesEssentialSource.budget,
          totalPerMonthPaise: 29721700,
        ),
        now: DateTime(2026, 10, 21),
      )!;
      expect(summary.shouldSuggestRaise, isTrue);
      expect((await db.getSavingGoalById('g_ef'))!.targetAmount, 300000.0);
      expect((await db.getSavingGoalById('g_ef'))!.reachedOn, '2026-10-01');

      // 2. Tapping "Raise the goal to" writes through V3.6a (`raiseEmergencyFundGoal`),
      //    updating targetAmount to ₹8,91,651 and clearing `reachedOn`:
      final mut = await repo.raiseEmergencyFundGoal(
        goalId: 'g_ef',
        newTargetAmount: summary.sizedForYou,
        nowOverride: DateTime.utc(2026, 10, 21, 10),
      );
      final raisedGoal = (await db.getSavingGoalById('g_ef'))!;
      expect(raisedGoal.targetAmount, 891651.0);
      expect(raisedGoal.reachedOn, isNull);

      // 3. Undo restores ₹3,00,000 and `reachedOn`:
      await mut.undo();
      final undoneGoal = (await db.getSavingGoalById('g_ef'))!;
      expect(undoneGoal.targetAmount, 300000.0);
      expect(undoneGoal.reachedOn, '2026-10-01');
    });
  });

  // ===========================================================================
  // 7. WHO PUT IT IN (`V3.6b` item 7)
  // ===========================================================================
  group('V3.6b item 7: who put it in (Both splits evenly, per goal & all of Savings)', () {
    test('splits Both evenly and preserves exact household net total when a shared goal is marked used', () {
      final todayFix = V3SavingsFixtures.household();
      final whoToday = computeWhoPutInForSavings(
        entries: todayFix.entries,
        now: todayFix.now,
      );
      expect(whoToday.youPaise, 33200000); // ₹3,32,000
      expect(whoToday.ancyPaise, 26900000); // ₹2,69,000
      expect(whoToday.youSharePct, 55);
      expect(whoToday.ancySharePct, 45);

      // On Mon 26 Oct (`486:25090`), ₹15,000 Both SIP adds ₹7,500 each:
      final missedFix = V3SavingsFixtures.missedPayment();
      final whoOct26 = computeWhoPutInForSavings(
        entries: missedFix.entries,
        now: missedFix.now,
      );
      expect(whoOct26.youPaise, 33950000); // ₹3,39,500
      expect(whoOct26.ancyPaise, 27650000); // ₹2,76,500
      expect(whoOct26.youSharePct, 55);
      expect(whoOct26.ancySharePct, 45);

      // Reached goal `Amma & Appa’s gift` (`486:24808`): You ₹7,500 (19%), Ancy ₹32,500 (81%)
      final reachedFix = V3SavingsFixtures.oneGoalReached();
      final whoGift = computeWhoPutInForGoal(
        goalId: V3SavingsFixture.giftGoalId,
        entries: reachedFix.entries,
        now: reachedFix.now,
      );
      expect(whoGift.youPaise, 750000);
      expect(whoGift.ancyPaise, 3250000);
      expect(whoGift.youSharePct, 19);
      expect(whoGift.ancySharePct, 81);

      // Marking `Amma & Appa’s gift` used (−₹40,000) deducts ₹7,500 from You and
      // ₹32,500 from Ancy across all of Savings so `you + ancy == netPutIn`:
      final entriesAfterUsed = <LocalSavingEntry>[
        ...reachedFix.entries,
        LocalSavingEntry(
          id: 'used_gift',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'gold',
          heldWith: '',
          amount: -40000,
          onDate: '2027-01-25',
          source: SavingEntrySource.used.wireValue,
          goalRef: V3SavingsFixture.giftGoalId,
          putInBy: SavingPutInBy.ancy.wireValue,
          createdAt: DateTime.utc(2027, 1, 25, 12),
          createdBy: V3SavingsFixture.partnerUserId,
        ),
      ];
      final beforeUsedAll = computeWhoPutInForSavings(
        entries: reachedFix.entries,
        now: reachedFix.now,
      );
      final afterUsedAll = computeWhoPutInForSavings(
        entries: entriesAfterUsed,
        now: reachedFix.now,
      );
      expect(beforeUsedAll.youPaise - afterUsedAll.youPaise, 750000);
      expect(beforeUsedAll.ancyPaise - afterUsedAll.ancyPaise, 3250000);
      expect(
        beforeUsedAll.totalPaise - afterUsedAll.totalPaise,
        4000000,
      );
    });
  });

  // ===========================================================================
  // 8. COMING UP, MATURING SAVINGS & HISTORY (`V3.6b` item 8)
  // ===========================================================================
  group('V3.6b item 8: Coming up, maturing one-time savings & History newest first', () {
    test('reproduces Coming up & History on 21 Oct (486-24091), 26 Oct (486-25090), and Mutual funds (486-24978)', () {
      // 1. 21 Oct (`486:24091`):
      final todayFix = V3SavingsFixtures.household();
      final upOct21 = computeComingUpSummary(
        sips: todayFix.resolvedSips,
        payments: todayFix.payments,
        entries: todayFix.entries,
        goals: todayFix.goals,
        kindRows: todayFix.kindRows,
        now: todayFix.now,
      );
      expect(upOct21.isNextMonthCardMode, isFalse);
      expect(upOct21.displayItems, hasLength(3));
      expect(upOct21.displayItems[0].formattedDate, 'Sun 25 Oct');
      expect(upOct21.displayItems[0].action, SavingComingUpAction.tick);
      expect(
        upOct21.displayItems[0].savingsRowTitle,
        '₹4,000 for Amma & Appa’s gift',
      );
      expect(upOct21.displayItems[1].formattedDate, 'Sun 25 Oct');
      expect(upOct21.displayItems[1].action, SavingComingUpAction.auto);
      expect(
        upOct21.displayItems[1].savingsRowTitle,
        '₹15,000 for Emergency fund',
      );
      expect(upOct21.displayItems[2].formattedDate, 'Wed 25 Nov');
      expect(upOct21.displayItems[2].isFirstInstalment, isTrue);
      expect(upOct21.nextMonthSummaryLabel, 'Wed 25 Nov · ₹29,000');

      // Mutual funds Coming up (`486:24978`): 2 SIPs, second says "first one"
      final mfUp = computeComingUpSummary(
        sips: todayFix.resolvedSips,
        payments: todayFix.payments,
        entries: todayFix.entries,
        goals: todayFix.goals,
        kindRows: todayFix.kindRows,
        now: todayFix.now,
        kindKeyFilter: 'mutual_funds',
      );
      expect(mfUp.displayItems, hasLength(2));
      expect(
        mfUp.displayItems[0].kindPageSubtitle,
        'Sun 25 Oct · Emergency fund · Auto',
      );
      expect(
        mfUp.displayItems[1].kindPageSubtitle,
        'Wed 25 Nov · Goa trip · first one',
      );

      // Mutual funds History (`486:24978`): Sep ₹15,000, Aug ₹15,000, Jul ₹35,000
      final mfHistory = computeSavingHistoryByMonth(
        entries: todayFix.entries,
        goals: todayFix.goals,
        kindRows: todayFix.kindRows,
        sips: todayFix.resolvedSips,
        now: todayFix.now,
        kindKeyFilter: 'mutual_funds',
      );
      expect(mfHistory[0].monthUpperName, 'SEPTEMBER');
      expect(mfHistory[0].putInTotalPaise, 1500000);
      expect(mfHistory[1].monthUpperName, 'AUGUST');
      expect(mfHistory[1].putInTotalPaise, 1500000);
      expect(mfHistory[2].monthUpperName, 'JULY');
      expect(mfHistory[2].putInTotalPaise, 3500000); // 15K + 20K = ₹35,000

      // 2. 26 Oct (`486:25090`): Next-month card mode "Wed 25 Nov · ₹29,000" &
      //    October History = ₹25,000 (`15,000 + 10,000`), September = ₹39,000!
      final missedFix = V3SavingsFixtures.missedPayment();
      final upOct26 = computeComingUpSummary(
        sips: missedFix.resolvedSips,
        payments: missedFix.payments,
        entries: missedFix.entries,
        goals: missedFix.goals,
        kindRows: missedFix.kindRows,
        now: missedFix.now,
      );
      expect(upOct26.isNextMonthCardMode, isTrue);
      expect(upOct26.missedThisMonthItems, hasLength(1));
      expect(upOct26.nextMonthHeaderTotalLabel, 'Wed 25 Nov · ₹29,000');
      expect(upOct26.displayItems, hasLength(3));
      expect(upOct26.nextMonthTotalPaise, 2900000);

      final historyOct26 = computeSavingHistoryByMonth(
        entries: missedFix.entries,
        goals: missedFix.goals,
        kindRows: missedFix.kindRows,
        sips: missedFix.resolvedSips,
        now: missedFix.now,
      );
      expect(historyOct26[0].monthUpperName, 'OCTOBER');
      expect(historyOct26[0].putInTotalPaise, 2500000); // ₹25,000
      expect(historyOct26[0].formattedMonthTotal, '₹25,000');
      expect(historyOct26[0].items, hasLength(2));
      expect(historyOct26[0].items[0].amountPaise, 1500000); // 25 Oct SIP
      expect(historyOct26[0].items[1].amountPaise, 1000000); // 2 Oct FD

      expect(historyOct26[1].monthUpperName, 'SEPTEMBER');
      expect(historyOct26[1].putInTotalPaise, 3900000); // ₹39,000
      expect(historyOct26[1].formattedMonthTotal, '₹39,000');

      // 3. One-time savings maturing inside a month (`2027-09` & `2027-10`):
      final matSep27 = computeMaturingSavingsInMonth(
        month: '2027-09',
        entries: todayFix.entries,
        kindRows: todayFix.kindRows,
        goals: todayFix.goals,
      );
      expect(matSep27, hasLength(1));
      expect(matSep27.single.maturesOn, '2027-09-12');
      expect(matSep27.single.principalPaise, 2000000);
      expect(matSep27.single.goalName, 'Emergency fund');
      // 12 months @ 7.0% compounded monthly > ₹20,000 principal:
      expect(matSep27.single.maturityWorthPaise, greaterThan(2140000));
    });
  });

  // ===========================================================================
  // 9 & 11. MONEY-PAGE FIGURES & EDGE CASES (`V3.6b` items 9 & 11)
  // ===========================================================================
  group('V3.6b items 9 & 11: Money-page figures, 28/31-day months, year change, no SIPs, no goals, one-time only & empty home', () {
    test('Money-page figures: Saved ₹19,000, Where the pay goes 4% (₹1,55,783 No job yet), Saved so far ₹6,01,000 put in', () {
      final fixture = V3SavingsFixtures.household();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      final moneyFigs =
          container.read(v3MoneyPageSavingsFiguresForMonthProvider('2026-10'));
      expect(moneyFigs.hasData, isTrue);
      expect(moneyFigs.savedThisMonthPaise, 1900000); // ₹19,000
      expect(moneyFigs.wherePayGoesSavingsPaise, 1900000);
      expect(moneyFigs.wherePayGoesSharePct, 4);
      expect(moneyFigs.savedSoFarPutInPaise, 60100000); // ₹6,01,000 put in

      final snap = container.read(v3CurrentMonthSavingsProvider);
      expect(snap.hasData, isTrue);
      expect(snap.savedThisMonth, 19000.0);
      expect(snap.savedSoFar, 601000.0);

      // Verify Money overview split (`Left = ₹2,07,363` on `486:12083`) and
      // PayPlan (`No job yet = ₹1,55,783`, `30% of pay` on `486:12890` & `486:12632`):
      final split = container.read(v3MoneyOverviewSplitForMonthProvider('2026-10'));
      expect(split.hasSavedData, isTrue);
      expect(split.saved, 19000.0);
      expect(split.left, 207363.0);

      final plan = container.read(v3PayPlanForMonthProvider('2026-10'));
      expect(plan.hasSavingsData, isTrue);
      expect(plan.savings, 19000.0);
      expect(plan.savingsSharePercent, 4);
      expect(plan.noJobYet, 155783.0);
      expect(plan.noJobYetSharePercent, 30);
    });

    test('empty home returns "no data" cleanly across Money, Savings, Goals, Projection & Emergency fund', () {
      for (final empty in <V3SavingsFixture>[
        V3SavingsFixtures.none(),
        V3SavingsFixtures.dayOne(),
      ]) {
        final c = ProviderContainer(overrides: empty.providerOverrides());
        addTearDown(c.dispose);

        final moneyFigs =
            c.read(v3MoneyPageSavingsFiguresForMonthProvider(empty.activeMonth));
        expect(moneyFigs.isNoData, isTrue);
        expect(moneyFigs.toMoneySavingsSnapshot(), const MoneySavingsSnapshot.noData());
        expect(c.read(v3CurrentMonthSavingsProvider).isNoData, isTrue);

        final portfolio = c.read(v3PortfolioSummaryProvider);
        expect(portfolio.hasData, isFalse);
        expect(portfolio.putInPaise, 0);
        expect(portfolio.worthNowPaise, 0);
        expect(portfolio.grownPaise, 0);
        expect(portfolio.activeKindCount, 0);

        expect(c.read(v3ActiveGoalsMathsProvider), isEmpty);
        expect(c.read(v3EmergencyFundSummaryProvider), isNull);
        expect(c.read(v3SavingWhoPutInProvider), V3WhoPutInBreakdown.zero);
        expect(c.read(v3SavingHistoryGroupsProvider), isEmpty);
        expect(c.read(v3ComingUpSummaryProvider).displayItems, isEmpty);
      }
    });

    test('handles 28-day month (Feb 2026), 31-day month (Oct/Dec/Jan), year change (Dec 2026 -> Jan 2027), no SIPs, no goals, and only a one-time saving', () {
      // 1. 28-day month (`2026-02`) vs 31-day month (`2026-01`):
      //    - SIP due on day 31 clamps to `2026-02-28` in Feb and `2026-03-31` in Mar.
      //    - FD deposited `2026-01-31` compounds 0 months on `2026-02-15` and 1 full
      //      month on `2026-02-28` (end of 28-day Feb)!
      final sub31 = LocalSubscription(
        id: 'sip_31',
        homeId: V3SavingsFixture.homeId,
        name: 'Month-end SIP',
        amount: 6000,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 2, 28),
        category: 'SIP',
        isActive: true,
        isPrivate: false,
        dueDay: 31,
        markedHow: 'manual',
        whoPays: 'you',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      const plan31 = LocalSavingPlan(
        subscriptionId: 'sip_31',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        howItGoesIn: 'by_you',
        startsOn: '2026-01-31',
        fundName: 'Month-end SIP',
        whoPutsIn: 'you',
      );
      final sip31 = resolveSavingSip(subscription: sub31, plan: plan31)!;
      final fdJan31 = LocalSavingEntry(
        id: 'fd_jan31',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'fixed_deposit',
        heldWith: 'SBI',
        amount: 12000,
        onDate: '2026-01-31',
        source: SavingEntrySource.oneTime.wireValue,
        putInBy: SavingPutInBy.you.wireValue,
        maturesOn: '2026-02-28',
        createdAt: DateTime.utc(2026, 1, 31, 10),
        createdBy: V3SavingsFixture.viewerUserId,
      );

      expect(
        computeRateCompoundedWorthPaise(
          entries: <LocalSavingEntry>[fdJan31],
          ratePct: 12.0, // 1% per completed month
          asOfDateKey: '2026-02-15',
        ),
        1200000, // 0 completed months on 15 Feb
      );
      expect(
        computeRateCompoundedWorthPaise(
          entries: <LocalSavingEntry>[fdJan31],
          ratePct: 12.0,
          asOfDateKey: '2026-02-28',
        ),
        1212000, // 1 completed month on 28 Feb (`12000 * 1.01 = ₹12,120`)
      );

      final febUp = computeComingUpSummary(
        sips: <ResolvedSavingSip>[sip31],
        payments: const <LocalCommitmentPayment>[],
        entries: <LocalSavingEntry>[fdJan31],
        goals: const <LocalSavingGoal>[],
        now: DateTime(2026, 2, 20), // 28-day month
      );
      expect(febUp.thisMonthItems.single.dueOn, '2026-02-28');
      expect(febUp.nextMonthItems.single.dueOn, '2026-03-31'); // 31-day month
      expect(febUp.maturingThisMonth.single.maturesOn, '2026-02-28');

      // 2. Year change (`Dec 2026 -> Jan 2027`):
      final decUp = computeComingUpSummary(
        sips: <ResolvedSavingSip>[sip31],
        payments: const <LocalCommitmentPayment>[],
        entries: const <LocalSavingEntry>[],
        goals: const <LocalSavingGoal>[],
        now: DateTime(2026, 12, 20),
      );
      expect(decUp.thisMonthKey, '2026-12');
      expect(decUp.nextMonthKey, '2027-01');
      expect(decUp.thisMonthItems.single.dueOn, '2026-12-31');
      expect(decUp.nextMonthItems.single.dueOn, '2027-01-31');

      final projDec26 = computeSavingsProjection(
        kindRows: const <LocalSavingKind>[],
        entries: <LocalSavingEntry>[fdJan31],
        values: const <LocalSavingValue>[],
        sips: <ResolvedSavingSip>[sip31],
        now: DateTime(2026, 12, 20),
      );
      expect(projDec26.horizonMonthKey, '2030-12');
      expect(projDec26.monthsAhead, 48);

      final projJan27 = computeSavingsProjection(
        kindRows: const <LocalSavingKind>[],
        entries: <LocalSavingEntry>[fdJan31],
        values: const <LocalSavingValue>[],
        sips: <ResolvedSavingSip>[sip31],
        now: DateTime(2027, 1, 5),
      );
      expect(projJan27.horizonMonthKey, '2031-12');
      expect(projJan27.monthsAhead, 59);

      // History across year boundary (`2027-01` newest first before `2026-12`):
      final janEntry = LocalSavingEntry(
        id: 'ot_jan27',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'gold',
        heldWith: '',
        amount: 5000,
        onDate: '2027-01-04',
        source: SavingEntrySource.oneTime.wireValue,
        putInBy: SavingPutInBy.ancy.wireValue,
        createdAt: DateTime.utc(2027, 1, 4, 10),
        createdBy: V3SavingsFixture.partnerUserId,
      );
      final decEntry = LocalSavingEntry(
        id: 'ot_dec26',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'gold',
        heldWith: '',
        amount: 9000,
        onDate: '2026-12-19',
        source: SavingEntrySource.oneTime.wireValue,
        putInBy: SavingPutInBy.you.wireValue,
        createdAt: DateTime.utc(2026, 12, 19, 10),
        createdBy: V3SavingsFixture.viewerUserId,
      );
      final yearCrossHistory = computeSavingHistoryByMonth(
        entries: <LocalSavingEntry>[decEntry, janEntry],
        now: DateTime(2027, 1, 10),
      );
      expect(yearCrossHistory[0].monthKey, '2027-01');
      expect(yearCrossHistory[1].monthKey, '2026-12');
      expect(yearCrossHistory[1].headerWithOptionalYear(2027), 'DECEMBER 2026');

      // 3. No SIPs (`goalsOnly`) & No goals (`sipsOnly`):
      {
        final cGoalsOnly = ProviderContainer(
          overrides: V3SavingsFixtures.goalsOnly().providerOverrides(),
        );
        addTearDown(cGoalsOnly.dispose);
        expect(cGoalsOnly.read(v3CurrentMonthSavedFromPayProvider).savedPaise, 0);
        expect(cGoalsOnly.read(v3ComingUpSummaryProvider).displayItems, isEmpty);
        expect(cGoalsOnly.read(v3ActiveGoalsMathsProvider), hasLength(3));
      }
      {
        final cSipsOnly = ProviderContainer(
          overrides: V3SavingsFixtures.sipsOnly().providerOverrides(),
        );
        addTearDown(cSipsOnly.dispose);
        expect(cSipsOnly.read(v3ActiveGoalsMathsProvider), isEmpty);
        expect(cSipsOnly.read(v3EmergencyFundSummaryProvider), isNull);
        expect(
          cSipsOnly.read(v3CurrentMonthSavedFromPayProvider).savedPaise,
          1900000,
        );
      }

      // 4. Only a one-time saving (zero SIPs, zero goals):
      final oneTimeMoney = computeMoneyPageSavingsFigures(
        month: '2026-12',
        now: DateTime(2026, 12, 25),
        sips: const <ResolvedSavingSip>[],
        payments: const <LocalCommitmentPayment>[],
        goals: const <LocalSavingGoal>[],
        kindRows: const <LocalSavingKind>[],
        entries: <LocalSavingEntry>[decEntry],
        values: const <LocalSavingValue>[],
        regularPay: 510000,
      );
      expect(oneTimeMoney.hasData, isTrue);
      expect(oneTimeMoney.savedThisMonthPaise, 0); // one-time excluded from Saved from pay!
      expect(oneTimeMoney.savedSoFarPutInPaise, 900000); // ₹9,000 in Saved so far!
    });
  });
}
