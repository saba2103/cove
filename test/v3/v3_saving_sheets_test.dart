import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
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
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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

class _TestHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool _hasPartner;
  _TestHasPartnerNotifier(this._hasPartner);

  @override
  bool build() => _hasPartner;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

class _TestCurrencyNotifier extends CurrencyNotifier {
  @override
  CurrencyOption build() =>
      const CurrencyOption(code: 'INR', symbol: '₹', name: 'Indian Rupee');
}

class _LiveSavingTestEnv {
  final AppDatabase db;
  final SodiumCryptoService crypto;
  final HomeKeyStore keyStore;
  final Uint8List homeKey;
  final ProviderContainer container;
  final DateTime now;

  _LiveSavingTestEnv({
    required this.db,
    required this.crypto,
    required this.keyStore,
    required this.homeKey,
    required this.container,
    required this.now,
  });

  static Future<_LiveSavingTestEnv> create({
    DateTime? now,
    bool hasPartner = true,
    bool seedAccountsAndGoals = true,
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final anchor = now ?? DateTime(2026, 10, 21, 14, 0);
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = HomeKeyStore();
    final homeKey = crypto.generateHomeKey();
    await keyStore.saveKey('home_1', homeKey);

    await db.into(db.localHomes).insertOnConflictUpdate(
          LocalHomesCompanion.insert(
            id: 'home_1',
            name: 'Our Cove',
            currency: const Value('INR'),
            monthlyBudget: const Value(50000.0),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: 'user_saba',
          ),
        );

    if (seedAccountsAndGoals) {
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
      await db.into(db.localAccounts).insertOnConflictUpdate(
            LocalAccount(
              id: 'card_4521',
              homeId: 'home_1',
              kind: 'card',
              nickname: 'Card',
              last4: '4521',
              ownerUserId: 'user_saba',
              statementDay: 12,
              dueDay: 2,
              topUpDay: 28,
              createdAt: DateTime.utc(2026, 1, 5),
              createdBy: 'user_saba',
              updatedAt: DateTime.utc(2026, 1, 5),
            ),
          );
      await db.into(db.localSavingGoals).insertOnConflictUpdate(
            LocalSavingGoal(
              id: 'goal_ef',
              homeId: 'home_1',
              name: 'Emergency fund',
              targetAmount: 300000,
              targetMonth: null,
              putInBy: 'both',
              isEmergencyFund: true,
              startedOn: '2026-01-15',
              createdAt: DateTime.utc(2026, 1, 15),
              createdBy: 'user_saba',
              updatedAt: DateTime.utc(2026, 1, 15),
            ),
          );
      await db.into(db.localSavingGoals).insertOnConflictUpdate(
            LocalSavingGoal(
              id: 'goal_goa',
              homeId: 'home_1',
              name: 'Goa trip',
              targetAmount: 80000,
              targetMonth: '2027-05',
              putInBy: 'both',
              isEmergencyFund: false,
              startedOn: '2026-10-01',
              createdAt: DateTime.utc(2026, 10, 1),
              createdBy: 'user_saba',
              updatedAt: DateTime.utc(2026, 10, 1),
            ),
          );
    }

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
        activeHomeIdProvider.overrideWith(
          () => _TestActiveHomeNotifier('home_1'),
        ),
        activeHomeHasPartnerProvider.overrideWith(
          () => _TestHasPartnerNotifier(hasPartner),
        ),
        authProvider.overrideWith(
          () => _TestAuthNotifier(
            const CoveUser(
              id: 'user_saba',
              email: 'saba@cove.app',
              displayName: 'Saba',
            ),
          ),
        ),
        partnerProfileProvider.overrideWith(
          () => _TestPartnerProfileNotifier(
            const PartnerProfileState(
              userId: 'user_ancy',
              displayName: 'Ancy',
            ),
          ),
        ),
        currencyPreferenceProvider.overrideWith(_TestCurrencyNotifier.new),
        homeClockNowProvider.overrideWithValue(anchor),
        v3HomeHeaderProvider.overrideWithValue(
          V3HomeHeaderData(
            viewer: const V3AvatarPerson(name: 'Saba'),
            partner: hasPartner ? const V3AvatarPerson(name: 'Ancy') : null,
            currentUserId: 'user_saba',
            partnerUserId: hasPartner ? 'user_ancy' : null,
          ),
        ),
      ],
    );

    return _LiveSavingTestEnv(
      db: db,
      crypto: crypto,
      keyStore: keyStore,
      homeKey: homeKey,
      container: container,
      now: anchor,
    );
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

Future<void> _withLiveEnv(
  WidgetTester tester,
  Future<void> Function(_LiveSavingTestEnv env) body, {
  DateTime? now,
  bool hasPartner = true,
  bool seedAccountsAndGoals = true,
}) async {
  final env = (await tester.runAsync(
    () => _LiveSavingTestEnv.create(
      now: now,
      hasPartner: hasPartner,
      seedAccountsAndGoals: seedAccountsAndGoals,
    ),
  ))!;
  try {
    await body(env);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
  }
}

Future<void> _flushDbStreams(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollSheetTo(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(
    tester.element(target),
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapAndFlush(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await _flushDbStreams(tester);
}

Widget _buildTestHost({
  required ProviderContainer container,
  required GlobalKey<V3ToastHostState> toastKey,
  required Widget Function(BuildContext context) bodyBuilder,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (_, ref, child) {
        // Keep Savings & Account stream providers hot across modal pushes/pops.
        ref.watch(v3FilteredAccountsProvider);
        ref.watch(v3SavingKindsProvider);
        ref.watch(v3FilteredSavingGoalRowsProvider);
        ref.watch(v3SavingSipsProvider);
        ref.watch(v3SavingEntriesProvider);
        ref.watch(v3HoldingsByKindProvider);
        return child!;
      },
      child: MaterialApp(
        theme: CoveTheme.lightTheme,
        home: V3ToastHost(
          key: toastKey,
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: Builder(builder: bodyBuilder),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
  });

  group('Pure folio four-digit & form validation rules (V3.6c item 8)', () {
    test('folio rule accepts blank or 4 ASCII digits and rejects >4, <4, or non-digits without truncating', () {
      expect(evaluateSavingFolioField(null).isValid, isTrue);
      expect(evaluateSavingFolioField('   ').sanitizedLast4, isNull);

      final valid = evaluateSavingFolioField('0429');
      expect(valid.isValid, isTrue);
      expect(valid.sanitizedLast4, '0429');

      final tooLong = evaluateSavingFolioField('12345678');
      expect(tooLong.isValid, isFalse);
      expect(tooLong.sanitizedLast4, isNull);
      expect(tooLong.showImmediately, isTrue);
      expect(
        tooLong.errorText,
        contains('Cove never stores full folio or account numbers'),
      );

      final formattedFull = evaluateSavingFolioField('1234 5678');
      expect(formattedFull.isValid, isFalse);
      expect(formattedFull.sanitizedLast4, isNull);

      final letters = evaluateSavingFolioField('48A9');
      expect(letters.isValid, isFalse);
      expect(letters.showImmediately, isTrue);

      final tooShort = evaluateSavingFolioField('482');
      expect(tooShort.isValid, isFalse);
      expect(tooShort.showImmediately, isFalse);
      expect(tooShort.errorText, 'Enter all 4 digits.');
    });

    test('saving & goal form validators reject zero/negative amounts and invalid dates', () {
      final today = DateTime(2026, 10, 21);

      final zeroSip = evaluateSavingForm(
        tab: V3SavingTab.sip,
        selectedKindKey: 'mutual_funds',
        rawAmount: '0',
        dueDay: 25,
        startsOn: '2026-11-25',
        onDate: '2026-10-21',
        maturesOn: null,
        rawWorthNow: '',
        rawFolio: '',
        today: today,
      );
      expect(zeroSip.isValid, isFalse);
      expect(zeroSip.amountError, 'Add the amount.');

      final futureOneTime = evaluateSavingForm(
        tab: V3SavingTab.oneTime,
        selectedKindKey: 'fixed_deposit',
        rawAmount: '25,000',
        dueDay: 25,
        startsOn: '2026-10-25',
        onDate: '2026-10-22',
        maturesOn: '2026-10-10',
        rawWorthNow: '',
        rawFolio: '',
        today: today,
      );
      expect(futureOneTime.isValid, isFalse);
      expect(futureOneTime.dateError, 'Pick today or an earlier date.');
      expect(
        futureOneTime.maturesOnError,
        'Maturity date must be on or after the saving date.',
      );

      final pastGoal = evaluateGoalForm(
        rawName: 'Laptop',
        rawTargetAmount: '1,20,000',
        targetMonth: '2026-09',
        rawAlreadySaved: '',
        today: today,
      );
      expect(pastGoal.isValid, isFalse);
      expect(pastGoal.targetMonthError, 'Pick this month or a future month.');
    });
  });

  group('New SIP & One-time saving save, edit, lines, chips & Undo (V3.6c items 1, 4, 8)', () {
    testWidgets('adds a SIP with Auto-debit / By-you lines, account chip, goal chip, 4-digit folio, Edit SIP, and Undo', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          String? createdSipId;
          unawaited(
            openAddSaving(hostContext, toastHost: toastKey.currentState)
                .then((id) => createdSipId = id),
          );
          await tester.pumpAndSettle();

          expect(find.text('New SIP'), findsOneWidget);
          expect(
            find.text('Add it once. Cove counts every instalment.'),
            findsOneWidget,
          );
          // V3.6g: the link is live.
          expect(find.byKey(V3SavingSheet.bringInLinkKey), findsOneWidget);

          // Tap Save with empty amount -> inline validation error.
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await tester.tap(find.byKey(V3SavingSheet.saveButtonKey));
          await tester.pumpAndSettle();
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.amountErrorKey),
          );
          expect(find.text('Add the amount.'), findsOneWidget);

          // Fill Held with & Every month ₹10,000.
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.heldWithInputKey),
          );
          await tester.enterText(
            find.byKey(V3SavingSheet.heldWithInputKey),
            'Groww',
          );
          await tester.enterText(
            find.byKey(V3SavingSheet.amountInputKey),
            '10000',
          );
          await tester.pumpAndSettle();

          // Check Who puts in live split: "Both, ₹5,000 each".
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.whoPutsInRowKey),
          );
          expect(find.textContaining('Both, ₹5,000 each'), findsOneWidget);
          // V3.14i: Who puts in is the face tiles; pick You, then Both again.
          await tester.tap(find.byKey(V3SavingSheet.whoPutsInRowKey));
          await tester.pumpAndSettle();
          expect(find.text('Of ₹10,000 a month.'), findsOneWidget);
          expect(
            find.text('₹5,000 each', findRichText: true),
            findsOneWidget,
          );
          await tester.tap(find.byKey(V3FaceTiles.tileKey(V3WhoPick.you)));
          await tester.pumpAndSettle();
          expect(find.textContaining('Both, ₹5,000 each'), findsNothing);

          // Check Auto-debit vs By you helper line.
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.howItGoesInLineKey),
          );
          expect(
            find.text('Auto-debit, so Cove marks it saved that day.'),
            findsOneWidget,
          );
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.byYouChipKey));
          await tester.tap(find.byKey(V3SavingSheet.byYouChipKey));
          await tester.pumpAndSettle();
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.howItGoesInLineKey),
          );
          expect(find.text('You tick it each month.'), findsOneWidget);

          // Switch back to Auto-debit and select Bank ··7781 + Goa trip goal.
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.autoDebitChipKey),
          );
          await tester.tap(find.byKey(V3SavingSheet.autoDebitChipKey));
          await tester.pumpAndSettle();
          // V3.14i: Pays from is a menu under its row.
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.paysFromRowKey),
          );
          await tester.tap(find.byKey(V3SavingSheet.paysFromRowKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3PaysFromRow.accountKey('bank_7781')));
          await tester.pumpAndSettle();

          // V3.14i: Goal is a row that opens the Goal picker.
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.goalRowKey));
          await tester.tap(find.byKey(V3SavingSheet.goalRowKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3PickerRows.rowKey('Goa trip')));
          await tester.pumpAndSettle();

          // Test Folio 4-digit sheet rejects >4 digits without truncating, accepts 4829.
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.folioRowKey));
          await tester.tap(find.byKey(V3SavingSheet.folioRowKey));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3SavingFolioSheet.inputFieldKey),
            '123456',
          );
          await tester.pumpAndSettle();
          expect(find.byKey(V3SavingFolioSheet.errorTextKey), findsOneWidget);
          await tester.tap(find.byKey(V3SavingFolioSheet.doneButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3SavingFolioSheet.sheetKey), findsOneWidget);

          await tester.enterText(
            find.byKey(V3SavingFolioSheet.inputFieldKey),
            '4829',
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3SavingFolioSheet.doneButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('··4829'), findsOneWidget);

          // Save SIP!
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));

          expect(createdSipId, isNotNull);
          expect(find.text('SIP saved'), findsOneWidget);

          final savedPlan = await tester.runAsync(
            () => env.db.getSavingPlanBySubscriptionId(createdSipId!),
          );
          expect(savedPlan, isNotNull);
          expect(savedPlan!.kindKey, 'mutual_funds');
          expect(savedPlan.heldWith, 'Groww');
          expect(savedPlan.goalRef, 'goal_goa');
          expect(savedPlan.folio, '4829');
          expect(savedPlan.whoPutsIn, 'you');

          // Open Edit SIP via `openEditSaving(id)` and update amount to ₹12,000.
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();

          bool? editResult;
          unawaited(
            openEditSaving(
              hostContext,
              createdSipId!,
              toastHost: toastKey.currentState,
            ).then((v) => editResult = v),
          );
          await _flushDbStreams(tester);

          expect(find.text('Edit SIP'), findsOneWidget);
          expect(
            tester
                .widget<TextField>(find.byKey(V3SavingSheet.heldWithInputKey))
                .controller!
                .text,
            'Groww',
          );
          await tester.enterText(
            find.byKey(V3SavingSheet.amountInputKey),
            '12000',
          );
          await tester.pumpAndSettle();
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));

          expect(editResult, isTrue);
          expect(find.text('Changes saved'), findsOneWidget);
          final updatedSub = await tester.runAsync(
            () => env.db.getSubscriptionById(createdSipId!),
          );
          expect(updatedSub!.amount, 12000.0);

          // Tap Undo on the 3.2 s toast -> reverts back to ₹10,000!
          await _tapAndFlush(tester, find.text('Undo'));
          final revertedSub = await tester.runAsync(
            () => env.db.getSubscriptionById(createdSipId!),
          );
          expect(revertedSub!.amount, 10000.0);
        });
      });
    });

    testWidgets('switches to One-time saving, shows goal helper, saves & edits one-time saving with UPI / bank, note, and worth now', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          String? createdEntryId;
          unawaited(
            openAddSaving(hostContext, toastHost: toastKey.currentState)
                .then((id) => createdEntryId = id),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3SavingTabSwitch.oneTimeSegmentKey));
          await tester.pumpAndSettle();

          expect(find.text('One-time saving'), findsOneWidget);
          expect(
            find.text('Log money you put away. Cove adds it to the total.'),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(V3SavingSheet.kindChipKey('fixed_deposit')),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3SavingSheet.heldWithInputKey),
            'SBI',
          );
          await tester.enterText(
            find.byKey(V3SavingSheet.amountInputKey),
            '25000',
          );
          await tester.pumpAndSettle();

          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.upiChipKey));
          expect(find.byKey(V3SavingSheet.upiChipKey), findsOneWidget);
          await tester.tap(find.byKey(V3SavingSheet.upiChipKey));
          await tester.pumpAndSettle();

          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.oneTimeGoalHelperKey),
          );
          expect(
            find.text('Counts in Savings. Pick a goal to count it there too.'),
            findsOneWidget,
          );

          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));

          expect(createdEntryId, isNotNull);
          expect(find.text('Saving saved'), findsOneWidget);

          final savedEntry = await tester.runAsync(
            () => env.db.getSavingEntryById(createdEntryId!),
          );
          expect(savedEntry, isNotNull);
          expect(savedEntry!.kindKey, 'fixed_deposit');
          expect(savedEntry.heldWith, 'SBI');
          expect(savedEntry.amount, 25000.0);
          expect(savedEntry.accountRef, isNull);

          // Edit the one-time saving via openEditSaving.
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();

          unawaited(
            openEditSaving(
              hostContext,
              createdEntryId!,
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          expect(find.text('Edit saving'), findsOneWidget);
          await tester.enterText(
            find.byKey(V3SavingSheet.amountInputKey),
            '30000',
          );
          await tester.pumpAndSettle();
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));

          final edited = await tester.runAsync(
            () => env.db.getSavingEntryById(createdEntryId!),
          );
          expect(edited!.amount, 30000.0);
        });
      });
    });
  });

  group('New goal live card maths, Already saved bring-in, and Save & set up SIP (V3.6c item 2)', () {
    testWidgets('computes live PUT IN EVERY MONTH / EACH card, writes bring-in entry for Already saved, and opens SIP sheet with goal chosen', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          unawaited(openAddGoal(hostContext, toastHost: toastKey.currentState));
          await tester.pumpAndSettle();

          expect(find.text('New goal'), findsOneWidget);
          expect(
            find.text('Name it and set the amount. Cove works out the rest.'),
            findsOneWidget,
          );
          expect(
            find.text('No date? Leave it, and Cove just counts what goes in.'),
            findsOneWidget,
          );

          await tester.enterText(
            find.byKey(V3GoalSheet.nameInputKey),
            'Europe trip',
          );
          await tester.enterText(
            find.byKey(V3GoalSheet.amountInputKey),
            '300000',
          );
          await tester.pumpAndSettle();

          // Default By when on Oct 2026 is Dec 2027 -> 14 months -> ₹21,429 & ₹10,715 EACH!
          expect(find.text('PUT IN EVERY MONTH'), findsOneWidget);
          expect(find.text('EACH'), findsOneWidget);
          expect(find.text('21,429'), findsOneWidget);
          expect(find.text('10,715'), findsOneWidget);
          expect(
            find.textContaining('14 months, from November. Done by Dec 2027.'),
            findsOneWidget,
          );

          // Add "Already saved for it": ₹20,000 -> remaining ₹2,80,000 / 14 = ₹20,000 (EACH ₹10,000).
          await _scrollSheetTo(
            tester,
            find.byKey(V3GoalSheet.alreadySavedRowKey),
          );
          await tester.tap(find.byKey(V3GoalSheet.alreadySavedRowKey));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3SavingAmountInputSheet.inputFieldKey),
            '20000',
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3SavingAmountInputSheet.doneButtonKey));
          await tester.pumpAndSettle();

          await _scrollSheetTo(tester, find.byKey(V3GoalSheet.liveCardKey));
          expect(find.text('20,000'), findsWidgets);
          expect(find.text('10,000'), findsOneWidget);

          // Tap "Save and set up a SIP for it ->": saves goal + bring_in entry and opens SIP sheet with goal chosen!
          await _scrollSheetTo(
            tester,
            find.byKey(V3GoalSheet.saveAndSetupSipLinkKey),
          );
          await _tapAndFlush(
            tester,
            find.byKey(V3GoalSheet.saveAndSetupSipLinkKey),
          );

          final goals = await tester.runAsync(
            () => env.db.getSavingGoals('home_1'),
          );
          final europe = goals!.firstWhere((g) => g.name == 'Europe trip');
          expect(europe.targetAmount, 300000.0);
          expect(europe.targetMonth, '2027-12');

          final entries = await tester.runAsync(
            () => env.db.getSavingEntries('home_1'),
          );
          final bringIn =
              entries!.where((e) => e.goalRef == europe.id).toList();
          expect(bringIn, hasLength(1));
          expect(bringIn.single.source, SavingEntrySource.bringIn.wireValue);
          expect(bringIn.single.amount, 20000.0);

          // And the SIP sheet is now open with `Europe trip` goal chip selected!
          expect(find.byType(V3SavingSheet), findsOneWidget);
          expect(find.text('New SIP'), findsOneWidget);
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.goalRowKey));
          expect(
            find.descendant(
              of: find.byKey(V3SavingSheet.goalRowKey),
              matching: find.text(europe.name),
            ),
            findsOneWidget,
          );
        });
      });
    });
  });

  group('+ New custom saving kind (V3.6c item 3)', () {
    testWidgets('adds a rate-based custom kind, selects it immediately as a chip, and shows it in Portfolio once funded', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          unawaited(
            openAddSaving(
              hostContext,
              tab: V3SavingTab.oneTime,
              toastHost: toastKey.currentState,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3SavingSheet.addKindChipKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3NewSavingKindSheet.sheetKey), findsOneWidget);
          // V3.16e (692:33044): the switch hides Rate a year until on.
          expect(find.text('Grows at a fixed yearly rate'), findsOneWidget);
          expect(find.byKey(V3NewSavingKindSheet.rateInputKey), findsNothing);
          expect(find.text('Add kind'), findsOneWidget);

          await tester.enterText(
            find.byKey(V3NewSavingKindSheet.nameInputKey),
            'Recurring deposit',
          );
          await tester.tap(find.byKey(V3NewSavingKindSheet.fixedRateSwitchKey));
          await tester.pumpAndSettle();
          expect(find.text('RATE A YEAR'), findsOneWidget);
          await tester.enterText(
            find.byKey(V3NewSavingKindSheet.rateInputKey),
            '7.2',
          );
          await tester.pumpAndSettle();
          await _tapAndFlush(
            tester,
            find.byKey(V3NewSavingKindSheet.saveButtonKey),
          );

          expect(find.text('Recurring deposit'), findsOneWidget);
          expect(
            env.container
                .read(v3HoldingsByKindProvider)
                .any((h) => h.kind.name == 'Recurring deposit'),
            isFalse,
          );

          // Save ₹15,000 against Recurring deposit -> now appears in Portfolio!
          await tester.enterText(
            find.byKey(V3SavingSheet.amountInputKey),
            '15000',
          );
          await tester.pumpAndSettle();
          await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
          await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));

          final holdings = env.container.read(v3HoldingsByKindProvider);
          final rdHolding = holdings.firstWhere(
            (h) => h.kind.name == 'Recurring deposit',
          );
          expect(rdHolding.netPutInPaise, 1500000);
          expect(rdHolding.kind.isRateBased, isTrue);
          expect(rdHolding.kind.ratePct, 7.2);

          // The kind persists and reaches Add SIP's kind chips.
          await tester.pumpAndSettle(const Duration(seconds: 4));
          unawaited(
            openAddSaving(
              hostContext,
              tab: V3SavingTab.sip,
              toastHost: toastKey.currentState,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(V3SavingSheet.kindChipKey(rdHolding.kind.key)),
            findsOneWidget,
          );
        });
      });
    });
  });

  group('Stop SIP, Delete rules & Discard guard (V3.6c items 4 & 8; Rule 6)', () {
    testWidgets('Stop SIP keeps history + Undo; Delete is hidden when SIP/goal has dependents and allowed with Undo when unlinked', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;
        final repo = env.container.read(savingsRepositoryProvider);

        late SavingMutationResult sipWithHistory;
        late SavingMutationResult freshSip;
        await tester.runAsync(() async {
          sipWithHistory = await repo.addSip(
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            amount: 5000,
            dueDay: 10,
            startsOn: '2026-09-10',
            goalRef: 'goal_goa',
            nowOverride: env.now,
          );
          await repo.recordSipInstalmentPutIn(
            subscriptionId: sipWithHistory.id,
            dueOn: '2026-10-10',
            paidOn: '2026-10-10',
            nowOverride: env.now,
          );
          freshSip = await repo.addSip(
            kindKey: 'gold',
            heldWith: 'Tanishq',
            amount: 3000,
            dueDay: 25,
            startsOn: '2026-11-25',
            nowOverride: env.now,
          );
        });

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          // SIP WITH history: Stop this SIP keeps history + Undo, and since
          // V3.10e Delete is shown too (its put-ins stay in Savings).
          unawaited(
            openEditSaving(
              hostContext,
              sipWithHistory.id,
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.stopSipButtonKey),
          );
          expect(find.byKey(V3SavingSheet.stopSipButtonKey), findsOneWidget);
          expect(find.byKey(V3SavingSheet.deleteButtonKey), findsOneWidget);

          await tester.tap(find.byKey(V3SavingSheet.stopSipButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3StopSipConfirmSheet.sheetKey), findsOneWidget);
          await _tapAndFlush(
            tester,
            find.byKey(V3StopSipConfirmSheet.confirmButtonKey),
          );

          final stoppedSub = await tester.runAsync(
            () => env.db.getSubscriptionById(sipWithHistory.id),
          );
          expect(stoppedSub!.isActive, isFalse);
          final entriesAfterStop = await tester.runAsync(
            () => env.db.getSavingEntries('home_1'),
          );
          expect(
            entriesAfterStop!.any(
              (e) => e.subscriptionRef == sipWithHistory.id,
            ),
            isTrue,
          );

          // Undo restores active SIP!
          await _tapAndFlush(tester, find.text('Undo'));
          final reactivatedSub = await tester.runAsync(
            () => env.db.getSubscriptionById(sipWithHistory.id),
          );
          expect(reactivatedSub!.isActive, isTrue);

          // Fresh SIP WITHOUT history: Delete button IS shown, confirms, deletes, and Undoes!
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();

          unawaited(
            openEditSaving(
              hostContext,
              freshSip.id,
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          await _scrollSheetTo(
            tester,
            find.byKey(V3SavingSheet.deleteButtonKey),
          );
          expect(find.byKey(V3SavingSheet.deleteButtonKey), findsOneWidget);

          await tester.tap(find.byKey(V3SavingSheet.deleteButtonKey));
          await tester.pumpAndSettle();
          expect(
            find.byKey(V3DeleteSavingConfirmSheet.sheetKey),
            findsOneWidget,
          );
          await _tapAndFlush(
            tester,
            find.byKey(V3DeleteSavingConfirmSheet.confirmButtonKey),
          );

          expect(
            await tester.runAsync(
              () => env.db.getSubscriptionById(freshSip.id),
            ),
            isNull,
          );
          await _tapAndFlush(tester, find.text('Undo'));
          expect(
            await tester.runAsync(
              () => env.db.getSubscriptionById(freshSip.id),
            ),
            isNotNull,
          );

          // Goal WITH dependents ('goal_goa' has sipWithHistory): Delete is NOT shown.
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();
          unawaited(
            openEditGoal(
              hostContext,
              'goal_goa',
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          await _scrollSheetTo(tester, find.byKey(V3GoalSheet.saveButtonKey));
          expect(find.byKey(V3GoalSheet.deleteButtonKey), findsNothing);
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();

          // Goal WITHOUT dependents ('goal_ef'): Delete IS shown + Undo!
          unawaited(
            openEditGoal(
              hostContext,
              'goal_ef',
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          await _scrollSheetTo(tester, find.byKey(V3GoalSheet.deleteButtonKey));
          expect(find.byKey(V3GoalSheet.deleteButtonKey), findsOneWidget);
          await tester.tap(find.byKey(V3GoalSheet.deleteButtonKey));
          await tester.pumpAndSettle();
          await _tapAndFlush(
            tester,
            find.byKey(V3DeleteSavingConfirmSheet.confirmButtonKey),
          );
          expect(
            await tester.runAsync(() => env.db.getSavingGoalById('goal_ef')),
            isNull,
          );
          await _tapAndFlush(tester, find.text('Undo'));
          expect(
            await tester.runAsync(() => env.db.getSavingGoalById('goal_ef')),
            isNotNull,
          );
        });
      });
    });

    testWidgets('V3.14b: Edit goal carries Stop the ₹… a month and Close this '
        'goal above Delete; each asks with its words and Undo restores', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;
        final repo = env.container.read(savingsRepositoryProvider);
        late SavingMutationResult sip;
        await tester.runAsync(() async {
          sip = await repo.addSip(
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            amount: 5000,
            dueDay: 10,
            startsOn: '2026-09-10',
            goalRef: 'goal_goa',
            nowOverride: env.now,
          );
        });

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          Future<void> openGoa() async {
            unawaited(
              openEditGoal(
                hostContext,
                'goal_goa',
                toastHost: toastKey.currentState,
              ),
            );
            await _flushDbStreams(tester);
            await _scrollSheetTo(
              tester,
              find.byKey(V3GoalSheet.closeGoalLinkKey),
            );
          }

          await openGoa();
          final stop = find.byKey(V3GoalSheet.stopPutInLinkKey);
          final close = find.byKey(V3GoalSheet.closeGoalLinkKey);
          expect(
            find.textContaining('Stop the ₹5,000 a month', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Close this goal'), findsOneWidget);
          expect(tester.getTopLeft(stop).dy, lessThan(tester.getTopLeft(close).dy));

          // Stop the monthly put-in?: the goal's name and the two rows.
          await tester.tap(stop);
          await tester.pumpAndSettle();
          expect(find.text('STOP THE MONTHLY PUT-IN?'), findsOneWidget);
          expect(find.text('Stops'), findsOneWidget);
          expect(find.text('Stays in it'), findsOneWidget);
          expect(
            find.text('The goal date moves out. Start it again any time.'),
            findsOneWidget,
          );
          await tester.tap(find.byKey(V3StopSipConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
          expect(
            (await tester.runAsync(() => env.db.getSubscriptionById(sip.id)))!
                .isActive,
            isTrue,
          );
          await tester.tap(stop);
          await tester.pumpAndSettle();
          await _tapAndFlush(
            tester,
            find.byKey(V3StopSipConfirmSheet.confirmButtonKey),
          );
          expect(
            (await tester.runAsync(() => env.db.getSubscriptionById(sip.id)))!
                .isActive,
            isFalse,
          );
          await _tapAndFlush(tester, find.text('Undo'));
          expect(
            (await tester.runAsync(() => env.db.getSubscriptionById(sip.id)))!
                .isActive,
            isTrue,
          );
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();

          // Close this goal?: Keep going does nothing; Close goal closes; Undo.
          await openGoa();
          await tester.tap(find.byKey(V3GoalSheet.closeGoalLinkKey));
          await tester.pumpAndSettle();
          expect(find.text('CLOSE THIS GOAL?'), findsOneWidget);
          expect(find.text('Close goal'), findsOneWidget);
          expect(find.text('Keep going'), findsOneWidget);
          expect(
            find.textContaining(
              RegExp(r'^₹[\d,]+ stays in Savings\.$'),
              findRichText: true,
            ),
            findsOneWidget,
          );
          await tester.tap(find.byKey(V3CloseGoalConfirmSheet.keepKey));
          await tester.pumpAndSettle();
          expect(
            (await tester.runAsync(() => env.db.getSavingGoalById('goal_goa')))!
                .closedAt,
            isNull,
          );
          await tester.tap(find.byKey(V3GoalSheet.closeGoalLinkKey));
          await tester.pumpAndSettle();
          await _tapAndFlush(
            tester,
            find.byKey(V3CloseGoalConfirmSheet.confirmKey),
          );
          expect(
            (await tester.runAsync(() => env.db.getSavingGoalById('goal_goa')))!
                .closedAt,
            isNotNull,
          );
          expect(find.text('Goal closed'), findsOneWidget);
          await _tapAndFlush(tester, find.text('Undo'));
          expect(
            (await tester.runAsync(() => env.db.getSavingGoalById('goal_goa')))!
                .closedAt,
            isNull,
          );
          toastKey.currentState?.dismiss();
          await tester.pumpAndSettle();

          // A goal with nothing in it ('goal_ef'): no put-in link, and Close
          // this goal sits above the burnt Delete this goal.
          unawaited(
            openEditGoal(
              hostContext,
              'goal_ef',
              toastHost: toastKey.currentState,
            ),
          );
          await _flushDbStreams(tester);
          await _scrollSheetTo(tester, find.byKey(V3GoalSheet.deleteButtonKey));
          expect(find.byKey(V3GoalSheet.stopPutInLinkKey), findsNothing);
          expect(
            tester.getTopLeft(find.byKey(V3GoalSheet.closeGoalLinkKey)).dy,
            lessThan(
              tester.getTopLeft(find.byKey(V3GoalSheet.deleteButtonKey)).dy,
            ),
          );
          // Delete this goal? (NO-FRAME) names the goal.
          await tester.tap(find.byKey(V3GoalSheet.deleteButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('DELETE THIS GOAL?'), findsOneWidget);
          expect(find.textContaining('from Savings.'), findsOneWidget);
          await tester.tap(find.byKey(V3DeleteSavingConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
        });
      });
    });

    testWidgets('closing untouched sheet dismisses immediately; closing with typed input asks "Discard this?"', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await _withLiveEnv(tester, (env) async {
        final toastKey = GlobalKey<V3ToastHostState>();
        late BuildContext hostContext;

        await withClock(Clock.fixed(env.now), () async {
          await tester.pumpWidget(
            _buildTestHost(
              container: env.container,
              toastKey: toastKey,
              bodyBuilder: (ctx) {
                hostContext = ctx;
                return const SizedBox.expand();
              },
            ),
          );
          await _flushDbStreams(tester);

          // 1. Untouched closes immediately without Discard prompt.
          unawaited(openAddSaving(hostContext));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          expect(find.text('DISCARD THIS?'), findsNothing);
          expect(find.byType(V3SavingSheet), findsNothing);

          // 2. Typed Held with -> asks "Discard this?", Keep it preserves, Discard closes.
          unawaited(openAddSaving(hostContext));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3SavingSheet.heldWithInputKey),
            'Zerodha',
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          expect(find.text('DISCARD THIS?'), findsOneWidget);

          await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3SavingSheet), findsOneWidget);
          expect(find.text('Zerodha'), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3SavingSheet), findsNothing);
        });
      });
    });
  });

  group('+ picker repeatable saving row, 200% text at 320dp, and private text never logged (V3.6c items 5, 7, 8 & Rule 7)', () {
    testWidgets('+ picker "Add again" lists repeatable one-time saving (486:11897) and opens One-time prefilled', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final accountFixture = V3AccountFixtures.today();
      final savingEntry = LocalSavingEntry(
        id: 'sav_entry_ef',
        homeId: V3AccountFixture.homeId,
        kindKey: 'fixed_deposit',
        heldWith: 'SBI',
        amount: 5000,
        onDate: '2026-10-15',
        source: SavingEntrySource.oneTime.wireValue,
        accountRef: V3AccountFixture.bank7781Id,
        goalRef: 'goal_ef',
        putInBy: 'both',
        createdAt: DateTime.utc(2026, 10, 15),
        createdBy: V3AccountFixture.viewerUserId,
      );
      final efGoal = LocalSavingGoal(
        id: 'goal_ef',
        homeId: V3AccountFixture.homeId,
        name: 'Emergency fund',
        targetAmount: 300000,
        putInBy: 'both',
        isEmergencyFund: true,
        startedOn: '2026-01-15',
        createdAt: DateTime.utc(2026, 1, 15),
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 1, 15),
      );

      final customFixture = V3SavingsFixture(
        scenario: V3SavingsScenario.today,
        accountBase: accountFixture,
        kindRows: const <LocalSavingKind>[],
        goals: <LocalSavingGoal>[efGoal],
        plans: const <LocalSavingPlan>[],
        entries: <LocalSavingEntry>[savingEntry],
        values: const <LocalSavingValue>[],
        subscriptions: const <LocalSubscription>[],
        payments: const <LocalCommitmentPayment>[],
      );

      await withClock(Clock.fixed(accountFixture.now), () async {
        late BuildContext hostContext;
        await tester.pumpWidget(
          ProviderScope(
            overrides: customFixture.providerOverrides(),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        unawaited(V3AddFlow.show(hostContext));
        await tester.pumpAndSettle();

        final savingRepeatFinder = find.byKey(
          V3AddPickerSheet.repeatSavingRowKey('sav_entry_ef'),
        );
        expect(savingRepeatFinder, findsOneWidget);
        expect(find.text('Emergency fund'), findsOneWidget);
        expect(
          find.textContaining('Savings · both of you · Bank ··7781'),
          findsOneWidget,
        );
        expect(find.textContaining('Last ₹5,000'), findsOneWidget);

        await tester.tap(savingRepeatFinder);
        await tester.pumpAndSettle();

        expect(find.byType(V3SavingSheet), findsOneWidget);
        expect(find.text('One-time saving'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byKey(V3SavingSheet.heldWithInputKey))
              .controller!
              .text,
          'SBI',
        );
      });
    });

    testWidgets('renders SIP, One-time, New goal, and + New kind sheets at 320dp with 200% text scale and zero overflow', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = V3SavingsFixtures.today();
      for (final sheet in <Widget>[
        const V3SavingSheet(
          initialTab: V3SavingTab.sip,
          initialDraft: V3AddSavingDraft(
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            rawAmount: '10000',
            accountRef: 'bank_7781',
            goalId: 'g3',
          ),
        ),
        const V3SavingSheet(
          initialTab: V3SavingTab.oneTime,
          initialDraft: V3AddSavingDraft(
            kindKey: 'fixed_deposit',
            heldWith: 'SBI',
            rawAmount: '25000',
            accountRef: 'bank_7781',
            goalId: 'g1',
          ),
        ),
        const V3GoalSheet(
          initialDraft: V3AddGoalDraft(
            name: 'Europe trip',
            rawAmount: '300000',
            targetMonth: '2027-12',
          ),
        ),
        const V3NewSavingKindSheet(),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(2.0),
              ),
              child: MaterialApp(
                theme: CoveTheme.lightTheme,
                home: Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: sheet,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('private SIP text and rejected full folio numbers are never logged or emitted to outbox (Rule 7)', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const secretHeldWith = 'SECRET_BROKER_VAULT_91';
      const secretFundName = 'PRIVATE_ALPHA_FUND_XYZ';
      const rejectedFullFolio = '998877665544';

      final capturedLogs = <String>[];
      final previousDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) capturedLogs.add(message);
      };

      try {
        Object? caughtErr;
        try {
          sanitizeSavingFolioLast4(rejectedFullFolio);
        } catch (e) {
          caughtErr = e;
        }
        expect(caughtErr, isA<ArgumentError>());
        expect(caughtErr.toString(), isNot(contains(rejectedFullFolio)));

        await runZoned(
          () async {
            await _withLiveEnv(tester, (env) async {
              final toastKey = GlobalKey<V3ToastHostState>();
              late BuildContext hostContext;

              await withClock(Clock.fixed(env.now), () async {
                await tester.pumpWidget(
                  _buildTestHost(
                    container: env.container,
                    toastKey: toastKey,
                    bodyBuilder: (ctx) {
                      hostContext = ctx;
                      return const SizedBox.expand();
                    },
                  ),
                );
                await _flushDbStreams(tester);

                final outboxBefore = await tester.runAsync(
                  () => env.db.select(env.db.localOutboxEvents).get(),
                );

                String? privateSipId;
                unawaited(
                  openAddSaving(
                    hostContext,
                    isPrivate: true,
                    initialDraft: const V3AddSavingDraft(
                      kindKey: 'mutual_funds',
                      heldWith: secretHeldWith,
                      rawAmount: '7500',
                      fundName: secretFundName,
                      folio: '4455',
                    ),
                    toastHost: toastKey.currentState,
                  ).then((id) => privateSipId = id),
                );
                await tester.pumpAndSettle();

                // Enter rejected full folio in the folio sheet to ensure no log leak:
                await _scrollSheetTo(
                  tester,
                  find.byKey(V3SavingSheet.folioRowKey),
                );
                await tester.tap(find.byKey(V3SavingSheet.folioRowKey));
                await tester.pumpAndSettle();
                await tester.enterText(
                  find.byKey(V3SavingFolioSheet.inputFieldKey),
                  rejectedFullFolio,
                );
                await tester.pumpAndSettle();
                await tester.tap(
                  find.byKey(const ValueKey('v3_sheet_grabber')).last,
                );
                await tester.pumpAndSettle();

                await _scrollSheetTo(
                  tester,
                  find.byKey(V3SavingSheet.saveButtonKey),
                );
                await _tapAndFlush(
                  tester,
                  find.byKey(V3SavingSheet.saveButtonKey),
                );

                expect(privateSipId, isNotNull);

                final outboxAfter = await tester.runAsync(
                  () => env.db.select(env.db.localOutboxEvents).get(),
                );
                expect(outboxAfter!.length, outboxBefore!.length);
                for (final ev in outboxAfter) {
                  final enc = env.crypto.deserializeFromTransportString(
                    ev.encryptedPayload,
                  );
                  final plain = (await tester.runAsync(
                    () => env.crypto.decrypt(
                      payload: enc,
                      homeKey: env.homeKey,
                    ),
                  ))!;
                  expect(plain, isNot(contains(secretHeldWith)));
                  expect(plain, isNot(contains(secretFundName)));
                  expect(plain, isNot(contains(rejectedFullFolio)));
                }
              });
            });
          },
          zoneSpecification: ZoneSpecification(
            print: (_, _, _, String line) {
              capturedLogs.add(line);
            },
          ),
        );
      } finally {
        debugPrint = previousDebugPrint;
      }

      final joinedLogs = capturedLogs.join('\n');
      expect(joinedLogs, isNot(contains(secretHeldWith)));
      expect(joinedLogs, isNot(contains(secretFundName)));
      expect(joinedLogs, isNot(contains(rejectedFullFolio)));
    });
  });
}
