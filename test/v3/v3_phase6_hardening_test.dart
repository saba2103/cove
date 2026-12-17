// V3.6j: Phase 6 hardening. Items 1 (five states plus a goal reached and a
// fund full), 2 (numbers agree, two phones end to end) and 7 (privacy and
// tone). Items 3 to 6 live in migration_test.dart, the a11y suites and
// test/performance.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'saving_sheet_harness.dart';

// -----------------------------------------------------------------------------
// Page helpers
// -----------------------------------------------------------------------------

Future<ProviderContainer> _pumpPage(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget page, {
  double height = 5000,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = Size(393, height)
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: f.providerOverrides(),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byWidget(page)));
}

/// Every visible run of text on screen, in tree order.
List<String> _screenTexts(WidgetTester tester) => find
    .byType(RichText)
    .evaluate()
    .map((e) => (e.widget as RichText).text.toPlainText().trim())
    .where((s) => s.isNotEmpty)
    .toList();

void _expectShown(List<String> texts, Iterable<String> expected, String why) {
  for (final s in expected) {
    expect(texts, contains(s), reason: '$why: "$s" not on screen');
  }
}

String _full(num v) => '₹${formatCoveAmount(v, compact: false)}';

const _bannedWords = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'going out',
];

void _expectCalmCopy(List<String> texts, String why) {
  final joined = texts.join('\n').toLowerCase();
  for (final w in _bannedWords) {
    expect(
      RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(joined),
      isFalse,
      reason: '$why shows "$w"',
    );
  }
  expect(joined.contains('—') || joined.contains('–'), isFalse,
      reason: '$why shows a long dash');
}

// -----------------------------------------------------------------------------
// Two-phone helpers (same shape as v3_savings_data_test.dart)
// -----------------------------------------------------------------------------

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

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);
  @override
  PartnerProfileState build() => _profile;
}

const _homeId = 'home_1';

Future<void> _seedHome(AppDatabase db) async {
  await db.into(db.localHomes).insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: _homeId,
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: 'user_saba',
        ),
      );
}

ProviderContainer _phone({
  required AppDatabase db,
  required HomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  required String userId,
  required String userName,
  required String partnerUserId,
  required String partnerName,
}) {
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _homeId,
  );
  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier(_homeId)),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(id: userId, email: '$userId@cove.app', displayName: userName),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(userId: partnerUserId, displayName: partnerName),
        ),
      ),
    ],
  );
}

/// Decrypts every outbox event of [from] and applies it on [to]. Replays are
/// harmless: applied events are recorded.
Future<int> _relay({
  required AppDatabase from,
  required LocalStateStoreImpl to,
  required SodiumCryptoService crypto,
  required Uint8List homeKey,
}) async {
  final outbox = await (from.select(from.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  for (final row in outbox) {
    final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
    final plain = jsonDecode(
      await crypto.decrypt(payload: enc, homeKey: homeKey),
    ) as Map<String, dynamic>;
    await to.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: plain,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
  return outbox.length;
}

/// The savings state of one phone, as comparable JSON.
Future<Map<String, Object?>> _savingsState(AppDatabase db) async {
  List<Map<String, dynamic>> sorted(Iterable<Map<String, dynamic>> rows) =>
      rows.toList()
        ..sort((a, b) => '${a['id'] ?? a['subscriptionId']}'
            .compareTo('${b['id'] ?? b['subscriptionId']}'));
  final subs = (await db.select(db.localSubscriptions).get())
      .where((s) => isSavingSipSubscription(s, homeCreatorId: 'user_saba'));
  final payments = <LocalCommitmentPayment>[];
  for (final s in subs) {
    payments.addAll(await db.getCommitmentPayments(s.id));
  }
  return <String, Object?>{
    'goals': sorted((await db.getSavingGoals(_homeId)).map((r) => r.toJson())),
    'plans': sorted(
      (await db.getSavingPlansForHome(_homeId)).map((r) => r.toJson()),
    ),
    'entries':
        sorted((await db.getSavingEntries(_homeId)).map((r) => r.toJson())),
    'values':
        sorted((await db.getSavingValues(_homeId)).map((r) => r.toJson())),
    'kinds': sorted((await db.getSavingKinds(_homeId)).map((r) => r.toJson())),
    'sips': sorted(subs.map((s) => <String, dynamic>{
          'id': s.id,
          'name': s.name,
          'amount': s.amount,
          'isActive': s.isActive,
          'closedAt': s.closedAt?.toIso8601String(),
        })),
    'payments': sorted(payments.map((p) => <String, dynamic>{
          'id': '${p.subscriptionId}|${p.dueOn}',
          'state': p.state,
          'amount': p.amount,
        })),
  };
}

Future<V3PortfolioSummary> _portfolio(AppDatabase db, DateTime now) async {
  final kinds = await db.getSavingKinds(_homeId);
  final entries = await db.getSavingEntries(_homeId);
  final values = await db.getSavingValues(_homeId);
  return computePortfolioSummary(
    kindRows: kinds,
    entries: entries,
    values: values,
    sips: const <ResolvedSavingSip>[],
    now: now,
  );
}

// -----------------------------------------------------------------------------
// Fixture variants
// -----------------------------------------------------------------------------

/// [base] with only the entries that belong to a goal, so every rupee put in
/// shows on exactly one goal card.
V3SavingsFixture _everyEntryOnAGoal(V3SavingsFixture base) => V3SavingsFixture(
      scenario: base.scenario,
      accountBase: base.accountBase,
      kindRows: base.kindRows,
      goals: base.goals,
      plans: base.plans,
      entries: base.entries.where((e) => e.goalRef != null).toList(),
      values: const <LocalSavingValue>[],
      subscriptions: base.subscriptions,
      payments: base.payments,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ===========================================================================
  // Item 1: the five states, a goal reached and a fund full
  // ===========================================================================
  group('Item 1: Savings in every state shows the right words and numbers', () {
    testWidgets('Today (Wed 21 Oct): saved from pay, worth now, fund, goals, '
        'coming up and history', (tester) async {
      final f = V3SavingsFixtures.today();
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final pay = c.read(v3CurrentMonthSavedFromPayProvider);
        final p = c.read(v3PortfolioSummaryProvider);
        final goals = c.read(v3ActiveGoalsMathsProvider);
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          'Savings',
          '${goals.length} goals',
          'SAVED FROM PAY · OCTOBER',
          _full(pay.savedAmount),
          '₹19,000',
          pay.yourPayLine,
          'WORTH NOW',
          'Values from 1 Oct',
          _full(p.worthNow.round()),
          'At this pace',
          p.formattedPutInShort,
          '₹6.01L',
          p.formattedGrownCardStat,
          'Sized for you',
          'covers 3 weeks',
          'Raise the goal to ₹8.92L',
          'Keep ₹3L',
          'Emergency fund',
          '₹1.8L of ₹3L',
          '60%',
          'By May 2027',
          'Amma & Appa’s gift',
          '₹27.5K of ₹40K',
          '69%',
          'By Jan 2027',
          'Goa trip',
          'Starts 25 Nov',
          'Coming up',
          '₹4,000 for Amma & Appa’s gift',
          'Sun 25 Oct · Gold · Put it in, then tick it',
          'History',
          'SEPTEMBER',
          '₹39,000',
        ], 'Today');
        expect(find.byKey(V3SavingsPage.missedCardKey), findsNothing);
        expect(find.byKey(V3SavingsPage.celebrationCardKey), findsNothing);
        _expectCalmCopy(texts, 'Today');
      });
    });

    testWidgets('Day one (Mon 1 Jun): start here, three steps, no numbers',
        (tester) async {
      final f = V3SavingsFixtures.dayOne();
      await withClock(Clock.fixed(f.now), () async {
        await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          'Savings',
          'Watch it grow',
          'Bring in what you have, then the SIPs that keep it going.',
          'START HERE',
          'Bring in what you have',
          'Mutual funds, FDs, gold. Totals are enough.',
          'THEN',
          '2',
          'Start a SIP',
          'Cove marks it saved each month.',
          '3',
          'Set a goal',
          'A trip, a gift, a safety net.',
        ], 'Day one');
        expect(texts.where((t) => t.contains('₹')), isEmpty,
            reason: 'Day one shows no amounts');
        expect(find.byKey(V3SavingsPage.worthCardKey), findsNothing);
        _expectCalmCopy(texts, 'Day one');
      });
    });

    testWidgets('Missed a payment (Mon 26 Oct): the missed-saving card on top, '
        'saved together, who put it in, next month', (tester) async {
      final f = V3SavingsFixtures.missedPayment();
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final p = c.read(v3PortfolioSummaryProvider);
        final who = c.read(v3SavingWhoPutInProvider);
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          'Missed ₹4,000 for Amma & Appa’s gift',
          'Due Sun 25 Oct. Put it in now, or skip this month.',
          'Put it in',
          'Skip this month',
          'SAVED TOGETHER',
          'NOW',
          _full(p.worthNow.round()),
          'INVESTED',
          _full(p.putIn),
          '₹6,16,000',
          'WHO PUT IT IN',
          'You',
          '${who.youSharePct}%',
          _full(who.youPaise / 100),
          'Ancy',
          '${who.ancySharePct}%',
          _full(who.ancyPaise / 100),
          '1 behind · Done by Feb 2027',
          'Wed 25 Nov · ₹29,000',
          'OCTOBER',
          '₹25,000',
        ], 'Missed a payment');
        expect(who.youSharePct + who.ancySharePct, 100);
        // The card is calm: no red "overdue", the words say what happened.
        final missedTexts = find
            .descendant(
              of: find.byKey(V3SavingsPage.missedCardKey),
              matching: find.byType(RichText),
            )
            .evaluate()
            .map((e) => (e.widget as RichText).text.toPlainText())
            .toList();
        expect(missedTexts.join(' '), contains('Missed'));
        _expectCalmCopy(texts, 'Missed a payment');
      });
    });

    testWidgets('Over budget (Fri 30 Oct): savings carry on; October SIPs in',
        (tester) async {
      final f = V3SavingsFixtures.overBudget();
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final p = c.read(v3PortfolioSummaryProvider);
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          'SAVED FROM PAY · OCTOBER',
          '₹19,000',
          _full(p.worthNow.round()),
          p.formattedPutInShort,
          '₹1.95L of ₹3L',
          '65%',
          '₹31.5K of ₹40K',
          '79%',
          'Wed 25 Nov · ₹29,000',
          'OCTOBER',
          '₹29,000',
          '25 Oct · SIP · Gold · Ancy',
        ], 'Over budget');
        expect(find.byKey(V3SavingsPage.missedCardKey), findsNothing);
        _expectCalmCopy(texts, 'Over budget');
      });
    });

    testWidgets('Month end (Sun 1 Nov): November, all three SIPs ahead',
        (tester) async {
      final f = V3SavingsFixtures.monthEnd();
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final pay = c.read(v3CurrentMonthSavedFromPayProvider);
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          'SAVED FROM PAY · NOVEMBER',
          _full(pay.savedAmount),
          pay.yourPayLine,
          '₹15,000 for Emergency fund',
          '₹10,000 for Goa trip',
          '₹4,000 for Amma & Appa’s gift',
          'Wed 25 Nov · Gold · Put it in, then tick it',
          'Auto',
        ], 'Month end');
        expect(find.byKey(V3SavingsPage.missedCardKey), findsNothing);
        _expectCalmCopy(texts, 'Month end');
      });
    });

    testWidgets('A goal reached (Mon 25 Jan 2027): the quiet card on top, '
        'the goal at 100%', (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await withClock(Clock.fixed(f.now), () async {
        await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        final texts = _screenTexts(tester);
        _expectShown(texts, [
          // V3.16e: the quiet card (692:33158).
          'Close it, or keep putting in for a bigger one.',
          'Close goal',
          'Raise the goal',
          'Amma & Appa’s gift',
          '₹40K of ₹40K',
          '100%',
          'Goal reached',
          'SAVED FROM PAY · JANUARY',
        ], 'Goal reached');
        expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsOneWidget);
        _expectCalmCopy(texts, 'Goal reached');
      });
    });

    testWidgets('A fund full (Tue 25 May 2027): the fund at 100% on Savings, '
        'Go for three months on its goal page', (tester) async {
      final f = V3SavingsFixtures.oneFundFull();
      await withClock(Clock.fixed(f.now), () async {
        await _pumpPage(
          tester,
          f,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        var texts = _screenTexts(tester);
        _expectShown(texts, [
          'Emergency fund',
          '₹3L of ₹3L',
          '100%',
          'Goal reached',
        ], 'Fund full, Savings');
        // Rule 5 order: the gift's missed months come first in this fixture.
        expect(find.byKey(V3SavingsPage.missedCardKey), findsOneWidget);
        _expectCalmCopy(texts, 'Fund full, Savings');

        await _pumpPage(
          tester,
          f,
          goalSheetHost(V3SavingsFixture.emergencyGoalId),
          height: 2400,
        );
        texts = _screenTexts(tester);
        expect(find.byKey(V3GoalView.reachedCardKey), findsOneWidget);
        _expectShown(texts, ['Go for three months?'], 'Fund full, goal page');
        _expectCalmCopy(texts, 'Fund full, goal page');
      });
    });
  });

  // ===========================================================================
  // Item 2: numbers agree
  // ===========================================================================
  group('Item 2: numbers agree', () {
    test('put in, worth now and grown equal the sums of the kind rows', () {
      for (final f in [
        ...V3SavingsFixtures.allFiveStates(),
        V3SavingsFixtures.oneGoalReached(),
        V3SavingsFixtures.oneFundFull(),
        V3SavingsFixtures.broughtInOnly(),
        V3SavingsFixtures.sipsOnly(),
      ]) {
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final p = c.read(v3PortfolioSummaryProvider);
        final rows = c.read(v3HoldingsByKindProvider);
        final why = '${f.scenario}';
        expect(p.putInPaise, rows.fold<int>(0, (s, h) => s + h.netPutInPaise),
            reason: '$why put in');
        expect(
          p.worthNowPaise,
          rows.fold<int>(0, (s, h) => s + h.worthNowPaise),
          reason: '$why worth now',
        );
        expect(p.grownPaise, rows.fold<int>(0, (s, h) => s + h.grownPaise),
            reason: '$why grown');
        expect(p.grownPaise, p.worthNowPaise - p.putInPaise, reason: why);
        expect(p.activeKindCount, rows.where((h) => h.hasMoney).length,
            reason: '$why kinds count');
      }
    });

    test('put in equals the sum of the goal cards when every entry belongs '
        'to a goal', () {
      for (final base in [
        V3SavingsFixtures.today(),
        V3SavingsFixtures.missedPayment(),
        V3SavingsFixtures.monthEnd(),
        V3SavingsFixtures.oneFundFull(),
      ]) {
        final f = _everyEntryOnAGoal(base);
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final p = c.read(v3PortfolioSummaryProvider);
        final goals = c.read(v3GoalsMathsProvider);
        expect(
          p.putInPaise,
          goals.fold<int>(0, (s, g) => s + g.netPutInPaise),
          reason: '${f.scenario}',
        );
        expect(p.putInPaise, greaterThan(0));
      }
    });

    testWidgets('the Portfolio tab shows the kind rows that add up to the hero',
        (tester) async {
      final f = V3SavingsFixtures.today();
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pumpPage(
          tester,
          f,
          const V3SavingsPage(
            initialTab: V3SavingsTab.portfolio,
            isDebugBuildOverride: true,
          ),
        );
        final p = c.read(v3PortfolioSummaryProvider);
        final rows = c.read(v3HoldingsByKindProvider).where((h) => h.hasMoney);
        for (final h in rows) {
          expect(find.byKey(V3SavingsPage.kindRowKey(h.kindKey)), findsOneWidget);
        }
        expect(find.text(p.kindsWorthHeaderLabel), findsOneWidget);
        expect(rows.length, 9);
      });
    });

    test('"Saved from pay" equals Money\'s "Saved" in every state', () {
      for (final f in [
        ...V3SavingsFixtures.allFiveStates(),
        V3SavingsFixtures.oneGoalReached(),
        V3SavingsFixtures.oneFundFull(),
        V3SavingsFixtures.none(),
      ]) {
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final pay = c.read(v3CurrentMonthSavedFromPayProvider);
        final money = c.read(v3CurrentMonthSavingsProvider);
        expect(
          (pay.savedAmount * 100).round(),
          (money.savedThisMonth * 100).round(),
          reason: '${f.scenario}',
        );
      }
      final c = ProviderContainer(
        overrides: V3SavingsFixtures.today().providerOverrides(),
      );
      addTearDown(c.dispose);
      expect(c.read(v3CurrentMonthSavingsProvider).savedThisMonth, 19000);
    });

    test('the bank page\'s auto-debit SIPs are the auto SIPs Coming up shows '
        'for that month', () {
      for (final f in [
        V3SavingsFixtures.today(),
        V3SavingsFixtures.missedPayment(),
        V3SavingsFixtures.overBudget(),
        V3SavingsFixtures.monthEnd(),
      ]) {
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final bank =
            c.read(v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id))!;
        final coming = c.read(v3ComingUpSummaryProvider);
        final monthItems = bank.month == coming.nextMonthKey
            ? coming.nextMonthItems
            : coming.thisMonthItems;
        expect(
          bank.month == coming.nextMonthKey ||
              bank.month == coming.thisMonthKey,
          isTrue,
          reason: '${f.scenario}: bank month ${bank.month}',
        );
        final fromComingUp = {
          for (final i in monthItems)
            if (i.isAuto && i.sip.accountRef == V3AccountFixture.bank7781Id)
              '${i.sip.subscriptionId}|${i.dueOn}|${i.amountPaise}',
        };
        final fromBank = {
          for (final a in bank.autoDebits)
            if (a.isSip) '${a.subscription.id}|${a.dueOn}|${a.amountPaise}',
        };
        expect(fromBank, fromComingUp, reason: '${f.scenario}');
        expect(fromBank, isNotEmpty, reason: '${f.scenario}');
      }
      // The frame's figures for November.
      final c = ProviderContainer(
        overrides: V3SavingsFixtures.today().providerOverrides(),
      );
      addTearDown(c.dispose);
      final bank = c.read(v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id))!;
      expect(bank.autoDebitCount, 19);
      expect(bank.keepInHerePaise, 11445900);
    });

    test('Phase 3, 4 and 5 numbers outside Savings do not move, except the '
        'ones V3.6i listed', () {
      final pairs = <(V3AccountFixture, V3SavingsFixture)>[
        (V3AccountFixtures.today(), V3SavingsFixtures.today()),
        (V3AccountFixtures.missedPayment(), V3SavingsFixtures.missedPayment()),
        (V3AccountFixtures.overBudget(), V3SavingsFixtures.overBudget()),
        (V3AccountFixtures.monthEnd(), V3SavingsFixtures.monthEnd()),
      ];
      for (final (accounts, savings) in pairs) {
        final a = ProviderContainer(overrides: accounts.providerOverrides());
        final s = ProviderContainer(overrides: savings.providerOverrides());
        addTearDown(a.dispose);
        addTearDown(s.dispose);
        final why = '${savings.scenario}';
        final aBills = a.read(v3CurrentMonthBillsProvider);
        final sBills = s.read(v3CurrentMonthBillsProvider);
        expect(sBills.total, aBills.total, reason: '$why bills total');
        expect(sBills.left, aBills.left, reason: '$why bills left');
        expect(sBills.billCount, aBills.billCount, reason: '$why bill count');
        final aLoans = a.read(v3CurrentMonthLoansProvider);
        final sLoans = s.read(v3CurrentMonthLoansProvider);
        expect(sLoans.emisPerMonth, aLoans.emisPerMonth, reason: '$why EMIs');
        expect(sLoans.activeLoanCount, aLoans.activeLoanCount,
            reason: '$why loans');
        expect(sLoans.remainingBalance, aLoans.remainingBalance,
            reason: '$why loan balance');
        final aIncome = a.read(v3CurrentMonthIncomeFiguresProvider);
        final sIncome = s.read(v3CurrentMonthIncomeFiguresProvider);
        expect(sIncome.incomeThisMonth, aIncome.incomeThisMonth,
            reason: '$why income');
        expect(sIncome.regularPay, aIncome.regularPay, reason: '$why pay');

        // Ancy's bank has no SIPs: unchanged.
        expect(
          s.read(v3BankAutoDebitsProvider(V3AccountFixture.bank2290Id))
              ?.keepInHerePaise,
          a.read(v3BankAutoDebitsProvider(V3AccountFixture.bank2290Id))
              ?.keepInHerePaise,
          reason: '$why ··2290',
        );
        // ··7781 moves by exactly its auto-debit SIPs (V3.6i's list).
        final sBank =
            s.read(v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id))!;
        final aBank =
            a.read(v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id))!;
        final nonSip = <String>{
          for (final d in sBank.autoDebits)
            if (!d.isSip) '${d.subscription.id}|${d.dueOn}|${d.amountPaise}',
        };
        final aNonSip = <String>{
          for (final d in aBank.autoDebits)
            if (!d.isSip) '${d.subscription.id}|${d.dueOn}|${d.amountPaise}',
        };
        expect(nonSip, aNonSip, reason: '$why ··7781 bills and loans');
        final sipPaise = sBank.autoDebits
            .where((d) => d.isSip)
            .fold<int>(0, (t, d) => t + d.amountPaise);
        final aSipPaise = aBank.autoDebits
            .where((d) => d.isSip)
            .fold<int>(0, (t, d) => t + d.amountPaise);
        expect(
          sBank.keepInHerePaise - sipPaise,
          aBank.keepInHerePaise - aSipPaise,
          reason: '$why ··7781 keep in here without SIPs',
        );
      }
    });

    test('two phones exchange a goal, a SIP, a put in, a skip, a typed value, '
        'a bring in, mark used and raise, and end up the same', () async {
      final dbSaba = AppDatabase(NativeDatabase.memory());
      final dbAncy = AppDatabase(NativeDatabase.memory());
      addTearDown(dbSaba.close);
      addTearDown(dbAncy.close);
      await _seedHome(dbSaba);
      await _seedHome(dbAncy);
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      final keysAncy = HomeKeyStore();
      await keysSaba.saveKey(_homeId, key);
      await keysAncy.saveKey(_homeId, key);
      final saba = _phone(
        db: dbSaba,
        keyStore: keysSaba,
        crypto: crypto,
        userId: 'user_saba',
        userName: 'Saba',
        partnerUserId: 'user_ancy',
        partnerName: 'Ancy',
      );
      final ancy = _phone(
        db: dbAncy,
        keyStore: keysAncy,
        crypto: crypto,
        userId: 'user_ancy',
        userName: 'Ancy',
        partnerUserId: 'user_saba',
        partnerName: 'Saba',
      );
      addTearDown(saba.dispose);
      addTearDown(ancy.dispose);
      final repoSaba = saba.read(savingsRepositoryProvider);
      final repoAncy = ancy.read(savingsRepositoryProvider);
      final storeSaba = LocalStateStoreImpl(dbSaba);
      final storeAncy = LocalStateStoreImpl(dbAncy);

      Future<void> sync() async {
        await _relay(from: dbSaba, to: storeAncy, crypto: crypto, homeKey: key);
        await _relay(from: dbAncy, to: storeSaba, crypto: crypto, homeKey: key);
        // Replays change nothing.
        await _relay(from: dbSaba, to: storeAncy, crypto: crypto, homeKey: key);
        expect(await _savingsState(dbAncy), await _savingsState(dbSaba));
      }

      // A goal (Saba).
      await repoSaba.addGoal(
        id: 'goal_goa',
        name: 'Goa trip',
        targetAmount: 50000,
        targetMonth: '2027-06',
        nowOverride: DateTime.utc(2026, 10, 1, 9),
      );
      await sync();
      expect((await dbAncy.getSavingGoalById('goal_goa'))?.name, 'Goa trip');

      // A SIP for it (Ancy), ticked by hand.
      await repoAncy.addSip(
        subscriptionId: 'sip_goa',
        name: 'Goa SIP',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 5000,
        dueDay: 25,
        howItGoesIn: SavingHowItGoesIn.byYou,
        startsOn: '2026-10-25',
        goalRef: 'goal_goa',
        folio: '4829',
        nowOverride: DateTime.utc(2026, 10, 2, 9),
      );
      await sync();
      expect(
        (await dbSaba.getSavingPlanBySubscriptionId('sip_goa'))?.goalRef,
        'goal_goa',
      );

      // A put in (Saba ticks October).
      await repoSaba.recordSipInstalmentPutIn(
        subscriptionId: 'sip_goa',
        dueOn: '2026-10-25',
        paidOn: '2026-10-25',
        amount: 5000,
        nowOverride: DateTime.utc(2026, 10, 25, 10),
      );
      await sync();
      expect(
        (await dbAncy.getSavingEntryBySipDueOn('sip_goa', '2026-10-25'))
            ?.amount,
        5000,
      );

      // A skip (Ancy skips November): no entry, a skipped month.
      await repoAncy.recordSipInstalmentSkipped(
        subscriptionId: 'sip_goa',
        dueOn: '2026-11-25',
        nowOverride: DateTime.utc(2026, 11, 26, 9),
      );
      await sync();
      expect(
        await dbSaba.getSavingEntryBySipDueOn('sip_goa', '2026-11-25'),
        isNull,
      );
      final sabaNov = (await dbSaba.getCommitmentPayments('sip_goa'))
          .firstWhere((p) => p.dueOn == '2026-11-25');
      expect(sabaNov.state, 'skipped');

      // A typed value (Saba).
      await repoSaba.recordTypedValues(
        asOn: '2026-11-30',
        items: const <TypedKindValueInput>[
          TypedKindValueInput(
            id: 'val_mf',
            kindKey: 'mutual_funds',
            worth: 5400,
          ),
        ],
        nowOverride: DateTime.utc(2026, 11, 30, 9),
      );
      await sync();
      expect((await dbAncy.getSavingValueById('val_mf'))?.worth, 5400);

      // A bring in (Ancy) that fills the goal.
      await repoAncy.bringInHoldings(
        onDate: '2026-12-01',
        items: const <BringInKindInput>[
          BringInKindInput(
            kindKey: 'gold',
            heldWith: 'Tanishq',
            putInAmount: 45000,
            worthToday: 47000,
            goalRef: 'goal_goa',
          ),
        ],
        nowOverride: DateTime.utc(2026, 12, 1, 9),
      );
      await sync();
      final before = await _portfolio(dbSaba, DateTime(2026, 12, 2));
      expect(before.putInPaise, 5000000);
      expect(
        (await _portfolio(dbAncy, DateTime(2026, 12, 2))).worthNowPaise,
        before.worthNowPaise,
      );

      // Mark used (Saba): the goal closes and its money leaves Savings.
      await repoSaba.markGoalUsed(
        id: 'goal_goa',
        usedOn: '2026-12-10',
        nowOverride: DateTime.utc(2026, 12, 10, 9),
      );
      await sync();
      final goa = await dbAncy.getSavingGoalById('goal_goa');
      expect(goa?.usedOn, '2026-12-10');
      expect(goa?.closedAt, isNotNull);
      final after = await _portfolio(dbAncy, DateTime(2026, 12, 11));
      // The money leaves both kinds it sat in (gold ₹45,000, funds ₹5,000).
      final used = (await dbAncy.getSavingEntries(_homeId))
          .where((e) => e.source == 'used')
          .toList();
      expect(
        {for (final e in used) e.kindKey: e.amount},
        {'gold': -45000.0, 'mutual_funds': -5000.0},
      );
      expect(after.putInPaise, 0);
      expect(
        (await _portfolio(dbSaba, DateTime(2026, 12, 11))).putInPaise,
        after.putInPaise,
      );

      // Raise (Ancy raises Saba's emergency fund).
      await repoSaba.addGoal(
        id: 'goal_ef',
        name: 'Emergency fund',
        targetAmount: 300000,
        isEmergencyFund: true,
        nowOverride: DateTime.utc(2026, 12, 11, 9),
      );
      await sync();
      await repoAncy.raiseEmergencyFundGoal(
        goalId: 'goal_ef',
        newTargetAmount: 892000,
        nowOverride: DateTime.utc(2026, 12, 12, 9),
      );
      await sync();
      expect((await dbSaba.getSavingGoalById('goal_ef'))?.targetAmount, 892000);
      expect((await dbSaba.getSavingGoalById('goal_ef'))?.isEmergencyFund,
          isTrue);
    });
  });

  test('Mark it used on a goal held in three kinds takes it out of each, '
      'to the paisa, and Undo puts every rupee back', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _seedHome(db);
    final crypto = SodiumCryptoService();
    final keys = HomeKeyStore();
    await keys.saveKey(_homeId, crypto.generateHomeKey());
    final c = _phone(
      db: db,
      keyStore: keys,
      crypto: crypto,
      userId: 'user_saba',
      userName: 'Saba',
      partnerUserId: 'user_ancy',
      partnerName: 'Ancy',
    );
    addTearDown(c.dispose);
    final repo = c.read(savingsRepositoryProvider);
    await repo.addGoal(
      id: 'goal_car',
      name: 'Car',
      targetAmount: 100000,
      nowOverride: DateTime.utc(2026, 10, 1, 9),
    );
    await repo.bringInHoldings(
      onDate: '2026-10-02',
      items: const <BringInKindInput>[
        BringInKindInput(
          kindKey: 'gold',
          heldWith: 'Tanishq',
          putInAmount: 33333.33,
          worthToday: 33333.33,
          goalRef: 'goal_car',
        ),
        BringInKindInput(
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          putInAmount: 33333.33,
          worthToday: 33333.33,
          goalRef: 'goal_car',
        ),
        BringInKindInput(
          kindKey: 'fixed_deposit',
          heldWith: 'SBI',
          putInAmount: 33333.34,
          goalRef: 'goal_car',
        ),
      ],
      nowOverride: DateTime.utc(2026, 10, 2, 9),
    );
    final now = DateTime(2026, 10, 3);
    expect((await _portfolio(db, now)).putInPaise, 10000000);
    final result = await repo.markGoalUsed(
      id: 'goal_car',
      usedOn: '2026-10-03',
      nowOverride: DateTime.utc(2026, 10, 3, 9),
    );
    expect(result.usedAmount, 100000);
    final used = (await db.getSavingEntries(_homeId))
        .where((e) => e.source == 'used')
        .toList();
    expect(used, hasLength(3));
    expect(
      used.fold<int>(0, (t, e) => t + (e.amount * 100).round()),
      -10000000,
    );
    expect(used.map((e) => e.heldWith).toSet(), {'Tanishq', 'Groww', 'SBI'});
    expect((await _portfolio(db, now)).putInPaise, 0);
    await result.undo();
    expect(
      (await db.getSavingEntries(_homeId)).where((e) => e.source == 'used'),
      isEmpty,
    );
    expect((await _portfolio(db, now)).putInPaise, 10000000);
    expect((await db.getSavingGoalById('goal_car'))?.closedAt, isNull);
  });

  // ===========================================================================
  // Item 7: privacy and tone
  // ===========================================================================
  group('Item 7: privacy and tone', () {
    /// Single-line string literals in [source], comments left out.
    Iterable<(int, String)> literals(String source) sync* {
      final lines = source.split('\n');
      final lit = RegExp('\'((?:[^\'\\\\]|\\\\.)*)\'|"((?:[^"\\\\]|\\\\.)*)"');
      for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        final t = line.trimLeft();
        if (t.startsWith('//')) continue;
        final c = line.indexOf(RegExp(r'\s//\s'));
        if (c >= 0) line = line.substring(0, c);
        for (final m in lit.allMatches(line)) {
          yield (i + 1, m.group(1) ?? m.group(2) ?? '');
        }
      }
    }

    List<File> dartFiles(String dir) => Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    test('no user-facing string in v3 says overdue, kept, fixed costs, went '
        'out or came in (ratchet: only the pre-Phase-6 lines are allowed)', () {
      // Lines from Phases 2 to 3, before Savings. Phase 6 adds none.
      const allowed = <String>{
        'lib/v3/income/v3_give_it_a_job_sheet.dart|came in',
        'lib/v3/income/v3_income_sheets.dart|came in',
        'lib/v3/income/income_sheet_helpers.dart|came in',
        'lib/v3/bills/v3_bills_page.dart|kept',
        // Phase 7: the Week frame's own habit line, "All habits kept"
        // (486:27057; named in V3.7e). Habits, not money.
        'lib/v3/time/calendar/calendar_range_data.dart|kept',
        // Phase 7: the Habits frames' own copy, "every habit kept",
        // "KEPT IN OCTOBER", "59 of 66 days kept" (486:32157, 486:32418,
        // 486:32590; V3.7k). Habits, not money.
        'lib/v3/time/habits/v3_habits_page.dart|kept',
        'lib/v3/time/habits/v3_habit_view.dart|kept',
        'lib/v3/time/habits/habit_marks.dart|kept',
        // Phase 7: Habit sticks' own copy, "66 days kept" (486:32958;
        // V3.7l), and its partner line. Habits, not money.
        'lib/v3/time/habits/habit_sticks.dart|kept',
        // Phase 8: the Mood insights frame's own "Every habit kept"
        // (486:33348; V3.8f). Habits, not money.
        'lib/v3/more/mood/mood_insights.dart|kept',
      };
      final hits = <String>[];
      final files = [
        ...dartFiles('lib/v3'),
        File('lib/features/notifications/notification_copy.dart'),
      ];
      for (final f in files) {
        final path = f.path.replaceAll('\\', '/');
        for (final (line, text) in literals(f.readAsStringSync())) {
          final lower = text.toLowerCase();
          for (final w in _bannedWords) {
            if (!RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(lower)) continue;
            if (path.startsWith('lib/v3/savings/') || !allowed.contains('$path|$w')) {
              // Notification copy predates v3 (the streak "kept it" line).
              if (path.endsWith('notification_copy.dart') && w == 'kept' &&
                  lower.contains('kept it')) {
                continue;
              }
              hits.add('$path:$line "$text"');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    // V3.21g (Saba, 13 Dec 2026): Documents, not Papers; no "Partner" as a
    // name; "<name> said no."; the typing page promises no minute.
    List<File> wordFiles() => [
      ...dartFiles('lib/v3'),
      File('lib/features/backup/drive_backup_controller.dart'),
    ];

    test('V3.21g: no visible string says Papers or papers (code names, file '
        'paths and comments allowed)', () {
      // Not read by a person: file paths, the CSV name, a developer error.
      const allowed = <String>{
        'lib/v3/documents/papers_repository.dart|'
            'A folder with papers needs somewhere to move them.',
      };
      final codeName = RegExp(r'papers/|papers\.csv|cove_private/papers|'
          r'local_papers|^\$\{?\w*[pP]apers');
      final hits = <String>[];
      for (final f in wordFiles()) {
        final path = f.path.replaceAll('\\', '/');
        for (final (line, text) in literals(f.readAsStringSync())) {
          if (!RegExp(r'\b[Pp]apers\b').hasMatch(text)) continue;
          if (codeName.hasMatch(text) || allowed.contains('$path|$text')) {
            continue;
          }
          // `'${counts.papers} ...'`: a count variable, not a word.
          final words = text.replaceAll(RegExp(r'\$\{[^}]*\}?|\$\w+'), '');
          if (!RegExp(r'\b[Pp]apers\b').hasMatch(words)) continue;
          hits.add('$path:$line "$text"');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    // V3.21s (Saba, 17 Dec 2026): "document" in the singular too.
    test('V3.21s: no visible string anywhere in lib/ says paper or papers '
        '(code names, wire values, file names and the exact exceptions '
        'below allowed)', () {
      // Each exception by exact string: not read by a person, a file or
      // folder name kept as data, or paper in another sense.
      const allowed = <String>{
        // Developer errors and asserts, never on screen.
        'lib/v3/documents/papers_repository.dart|'
            'A folder with papers needs somewhere to move them.',
        'lib/v3/documents/papers_repository.dart|No such paper.',
        'lib/v3/documents/papers_repository.dart|Unknown paper value.',
        'lib/core/widgets/cove_detail_sheet.dart|CoveDetailSheet requires '
            'the slip to use CoveSlipVariant.paper in both modes.',
        // A log line (the log ratchet pins it).
        'lib/features/notifications/notification_service.dart|'
            '[NotificationService] A paper reminder was not scheduled',
        // The wipe report's store name.
        'lib/core/storage/app_file_stores.dart|paper files',
        // File and zip folder names: data names, unchanged.
        'lib/v3/more/export/cove_export.dart|Paper',
        'lib/v3/documents/paper_share.dart|Paper',
        // Paper in another sense: the slip look and the v2 changelog.
        'lib/v3/gallery/v3_gallery_screen.dart|Tapped paper card',
        'lib/v3/gallery/v3_gallery_screen.dart|PAPER',
        'lib/features/changelog/changelog_models.dart|Today reads like '
            'paper: the things on your day as tickets, receipts and notes, '
            'and a short letter that sums up the day.\\n\\n',
      };
      final word = RegExp(r'\b[Pp][Aa][Pp][Ee][Rr][Ss]?\b');
      final codeName = RegExp(r"^papers?$|^paper:|papers/|/papers$|papers\.csv|"
          r"paper-|cove-paper-files|'paper'|local_papers|paper-and-ink");
      final hits = <String>[];
      final files = dartFiles('lib').where((f) => !f.path.endsWith('.g.dart'));
      for (final f in files) {
        final path = f.path.replaceAll('\\', '/');
        for (final (line, text) in literals(f.readAsStringSync())) {
          if (!word.hasMatch(text)) continue;
          if (codeName.hasMatch(text) || allowed.contains('$path|$text')) {
            continue;
          }
          final words = text.replaceAll(RegExp(r'\$\{[^}]*\}?|\$\w+'), '');
          if (!word.hasMatch(words)) continue;
          hits.add('$path:$line "$text"');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('V3.21s: the old singular strings are nowhere in lib/', () {
      const old = [
        'Add a paper', 'Add your first paper', 'Save paper', 'Edit paper',
        'New paper', 'Delete this paper', 'Name the paper first',
        'sees each paper', 'paper by paper', 'plan and paper',
        'A paper runs out', 'Other papers', 'Paper files on',
        'The paper files in',
      ];
      final hits = <String>[];
      for (final f in dartFiles('lib')) {
        final path = f.path.replaceAll('\\', '/');
        for (final (line, text) in literals(f.readAsStringSync())) {
          for (final o in old) {
            if (text.contains(o)) hits.add('$path:$line "$text"');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('V3.21g: no screen shows "Partner" as a name (only the placeholder '
        'checks compare against it)', () {
      final literal = RegExp(r"""(==|!=)?\s*'Partner'""");
      final hits = <String>[];
      for (final f in wordFiles()) {
        final path = f.path.replaceAll('\\', '/');
        if (path.endsWith('lib/v3/view/partner_words.dart')) continue;
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          for (final m in literal.allMatches(l)) {
            if (m.group(1) == null) hits.add('$path:${i + 1} $l');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('V3.21g: no "kept it all" and no "Try again in a minute"', () {
      final hits = <String>[];
      for (final f in wordFiles()) {
        final path = f.path.replaceAll('\\', '/');
        for (final (line, text) in literals(f.readAsStringSync())) {
          final lower = text.toLowerCase();
          if (lower.contains('kept it all') ||
              lower.contains('try again in a minute')) {
            hits.add('$path:$line "$text"');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('lib/v3/savings logs nothing, and no log line anywhere in lib carries '
        'an amount, a worth or a target', () {
      final logCall = RegExp(r'\b(debugPrint|print|developer\.log|log)\(');
      for (final f in dartFiles('lib/v3/savings')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          expect(logCall.hasMatch(l), isFalse, reason: '${f.path}:${i + 1}');
        }
      }
      final money = RegExp(
        r'amount|worth|putin|put_in|target|saved|paise|folio',
        caseSensitive: false,
      );
      final leaks = <String>[];
      for (final f in dartFiles('lib')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (logCall.hasMatch(l) && l.contains(r'$') && money.hasMatch(l)) {
            leaks.add('${f.path}:${i + 1}');
          }
        }
      }
      expect(leaks, isEmpty, reason: leaks.join('\n'));
    });

    test('no analytics or crash-report SDK ships', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in [
        'firebase_analytics',
        'firebase_crashlytics',
        'sentry',
        'mixpanel',
        'amplitude',
        'posthog',
        'datadog',
        'bugsnag',
      ]) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
    });

    test('savings notifications carry the goal name and amount only as the '
        'copy defines', () {
      expect(
        composeSavingSipDueReminder(amount: 5000, targetName: 'Goa trip')!
            .body,
        '₹5,000 for Goa trip today',
      );
      expect(
        composeSavingSipNotYetReminder(
          amount: 4000,
          targetName: 'Amma & Appa’s gift',
        )!
            .body,
        'Did you put in ₹4,000 for Amma & Appa’s gift?',
      );
      expect(
        composeSavingSipAdvanceReminder(
          amount: 15000,
          targetName: 'Emergency fund',
          daysBefore: 1,
        )!
            .body,
        '₹15,000 for Emergency fund goes in tomorrow',
      );
      final values = composeSavingValuesReminder();
      expect(values.body, isNot(contains('₹')));
      final reached = composeSavingGoalReachedNotification(
        goalName: 'Amma & Appa’s gift',
        putInAmount: 40000,
      )!;
      expect(reached.body, contains('Amma & Appa’s gift'));
      expect(reached.body, contains('₹40,000'));
      // Titles never carry money.
      for (final n in [values, reached]) {
        expect(n.title, isNot(contains('₹')));
      }
      // No amount on a zero or broken input.
      expect(composeSavingSipDueReminder(amount: 0, targetName: 'Goa'), isNull);
      expect(
        composeSavingSipNotYetReminder(amount: double.nan, targetName: 'Goa'),
        isNull,
      );

      // The relay's push for a goal reached carries no amount and no name.
      final ts =
          File('supabase/functions/notify-partner/index.ts').readAsStringSync();
      final line = ts
          .split('\n')
          .firstWhere((l) => l.contains('A shared savings goal is ready'));
      expect(line.contains('₹'), isFalse);
      expect(RegExp(r'amount|worth|target|name\b').hasMatch(line), isFalse);
      // Every other saving_* event is a silent sync.
      expect(
        ts.contains(
          'eventType.startsWith("saving_") && eventType !== "saving_goal_reached"',
        ),
        isTrue,
      );
    });
  });
}
