import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart'
    show CommitmentWhoPays;
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cove/v3/widgets/v3_pays_from_menu.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

// ── Live harness (real Drift database, real sync engine) ───────────────────

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(
        CoveUser(id: 'user_saba', email: 'saba@cove.app', displayName: 'Saba'),
      );
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => 'home_1';
}

class _Partner extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _PartnerProfile extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(userId: 'user_ancy', displayName: 'Ancy');
}

final DateTime _now = DateTime(2026, 10, 21, 14);

class _Env {
  final AppDatabase db;
  final ProviderContainer container;
  _Env(this.db, this.container);

  SavingsRepository get repo => container.read(savingsRepositoryProvider);

  static Future<_Env> create() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = HomeKeyStore();
    await keyStore.saveKey('home_1', crypto.generateHomeKey());
    await db.into(db.localHomes).insertOnConflictUpdate(
          LocalHomesCompanion.insert(
            id: 'home_1',
            name: 'Our Cove',
            currency: const Value('INR'),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: 'user_saba',
          ),
        );
    await db.into(db.localAccounts).insertOnConflictUpdate(
          LocalAccount(
            id: 'bank_7781',
            homeId: 'home_1',
            kind: 'bank',
            nickname: 'Bank',
            last4: '7781',
            ownerUserId: 'user_saba',
            topUpDay: 28,
            createdAt: DateTime.utc(2026, 1, 5),
            createdBy: 'user_saba',
            updatedAt: DateTime.utc(2026, 1, 5),
          ),
        );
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
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keyStore),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        eventStoreProvider.overrideWithValue(eventStore),
        localStateStoreProvider.overrideWithValue(stateStore),
        syncEngineProvider.overrideWithValue(engine),
        activeHomeIdProvider.overrideWith(_Home.new),
        activeHomeHasPartnerProvider.overrideWith(_Partner.new),
        authProvider.overrideWith(_Auth.new),
        partnerProfileProvider.overrideWith(_PartnerProfile.new),
        homeClockNowProvider.overrideWithValue(_now),
        v3HomeHeaderProvider.overrideWithValue(
          const V3HomeHeaderData(
            viewer: V3AvatarPerson(name: 'Saba'),
            partner: V3AvatarPerson(name: 'Ancy'),
            currentUserId: 'user_saba',
            partnerUserId: 'user_ancy',
          ),
        ),
      ],
    );
    return _Env(db, container);
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }

  Future<List<LocalSavingEntry>> entries() => db.getSavingEntries('home_1');
  Future<List<LocalSavingValue>> values() => db.getSavingValues('home_1');
  Future<List<LocalSavingPlan>> plans() => db.getSavingPlansForHome('home_1');
}

Future<void> _live(
  WidgetTester tester,
  Future<void> Function(_Env env) body,
) async {
  final env = (await tester.runAsync(_Env.create))!;
  try {
    await withClock(Clock.fixed(_now), () => body(env));
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
  }
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await Scrollable.ensureVisible(tester.element(f), duration: Duration.zero);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await _flush(tester);
}

Future<void> _type(WidgetTester tester, Key key, String text) async {
  final f = find.byKey(key);
  await Scrollable.ensureVisible(tester.element(f), duration: Duration.zero);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

V3Button _button(WidgetTester tester, Key key) =>
    tester.widget<V3Button>(find.byKey(key));

String _label(WidgetTester tester, Key key) => _button(tester, key).label;

/// Pumps a host page and opens the flow; returns the toast host key.
Future<GlobalKey<V3ToastHostState>> _open(WidgetTester tester, _Env env) async {
  final toastKey = GlobalKey<V3ToastHostState>();
  late BuildContext host;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: env.container,
      child: Consumer(
        builder: (_, ref, child) {
          ref.watch(v3SavingKindsProvider);
          ref.watch(v3PortfolioSummaryProvider);
          ref.watch(v3FilteredSavingGoalRowsProvider);
          return child!;
        },
        child: MaterialApp(
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(
            key: toastKey,
            child: Scaffold(
              backgroundColor: V3Colors.bg,
              body: Builder(
                builder: (ctx) {
                  host = ctx;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _flush(tester);
  unawaited(openBringInFlow(host, toastHost: toastKey.currentState));
  await _flush(tester);
  return toastKey;
}

Future<void> _pick(WidgetTester tester, String kindKey) =>
    _tap(tester, find.byKey(V3BringInSheet.kindChipKey(kindKey)));

// ── Pure maths and wording ─────────────────────────────────────────────────

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
  });

  group('Pure (V3.6g)', () {
    test('Next label follows the picks', () {
      expect(formatBringInNextLabel(0), 'Next · 0 to add');
      expect(formatBringInNextLabel(1), 'Next · 1 to add');
      expect(formatBringInNextLabel(4), 'Next · 4 to add');
      expect(formatBringInNextLabel(9), 'Next · 9 to add');
      expect(formatBringInKindLine(0, 4), '1 of 4. Add them as one, or fund by fund.');
      expect(formatBringInStepTwoNextLabel('Indian stocks'), 'Next · Indian stocks');
      expect(formatBringInStepTwoNextLabel(null), 'Next · Done');
    });

    test('live chip: loss, gain and zero', () {
      const mf = V3BringInSamples.mutualFunds;
      const loss = V3BringInEntryDraft(rawPutIn: '1,20,000', rawWorth: '1,04,000');
      expect(loss.previewFor(mf)!.chipLabel, '−₹16,000 · −13%');
      expect(loss.previewFor(mf)!.isNegative, isTrue);
      const gain = V3BringInEntryDraft(rawPutIn: '56,000', rawWorth: '61,000');
      expect(gain.previewFor(mf)!.chipLabel, '+₹5,000 · +9%');
      expect(gain.previewFor(mf)!.isNegative, isFalse);
      const zero = V3BringInEntryDraft(rawPutIn: '50,000', rawWorth: '50,000');
      expect(zero.previewFor(mf)!.chipLabel, '+₹0 · 0%');
      expect(zero.previewFor(mf)!.grownPaise, 0);
      expect(const V3BringInEntryDraft(rawPutIn: '50,000').previewFor(mf), isNull);
    });

    test('rate kinds ask for the rate, not the worth, and have no chip', () {
      const ppf = V3BringInSamples.ppf;
      final blank = V3BringInEntryDraft.blankFor(ppf);
      expect(blank.rawRate, '7.1');
      final d = blank.copyWith(rawPutIn: '70,000');
      expect(d.isCompleteFor(ppf), isTrue);
      expect(d.previewFor(ppf), isNull);
      expect(d.worthTodayPaiseFor(ppf), 7000000);
      expect(d.copyWith(rawRate: '').isCompleteFor(ppf), isFalse);
      expect(d.copyWith(rawRate: '0').isCompleteFor(ppf), isFalse);
      // A typed kind needs the worth; "Yes, an SIP" needs the amount.
      const mf = V3BringInSamples.mutualFunds;
      expect(const V3BringInEntryDraft(rawPutIn: '1,000').isCompleteFor(mf), isFalse);
      expect(
        const V3BringInEntryDraft(
          rawPutIn: '1,000',
          rawWorth: '1,000',
          stillPuttingIn: true,
        ).isCompleteFor(mf),
        isFalse,
      );
    });

    test('step 3 reproduces the frame (486:26022)', () {
      final s = computeBringInSummary(
        picks: V3BringInSamples.picks,
        drafts: V3BringInSamples.drafts(),
      );
      expect(s.putAwayLine,
          'You’ve put away ₹3,20,000. That’s the part that’s yours to grow.');
      expect(s.putInPaise, 32000000);
      expect(s.worthPaise, 28500000);
      expect(s.resultLine, '−₹35,000 · −11% down, for now');
      expect(
        s.calmLine,
        'Markets are down right now. You keep putting in ₹14,000 a month, '
        'and Cove shows the climb from today.',
      );
      expect([for (final k in s.kinds) k.pick.name],
          ['Mutual funds', 'Indian stocks', 'Gold', 'Crypto']);
      expect(s.kinds.first.subLine, 'Put in ₹1,20,000 · Groww');
      expect(s.kinds.first.growthLine, '−₹16,000 · −13%');
      expect(s.kinds[2].growthLine, '+₹5,000 · +9%');
      expect(s.kinds[3].growthLine, '−₹16,000 · −36%');
    });

    test('step 3 calm and result lines for a gain, no SIPs and zero', () {
      final up = computeBringInSummary(
        picks: const [V3BringInSamples.gold],
        drafts: {
          'gold': const [
            V3BringInEntryDraft(
              rawPutIn: '56,000',
              rawWorth: '61,000',
              stillPuttingIn: true,
              rawSipAmount: '2,000',
            ),
          ],
        },
      );
      expect(up.resultLine, '+₹5,000 · +9% up');
      expect(up.calmLine,
          'You keep putting in ₹2,000 a month, and Cove shows the climb from today.');
      final upNoSip = computeBringInSummary(
        picks: const [V3BringInSamples.gold],
        drafts: {
          'gold': const [V3BringInEntryDraft(rawPutIn: '56,000', rawWorth: '61,000')],
        },
      );
      expect(upNoSip.calmLine, 'Cove keeps count from today.');
      final downNoSip = computeBringInSummary(
        picks: const [V3BringInSamples.crypto],
        drafts: {
          'crypto': const [V3BringInEntryDraft(rawPutIn: '44,000', rawWorth: '28,000')],
        },
      );
      expect(downNoSip.calmLine,
          'Markets are down right now. Cove shows the climb from today.');
      final level = computeBringInSummary(
        picks: const [V3BringInSamples.ppf],
        drafts: {
          'ppf': const [V3BringInEntryDraft(rawPutIn: '70,000', rawRate: '7.1')],
        },
      );
      expect(level.resultLine, '+₹0 · 0%');
      // Incomplete entries are left out.
      final none = computeBringInSummary(
        picks: const [V3BringInSamples.gold],
        drafts: {'gold': const [V3BringInEntryDraft(rawPutIn: '1,000')]},
      );
      expect(none.kinds, isEmpty);
    });
  });

  // ── Live flow ────────────────────────────────────────────────────────────

  group('Flow (V3.6g, real database)', () {
    testWidgets('pick none, one, all nine and a custom kind; discard writes nothing',
        (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _live(tester, (env) async {
        await _open(tester, env);
        expect(find.text('What do you already have?'), findsOneWidget);
        expect(find.text('1 of 3'), findsOneWidget);
        expect(find.text('YOU HAVE'), findsOneWidget);
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 0 to add');
        expect(_button(tester, V3BringInSheet.nextKey).onPressed, isNull);

        await _pick(tester, 'mutual_funds');
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 1 to add');
        expect(_button(tester, V3BringInSheet.nextKey).onPressed, isNotNull);

        for (final k in BuiltInSavingKind.values.skip(1)) {
          await _pick(tester, k.key);
        }
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 9 to add');

        await _tap(tester, find.byKey(V3BringInSheet.newKindChipKey));
        await tester.enterText(
            find.byKey(V3NewSavingKindSheet.nameInputKey), 'REITs');
        await _tap(tester, find.byKey(V3NewSavingKindSheet.saveButtonKey));
        expect(find.text('REITs'), findsOneWidget);
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 10 to add');
        // The custom kind is not written until Done.
        expect(
          await tester.runAsync(
              () => env.db.getSavingKinds('home_1')),
          isEmpty,
        );

        // Unpick one.
        await _pick(tester, 'nps');
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 9 to add');

        // Close with picks: "Discard this?" then nothing is written.
        await tester.tapAt(const Offset(200, 20));
        await _flush(tester);
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
        expect(find.byType(V3BringInSheet), findsNothing);
        expect(await tester.runAsync(env.entries), isEmpty);
        expect(await tester.runAsync(env.values), isEmpty);
        expect(await tester.runAsync(env.plans), isEmpty);
        expect(await tester.runAsync(() => env.db.getSavingKinds('home_1')),
            isEmpty);
      });
    });

    testWidgets(
        'typed kind with SIP and a rate kind: chips, step 3, Done writes, '
        'totals match V3.6b, Savings opens, Undo removes all', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _live(tester, (env) async {
        final toastKey = await _open(tester, env);
        await _pick(tester, 'mutual_funds');
        await _pick(tester, 'ppf');
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 2 to add');
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));

        // Step 2, Mutual funds (486:25949).
        expect(find.text('2 of 3'), findsOneWidget);
        expect(find.text('Mutual funds'), findsOneWidget);
        expect(find.text('1 of 2. Add them as one, or fund by fund.'), findsOneWidget);
        expect(find.text('WORTH TODAY'), findsOneWidget);
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · PPF');
        expect(_button(tester, V3BringInSheet.nextKey).onPressed, isNull);
        await _type(tester, V3BringInSheet.heldWithKey, 'Groww');
        await _type(tester, V3BringInSheet.putInKey, '120000');
        await _type(tester, V3BringInSheet.worthKey, '104000');
        expect(find.text('−₹16,000 · −13%'), findsOneWidget);
        expect(find.text('Cove works this out'), findsOneWidget);
        expect(find.byKey(V3BringInSheet.negativeLineKey), findsOneWidget);

        // Gain, then zero: the gentle line goes away.
        await _type(tester, V3BringInSheet.worthKey, '130000');
        expect(find.text('+₹10,000 · +8%'), findsOneWidget);
        expect(find.byKey(V3BringInSheet.negativeLineKey), findsNothing);
        await _type(tester, V3BringInSheet.worthKey, '120000');
        expect(find.text('+₹0 · 0%'), findsOneWidget);
        await _type(tester, V3BringInSheet.worthKey, '104000');

        expect(find.byKey(V3BringInSheet.everyMonthKey), findsNothing);
        await _tap(tester, find.byKey(V3BringInSheet.sipYesKey));
        expect(find.text('Every month'), findsOneWidget);
        expect(find.text('Due on'), findsOneWidget);
        expect(find.text('Pays from'), findsOneWidget);
        expect(find.text('Goal'), findsOneWidget);
        expect(find.text('25th, auto-debit'), findsOneWidget);
        // Not complete until the SIP amount is typed.
        expect(_button(tester, V3BringInSheet.nextKey).onPressed, isNull);
        await _tap(tester, find.byKey(V3BringInSheet.everyMonthKey));
        await tester.enterText(
            find.byKey(V3SavingAmountInputSheet.inputFieldKey), '5000');
        await _tap(tester, find.byKey(V3SavingAmountInputSheet.doneButtonKey));
        expect(find.text('₹5,000'), findsOneWidget);
        // V3.14i: Pays from is a menu under its row; How it goes in sits
        // under it.
        await _tap(tester, find.byKey(V3BringInSheet.paysFromKey));
        expect(find.byKey(V3PaysFromRow.menuKey), findsOneWidget);
        await _tap(tester, find.byKey(V3PaysFromRow.accountKey('bank_7781')));
        expect(find.byKey(V3PaysFromRow.menuKey), findsNothing);
        await _tap(tester, find.byKey(V3BringInSheet.byYouKey));
        expect(find.text('25th, by you'), findsOneWidget);
        expect(find.text('Bank ••7781'), findsOneWidget);

        await _tap(tester, find.byKey(V3BringInSheet.nextKey));

        // Step 2, PPF: rate and Matures on instead of Worth today.
        expect(find.text('PPF'), findsOneWidget);
        expect(find.text('WORTH TODAY'), findsNothing);
        expect(find.text('Matures on'), findsOneWidget);
        expect(find.text('Cove works the worth out from the rate.'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byKey(V3BringInSheet.rateKey)).controller!.text,
          '7.1',
        );
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · Done');
        await _type(tester, V3BringInSheet.heldWithKey, 'SBI');
        await _type(tester, V3BringInSheet.putInKey, '70000');

        // Back keeps what was typed.
        await _tap(tester, find.byKey(V3SavingSheetShell.backButtonKey));
        expect(find.text('Mutual funds'), findsOneWidget);
        expect(find.text('−₹16,000 · −13%'), findsOneWidget);
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));
        expect(
          tester.widget<TextField>(find.byKey(V3BringInSheet.putInKey)).controller!.text,
          '70,000',
        );
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));

        // Step 3.
        expect(find.text('3 of 3'), findsOneWidget);
        expect(find.text('Here’s where you stand'), findsOneWidget);
        expect(find.text('−₹16,000 · −8% down, for now'), findsOneWidget);
        expect(
          find.text(
            'Markets are down right now. You keep putting in ₹5,000 a month, '
            'and Cove shows the climb from today.',
          ),
          findsOneWidget,
        );
        expect(find.byKey(V3BringInSheet.summaryRowKey('mutual_funds')), findsOneWidget);
        expect(find.byKey(V3BringInSheet.summaryRowKey('ppf')), findsOneWidget);

        // Nothing written yet.
        expect(await tester.runAsync(env.entries), isEmpty);

        await _tap(tester, find.byKey(V3BringInSheet.doneKey));
        await _flush(tester);

        final entries = (await tester.runAsync(env.entries))!;
        expect(entries, hasLength(2));
        expect(entries.every((e) => e.source == 'bring_in'), isTrue);
        final values = (await tester.runAsync(env.values))!;
        expect(values, hasLength(1));
        expect(values.single.kindKey, 'mutual_funds');
        expect(values.single.worth, 104000);
        expect((await tester.runAsync(
                () => env.db.getSavingKindByKey('home_1', 'ppf')))!
            .ratePct, 7.1);
        final plans = (await tester.runAsync(env.plans))!;
        expect(plans, hasLength(1));
        expect(plans.single.kindKey, 'mutual_funds');
        expect(plans.single.heldWith, 'Groww');
        expect(plans.single.howItGoesIn, SavingHowItGoesIn.byYou.wireValue);
        final sub = (await tester.runAsync(
            () => env.db.getSubscriptionById(plans.single.subscriptionId)))!;
        expect(sub.amount, 5000);
        expect(sub.accountRef, 'bank_7781');

        // Totals equal V3.6b's portfolio maths.
        final portfolio = env.container.read(v3PortfolioSummaryProvider);
        expect(portfolio.putInPaise, 19000000);
        expect(portfolio.worthNowPaise, 17400000);

        // Savings opens; the toast's Undo removes everything in one step.
        expect(find.byType(V3SavingsPage), findsOneWidget);
        expect(find.text(kBringInToastMessage), findsOneWidget);
        expect(toastKey.currentState, isNotNull);
        await tester.tap(find.text('Undo'));
        await _flush(tester);
        expect(await tester.runAsync(env.entries), isEmpty);
        expect(await tester.runAsync(env.values), isEmpty);
        expect(await tester.runAsync(env.plans), isEmpty);
      });
    });

    testWidgets('a kind that already has money asks "Add to what’s there?" and adds',
        (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _live(tester, (env) async {
        await tester.runAsync(() => env.repo.bringInHoldings(
              onDate: '2026-09-01',
              items: const [
                BringInKindInput(
                  kindKey: 'mutual_funds',
                  heldWith: 'Kuvera',
                  putInAmount: 50000,
                  worthToday: 60000,
                ),
              ],
            ));
        await _open(tester, env);

        // V3.14i: Add to what's there? is a pop-up; closing it leaves the
        // kind unpicked.
        await _pick(tester, 'mutual_funds');
        expect(find.text('Add to what’s there?'), findsOneWidget);
        expect(find.text('YOU ALREADY HAVE MUTUAL FUNDS'), findsOneWidget);
        expect(find.text('Keep it separate'), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 0 to add');

        await _pick(tester, 'mutual_funds');
        await _tap(tester, find.byKey(V3PickerRows.rowKey('Add to it')));
        expect(_label(tester, V3BringInSheet.nextKey), 'Next · 1 to add');
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));
        await _type(tester, V3BringInSheet.heldWithKey, 'Groww');
        await _type(tester, V3BringInSheet.putInKey, '120000');
        await _type(tester, V3BringInSheet.worthKey, '104000');

        // "Add funds one by one": a second entry for the same kind.
        await _tap(tester, find.byKey(V3BringInSheet.oneByOneKey));
        expect(
          tester.widget<TextField>(find.byKey(V3BringInSheet.putInKey)).controller!.text,
          '',
        );
        await _type(tester, V3BringInSheet.heldWithKey, 'Zerodha Coin');
        await _type(tester, V3BringInSheet.putInKey, '30000');
        await _type(tester, V3BringInSheet.worthKey, '31000');
        await _tap(tester, find.byKey(V3BringInSheet.sipNoKey));
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));
        expect(find.text('Put in ₹1,50,000 · Groww, Zerodha Coin'), findsOneWidget);
        await _tap(tester, find.byKey(V3BringInSheet.doneKey));
        await _flush(tester);

        final mf = (await tester.runAsync(env.entries))!
            .where((e) => e.kindKey == 'mutual_funds')
            .toList();
        expect(mf, hasLength(3)); // the first one is still there
        final values = (await tester.runAsync(env.values))!
          ..sort((a, b) => b.asOn.compareTo(a.asOn));
        expect(values, hasLength(2));
        // One snapshot for this run: what was there plus both funds.
        expect(values.first.asOn, '2026-10-21');
        expect(values.first.worth, 60000 + 104000 + 31000);
        final holding = env.container
            .read(v3PortfolioSummaryProvider)
            .holdings
            .singleWhere((h) => h.kindKey == 'mutual_funds');
        expect(holding.netPutInPaise, 20000000);
        expect(holding.worthNowPaise, 19500000);
        expect(await tester.runAsync(env.plans), isEmpty); // "No, stopped"
      });
    });

    testWidgets('closing from step 2 with typing asks "Discard this?" and writes nothing',
        (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _live(tester, (env) async {
        await _open(tester, env);
        await _pick(tester, 'gold');
        await _tap(tester, find.byKey(V3BringInSheet.nextKey));
        await _type(tester, V3BringInSheet.putInKey, '56000');
        await tester.tapAt(const Offset(200, 20));
        await _flush(tester);
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
        expect(find.byType(V3BringInSheet), findsOneWidget);
        await tester.tapAt(const Offset(200, 20));
        await _flush(tester);
        await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
        expect(find.byType(V3BringInSheet), findsNothing);
        expect(await tester.runAsync(env.entries), isEmpty);
        expect(await tester.runAsync(env.values), isEmpty);
      });
    });

    testWidgets('a custom rate kind is written on Done and Undo archives it',
        (tester) async {
      await tester.runAsync(() async {
        final env = await _Env.create();
        try {
          final custom = V3BringInPick.custom(name: 'RD', ratePct: 6.5);
          final res = await commitBringIn(
            repo: env.repo,
            picks: [custom],
            drafts: {
              custom.kindKey: [
                const V3BringInEntryDraft(rawPutIn: '24,000', rawRate: '6.5'),
              ],
            },
            now: _now,
            hasPartner: true,
          );
          final kind = await env.db.getSavingKindByKey('home_1', custom.kindKey);
          expect(kind!.name, 'RD');
          expect(kind.ratePct, 6.5);
          expect(res.holdings.valueIds, isEmpty);
          expect(await env.entries(), hasLength(1));
          await res.undo();
          expect(await env.entries(), isEmpty);
          expect(
            (await env.db.getSavingKindByKey('home_1', custom.kindKey))!.archivedAt,
            isNotNull,
          );
        } finally {
          await env.dispose();
        }
      });
    });
  });

  // ── Layout: 200% text, screen reader order ───────────────────────────────

  group('Layout (V3.6g)', () {
    Widget host(Widget sheet, {double scale = 1.0}) {
      final f = V3SavingsFixtures.dayOne();
      return ProviderScope(
        overrides: f.providerOverrides(),
        child: MaterialApp(
          theme: CoveTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 800),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              backgroundColor: V3Colors.bg,
              body: Align(alignment: Alignment.bottomCenter, child: sheet),
            ),
          ),
        ),
      );
    }

    for (final step in [1, 2, 3]) {
      testWidgets('step $step at 200% text on 320 has no overflow', (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(host(
            V3BringInSheet(
              initialStep: step,
              initialPicks: V3BringInSamples.picks,
              initialDrafts: V3BringInSamples.drafts(),
            ),
            scale: 2.0,
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(V3BringInSheet), findsOneWidget);
        });
      });
    }

    testWidgets('screen reader order on step 3: title, hero, calm line, rows, Done',
        (tester) async {
      final handle = tester.ensureSemantics();
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(411, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(host(
          V3BringInSheet(
            initialStep: 3,
            initialPicks: V3BringInSamples.picks,
            initialDrafts: V3BringInSamples.drafts(),
          ),
        ));
        await tester.pumpAndSettle();
        final hero = find.bySemanticsLabel(
          'You put in ₹3,20,000. Now ₹2,85,000. −₹35,000 · −11% down, for now.',
        );
        expect(hero, findsOneWidget);
        final order = <Finder>[
          find.text('Here’s where you stand'),
          hero,
          find.byKey(V3BringInSheet.calmLineKey),
          find.byKey(V3BringInSheet.summaryRowKey('mutual_funds')),
          find.byKey(V3BringInSheet.summaryRowKey('crypto')),
          find.byKey(V3BringInSheet.doneKey),
        ];
        var lastTop = -1.0;
        for (final f in order) {
          final top = tester.getTopLeft(f).dy;
          expect(top, greaterThan(lastTop));
          lastTop = top;
        }
        expect(
          find.bySemanticsLabel(
            'Mutual funds. Worth ₹1,04,000. Put in ₹1,20,000 · Groww. −₹16,000 · −13%.',
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Step 3 of 3'), findsOneWidget);
      });
      handle.dispose();
    });
  });

  // ── Who put it in (V3.15h) ───────────────────────────────────────────────

  group('Who put it in (V3.15h)', () {
    const mf = V3BringInSamples.mutualFunds;
    Future<List<LocalSavingEntry>> run(
      WidgetTester tester,
      V3WhoPutInDraft who, {
      CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
      void Function(List<LocalSavingValue> values)? checkValues,
    }) async {
      return (await tester.runAsync(() async {
        final env = await _Env.create();
        try {
          await commitBringIn(
            repo: env.repo,
            picks: const [mf],
            drafts: {
              mf.kindKey: [
                V3BringInEntryDraft(
                  heldWith: 'Groww',
                  rawPutIn: '1,20,000',
                  rawWorth: '1,04,000',
                  stillPuttingIn: false,
                  who: who,
                ),
              ],
            },
            now: _now,
            hasPartner: true,
            viewerRole: viewerRole,
          );
          checkValues?.call(await env.values());
          return env.entries();
        } finally {
          await env.dispose();
        }
      }))!;
    }

    testWidgets('You, Ancy and Both half each write one entry',
        (tester) async {
      for (final (who, wire) in [
        (SavingPutInBy.you, 'you'),
        (SavingPutInBy.ancy, 'ancy'),
        (SavingPutInBy.both, 'both'),
      ]) {
        final e = await run(tester, V3WhoPutInDraft(who: who));
        expect(e, hasLength(1));
        expect(e.single.putInBy, wire);
        expect(e.single.amount, 120000);
      }
    });

    testWidgets('Both, set amounts writes yours and the rest, worth shared',
        (tester) async {
      final e = await run(
        tester,
        const V3WhoPutInDraft(
          split: V3PutInSplit.setAmounts,
          rawYours: '70,000',
        ),
        checkValues: (v) => expect(v.single.worth, 104000),
      );
      expect(e, hasLength(2));
      final you = e.firstWhere((x) => x.putInBy == 'you');
      final ancy = e.firstWhere((x) => x.putInBy == 'ancy');
      expect(you.amount, 70000);
      expect(ancy.amount, 50000);
      expect(you.amount + ancy.amount, 120000);
    });

    testWidgets('on Ancy’s phone, "You" is stored as hers', (tester) async {
      final e = await run(
        tester,
        const V3WhoPutInDraft(
          split: V3PutInSplit.setAmounts,
          rawYours: '70,000',
        ),
        viewerRole: CommitmentWhoPays.ancy,
      );
      expect(e.firstWhere((x) => x.putInBy == 'ancy').amount, 70000);
      expect(e.firstWhere((x) => x.putInBy == 'you').amount, 50000);
    });

    test('typing more than the put-in is refused', () {
      const d = V3BringInEntryDraft(
        rawPutIn: '1,20,000',
        rawWorth: '1,04,000',
        who: V3WhoPutInDraft(
          split: V3PutInSplit.setAmounts,
          rawYours: '1,30,000',
        ),
      );
      expect(d.isCompleteFor(mf), isFalse);
      expect(whoPutInTooMuchLine(d.putInPaise!), 'Yours can’t exceed ₹1,20,000.');
      expect(
        d.copyWith(who: d.who.copyWith(rawYours: '70000')).isCompleteFor(mf),
        isTrue,
      );
    });

    testWidgets('the sheet: Both › Set amounts, the rest, and the refusal',
        (tester) async {
      final f = V3SavingsFixtures.today();
      await tester.binding.setSurfaceSize(const Size(393, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: f.providerOverrides(),
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3BringInSheet(
                  initialStep: 2,
                  initialPicks: const [mf],
                  initialDrafts: {
                    mf.kindKey: const [
                      V3BringInEntryDraft(
                        heldWith: 'Groww',
                        rawPutIn: '1,20,000',
                        rawWorth: '1,04,000',
                        stillPuttingIn: false,
                      ),
                    ],
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('WHO PUT IT IN'), findsOneWidget);
      expect(find.text('₹60,000'), findsNWidgets(2), reason: 'half each');
      await tester.ensureVisible(find.byKey(V3WhoPutInKeys.setAmounts));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3WhoPutInKeys.setAmounts));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(V3WhoPutInKeys.yoursField), '70000');
      await tester.pumpAndSettle();
      expect(find.text('₹50,000'), findsOneWidget);
      expect(
        find.text('Type yours. Ancy’s is the rest. '
            'Cove counts each of you separately from today.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(V3WhoPutInKeys.yoursField), '130000');
      await tester.pumpAndSettle();
      expect(find.byKey(V3WhoPutInKeys.tooMuch), findsOneWidget);
      final next = tester.widget<V3Button>(find.byKey(V3BringInSheet.nextKey));
      expect(next.onPressed, isNull);
      await tester.ensureVisible(
        find.byKey(V3WhoPutInKeys.tile(SavingPutInBy.you)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3WhoPutInKeys.tile(SavingPutInBy.you)));
      await tester.pumpAndSettle();
      expect(find.text('All yours. Ancy sees it too.'), findsOneWidget);
      expect(
        tester.widget<V3Button>(find.byKey(V3BringInSheet.nextKey)).onPressed,
        isNotNull,
      );
    });
  });
}
