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
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/money/money_providers.dart';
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


// =============================================================================
// V3.10e: edit and delete SIPs and investments from every row that lists them.
// =============================================================================

Finder _byKeyPrefix(String prefix) => find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(prefix),
    );

Future<void> _tapRow(WidgetTester tester, Finder row) async {
  if (row.evaluate().isEmpty) {
    // Page bodies are lazy slivers: scroll the top page until the row builds.
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
  }
  await Scrollable.ensureVisible(tester.element(row.first),
      duration: Duration.zero);
  await tester.pumpAndSettle();
  await tester.tap(row.first);
  await _flushDbStreams(tester);
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target),
      duration: Duration.zero);
  await tester.pumpAndSettle();
  await tester.tap(target);
}

/// Taps [row], expects the read-only detail with its pencil (V3.14e), opens
/// the form to find Delete at its end when [deletable], cancels, then closes
/// the detail ([inSheet]: it swapped in place, so ‹ back goes to the first
/// view).
Future<void> _expectDetailFrom(
  WidgetTester tester,
  Finder row, {
  required String caps,
  bool deletable = true,
  bool inSheet = false,
}) async {
  await _tapRow(tester, row);
  expect(find.byKey(V3SavingDetailSheet.sheetKey), findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(V3SavingDetailSheet.sheetKey),
      matching: find.text(caps),
    ),
    findsOneWidget,
  );
  expect(find.byKey(V3SavingDetailSheet.editButtonKey), findsOneWidget);
  // Change 34: the view carries no Delete; it is at the end of the form.
  expect(find.byKey(V3SavingSheet.deleteButtonKey), findsNothing);
  await tester.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
  await tester.pumpAndSettle();
  expect(
    find.byKey(V3SavingSheet.deleteButtonKey),
    deletable ? findsOneWidget : findsNothing,
  );
  await tester.tap(find.byKey(V3ItemSheet.cancelKey));
  await tester.pumpAndSettle();
  expect(find.byKey(V3SavingDetailSheet.sheetKey), findsOneWidget);
  await tester.tap(
    find.byKey(inSheet ? V3ItemSheet.backKey : V3ItemSheet.closeKey),
  );
  await tester.pumpAndSettle();
  expect(find.byKey(V3SavingDetailSheet.sheetKey), findsNothing);
}

/// Closes the item sheet on top (its top row scrolls with the sheet).
Future<void> _closeSheet(WidgetTester tester) async {
  await _tapVisible(tester, find.byKey(V3ItemSheet.closeKey));
  await tester.pumpAndSettle();
}

/// Adds a SIP (auto-debit from Bank ··7781, feeding Goa trip) and a one-time
/// fixed deposit for Goa trip through the Add sheets. Returns their ids.
Future<({String sipId, String oneTimeId})> _addThroughAddFlow(
  WidgetTester tester,
  BuildContext hostContext,
  GlobalKey<V3ToastHostState> toastKey,
) async {
  String? sipId;
  unawaited(
    openAddSaving(hostContext, toastHost: toastKey.currentState)
        .then((id) => sipId = id),
  );
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.heldWithInputKey));
  await tester.enterText(find.byKey(V3SavingSheet.heldWithInputKey), 'Groww');
  await tester.enterText(find.byKey(V3SavingSheet.amountInputKey), '10000');
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.autoDebitChipKey));
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.paysFromRowKey));
  await tester.tap(find.byKey(V3SavingSheet.paysFromRowKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(V3PaysFromRow.accountKey('bank_7781')));
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.goalRowKey));
  await tester.tap(find.byKey(V3SavingSheet.goalRowKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(V3PickerRows.rowKey('Goa trip')));
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
  await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));
  toastKey.currentState?.dismiss();
  await tester.pumpAndSettle();

  String? oneTimeId;
  unawaited(
    openAddSaving(
      hostContext,
      tab: V3SavingTab.oneTime,
      initialDraft: const V3AddSavingDraft(kindKey: 'fixed_deposit'),
      toastHost: toastKey.currentState,
    ).then((id) => oneTimeId = id),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(V3SavingSheet.amountInputKey), '25000');
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.goalRowKey));
  await tester.tap(find.byKey(V3SavingSheet.goalRowKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(V3PickerRows.rowKey('Goa trip')));
  await tester.pumpAndSettle();
  await _scrollSheetTo(tester, find.byKey(V3SavingSheet.saveButtonKey));
  await _tapAndFlush(tester, find.byKey(V3SavingSheet.saveButtonKey));
  toastKey.currentState?.dismiss();
  await tester.pumpAndSettle();

  expect(sipId, isNotNull);
  expect(oneTimeId, isNotNull);
  return (sipId: sipId!, oneTimeId: oneTimeId!);
}

/// Runs a repository write the way the sheets do (in the app's zone), then
/// lets the database streams settle.
Future<void> _inApp(WidgetTester tester, Future<Object?> write) async {
  var done = false;
  unawaited(write.then((_) => done = true));
  for (var i = 0; i < 20 && !done; i++) {
    await _flushDbStreams(tester);
  }
  expect(done, isTrue);
}

Future<void> _popPage(WidgetTester tester, BuildContext hostContext) async {
  Navigator.of(hostContext).pop();
  await tester.pumpAndSettle();
}

Widget _hotHost(_LiveSavingTestEnv env, GlobalKey<V3ToastHostState> toastKey,
    void Function(BuildContext) onContext) {
  return _buildTestHost(
    container: env.container,
    toastKey: toastKey,
    bodyBuilder: (ctx) {
      onContext(ctx);
      return Consumer(
        builder: (_, ref, _) {
          // Keep the totals the test reads hot.
          ref.watch(v3BankAutoDebitsProvider('bank_7781'));
          ref.watch(v3PortfolioSummaryProvider);
          ref.watch(v3CurrentMonthSavingsProvider);
          ref.watch(v3ComingUpSummaryProvider);
          ref.watch(v3SavingGoalReadModelsProvider);
          return const SizedBox.expand();
        },
      );
    },
  );
}

int _goalPutInPaise(_LiveSavingTestEnv env) => env.container
    .read(v3SavingGoalReadModelsProvider)
    .firstWhere((g) => g.goal.id == 'goal_goa')
    .netPutInPaise;

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
  });

  testWidgets('a SIP and a one-time saving added through Add reach Edit and Delete from Savings, kind pages, the Goal page and the bank page', (tester) async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(const Size(393, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _withLiveEnv(tester, (env) async {
      final toastKey = GlobalKey<V3ToastHostState>();
      late BuildContext hostContext;
      await withClock(Clock.fixed(env.now), () async {
        await tester.pumpWidget(_hotHost(env, toastKey, (c) => hostContext = c));
        await _flushDbStreams(tester);
        final ids = await _addThroughAddFlow(tester, hostContext, toastKey);

        // 1. Savings page: Coming up (the SIP) and History (the one-time).
        unawaited(V3SavingsPage.push(hostContext, hasBottomNav: false));
        await _flushDbStreams(tester);
        await _expectDetailFrom(
          tester,
          _byKeyPrefix('v3_savings_coming_up_${ids.sipId}_'),
          caps: 'SIP',
        );
        await _expectDetailFrom(
          tester,
          find.byKey(V3SavingsPage.historyRowKey(ids.oneTimeId)),
          caps: 'ONE-TIME',
        );
        await _popPage(tester, hostContext);

        // 2. Holdings (V3.14e sheets): Mutual funds lists the SIP, Fixed
        //    deposit the saving; each opens in place with ‹ back.
        unawaited(V3HoldingItem.open(hostContext, 'mutual_funds'));
        await _flushDbStreams(tester);
        await _expectDetailFrom(
          tester,
          _byKeyPrefix('v3_kind_coming_up_${ids.sipId}_'),
          caps: 'SIP',
          inSheet: true,
        );
        await _closeSheet(tester);
        unawaited(V3HoldingItem.open(hostContext, 'fixed_deposit'));
        await _flushDbStreams(tester);
        await _expectDetailFrom(
          tester,
          find.byKey(V3HoldingView.historyRowKey(ids.oneTimeId)),
          caps: 'ONE-TIME',
          inSheet: true,
        );
        await _closeSheet(tester);

        // 3. Goal sheet: the one-time row opens its detail in place; the
        //    Details rows are read only (change 27).
        unawaited(V3GoalItem.open(hostContext, 'goal_goa'));
        await _flushDbStreams(tester);
        await _expectDetailFrom(
          tester,
          find.byKey(V3GoalView.entryRowKey(ids.oneTimeId)),
          caps: 'ONE-TIME',
          inSheet: true,
        );
        await _tapRow(tester, find.byKey(V3GoalView.detailRowKey('Category')));
        expect(find.byKey(V3SavingSheet.sheetKey), findsNothing);
        await _closeSheet(tester);

        // 4. Bank sheet: the SIP's auto-debit row opens in place.
        unawaited(V3AccountItem.open(hostContext, 'bank_7781'));
        await _flushDbStreams(tester);
        await _expectDetailFrom(
          tester,
          find.byKey(V3BankAccountView.autoDebitRowKey(ids.sipId)),
          caps: 'SIP',
          inSheet: true,
        );
        await _closeSheet(tester);
      });
    });
  });

  testWidgets('Edit from the detail updates the SIP everywhere: amount, day, kind and account reach Savings, the bank page and Money', (tester) async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(const Size(393, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _withLiveEnv(tester, (env) async {
      final toastKey = GlobalKey<V3ToastHostState>();
      late BuildContext hostContext;
      await withClock(Clock.fixed(env.now), () async {
        await tester.pumpWidget(_hotHost(env, toastKey, (c) => hostContext = c));
        await _flushDbStreams(tester);
        final ids = await _addThroughAddFlow(tester, hostContext, toastKey);
        final repo = env.container.read(savingsRepositoryProvider);

        int bankSipPaise() => env.container
            .read(v3BankAutoDebitsProvider('bank_7781'))!
            .autoDebits
            .firstWhere((a) => a.subscription.id == ids.sipId)
            .amountPaise;
        expect(bankSipPaise(), 1000000);

        // Day, kind and account (the same editSip the sheet calls).
        await _inApp(tester, repo.editSip(
              subscriptionId: ids.sipId,
              dueDay: 28,
              startsOn: '2026-10-28',
              kindKey: 'gold',
              nowOverride: env.now.add(const Duration(minutes: 5)),
            ));
        await _flushDbStreams(tester);
        final edited = env.container.read(v3SavingSipByIdProvider(ids.sipId))!;
        expect(edited.dueDay, 28);
        expect(edited.kindKey, 'gold');
        expect(
          env.container
              .read(v3ComingUpSummaryProvider)
              .displayItems
              .firstWhere((i) => i.sip.subscriptionId == ids.sipId)
              .dueOn
              .endsWith('-28'),
          isTrue,
        );
        await _inApp(tester, repo.editSip(
              subscriptionId: ids.sipId,
              clearAccountRef: true,
              nowOverride: env.now.add(const Duration(minutes: 6)),
            ));
        await _flushDbStreams(tester);
        expect(
          env.container
              .read(v3BankAutoDebitsProvider('bank_7781'))!
              .autoDebits
              .any((a) => a.subscription.id == ids.sipId),
          isFalse,
          reason: 'off the bank page once it is not paid from it',
        );
        await _inApp(tester, repo.editSip(
              subscriptionId: ids.sipId,
              accountRef: 'bank_7781',
              nowOverride: env.now.add(const Duration(minutes: 7)),
            ));
        await _flushDbStreams(tester);
        expect(bankSipPaise(), 1000000);

        // Amount through the UI: detail -> Edit -> Save changes.
        unawaited(openSavingDetail(hostContext, ids.sipId));
        await _flushDbStreams(tester);
        await _tapVisible(tester, find.byKey(V3SavingDetailSheet.editButtonKey));
        await _flushDbStreams(tester);
        expect(find.text('Edit SIP'), findsOneWidget);
        await tester.enterText(find.byKey(V3SavingSheet.amountInputKey), '12000');
        await tester.pumpAndSettle();
        await _tapAndFlush(tester, find.byKey(V3ItemSheet.saveKey));
        expect(find.text('Saved changes'), findsOneWidget);
        expect(find.byKey(V3SavingDetailSheet.sheetKey), findsOneWidget);
        await _closeSheet(tester);
        expect(env.container.read(v3SavingSipByIdProvider(ids.sipId))!.amount,
            12000);
        expect(bankSipPaise(), 1200000);
        expect(
          env.container
              .read(v3ComingUpSummaryProvider)
              .displayItems
              .firstWhere((i) => i.sip.subscriptionId == ids.sipId)
              .amount,
          12000,
        );

        // The one-time amount reaches the portfolio and the goal.
        final before = env.container.read(v3PortfolioSummaryProvider).putInPaise;
        final goalBefore = _goalPutInPaise(env);
        unawaited(openSavingDetail(hostContext, ids.oneTimeId));
        await _flushDbStreams(tester);
        await _tapVisible(tester, find.byKey(V3SavingDetailSheet.editButtonKey));
        await _flushDbStreams(tester);
        expect(find.text('Edit one-time saving'), findsOneWidget);
        await tester.enterText(find.byKey(V3SavingSheet.amountInputKey), '30000');
        await tester.pumpAndSettle();
        await _tapAndFlush(tester, find.byKey(V3ItemSheet.saveKey));
        expect(env.container.read(v3PortfolioSummaryProvider).putInPaise,
            before + 500000);
        expect(_goalPutInPaise(env), goalBefore + 500000);
      });
    });
  });

  testWidgets('Delete with confirm and Undo; deleting a SIP that fed a goal keeps its put-ins in Savings and the goal', (tester) async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(const Size(393, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _withLiveEnv(tester, (env) async {
      final toastKey = GlobalKey<V3ToastHostState>();
      late BuildContext hostContext;
      await withClock(Clock.fixed(env.now), () async {
        await tester.pumpWidget(_hotHost(env, toastKey, (c) => hostContext = c));
        await _flushDbStreams(tester);
        final ids = await _addThroughAddFlow(tester, hostContext, toastKey);
        final repo = env.container.read(savingsRepositoryProvider);
        final sip = env.container.read(v3SavingSipByIdProvider(ids.sipId))!;
        await tester.runAsync(() => repo.recordSipInstalmentPutIn(
              subscriptionId: ids.sipId,
              dueOn: sip.startsOn,
              paidOn: '2026-10-21',
              nowOverride: env.now.add(const Duration(minutes: 1)),
            ));
        await _flushDbStreams(tester);
        final portfolio = env.container.read(v3PortfolioSummaryProvider).putInPaise;
        final goal = _goalPutInPaise(env);

        // One-time: pencil -> Delete -> confirm -> toast -> Undo.
        unawaited(openSavingDetail(hostContext, ids.oneTimeId));
        await _flushDbStreams(tester);
        await _tapVisible(tester, find.byKey(V3SavingDetailSheet.editButtonKey));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byKey(V3SavingSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('DELETE THIS SAVING?'), findsOneWidget);
        await _tapAndFlush(tester, find.byKey(V3DeleteSavingConfirmSheet.confirmButtonKey));
        expect(find.byKey(V3SavingDetailSheet.sheetKey), findsNothing);
        expect(find.text('Saving deleted'), findsOneWidget);
        expect(env.container.read(v3PortfolioSummaryProvider).putInPaise,
            portfolio - 2500000);
        await _tapAndFlush(tester, find.text('Undo'));
        await _flushDbStreams(tester);
        expect(env.container.read(v3PortfolioSummaryProvider).putInPaise,
            portfolio);

        // Keep it closes the confirm and deletes nothing.
        unawaited(openSavingDetail(hostContext, ids.sipId));
        await _flushDbStreams(tester);
        await _tapVisible(tester, find.byKey(V3SavingDetailSheet.editButtonKey));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byKey(V3SavingSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.text('DELETE THIS SIP?'), findsOneWidget);
        expect(find.text('What it put in stays in Savings and in Goa trip.'),
            findsOneWidget);
        await tester.tap(find.byKey(V3DeleteSavingConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(env.container.read(v3SavingSipByIdProvider(ids.sipId)), isNotNull);

        // SIP with a put-in, feeding Goa trip: Delete.
        await _tapVisible(tester, find.byKey(V3SavingSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        await _tapAndFlush(tester, find.byKey(V3DeleteSavingConfirmSheet.confirmButtonKey));
        expect(find.text('SIP deleted'), findsOneWidget);
        expect(env.container.read(v3SavingSipByIdProvider(ids.sipId)), isNull);
        expect(
          env.container
              .read(v3BankAutoDebitsProvider('bank_7781'))!
              .autoDebits
              .any((a) => a.subscription.id == ids.sipId),
          isFalse,
        );
        expect(env.container.read(v3PortfolioSummaryProvider).putInPaise,
            portfolio, reason: 'its put-in stays in Savings');
        expect(_goalPutInPaise(env), goal, reason: 'and in the goal it fed');

        // Undo brings the SIP back.
        await _tapAndFlush(tester, find.text('Undo'));
        await _flushDbStreams(tester);
        expect(env.container.read(v3SavingSipByIdProvider(ids.sipId)), isNotNull);
      });
    });
  });

  testWidgets('the detail at 200 percent text on 320 wide: no overflow, read top to bottom', (tester) async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(const Size(320, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _withLiveEnv(tester, (env) async {
      final toastKey = GlobalKey<V3ToastHostState>();
      late BuildContext hostContext;
      final semantics = tester.ensureSemantics();
      await withClock(Clock.fixed(env.now), () async {
        await tester.pumpWidget(MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 780),
            textScaler: TextScaler.linear(2.0),
          ),
          child: _hotHost(env, toastKey, (c) => hostContext = c),
        ));
        await _flushDbStreams(tester);
        final sip = await tester.runAsync(() => env.container
            .read(savingsRepositoryProvider)
            .addOneTimeSaving(
              kindKey: 'gold',
              heldWith: 'Digital gold, coins',
              amount: 7500,
              onDate: '2026-10-20',
              goalRef: 'goal_goa',
              nowOverride: env.now,
            ));
        await _flushDbStreams(tester);
        unawaited(openSavingDetail(hostContext, sip!.id));
        await _flushDbStreams(tester);
        expect(tester.takeException(), isNull);

        final title = tester.getRect(find.text('Goa trip').first);
        final amountRow = tester.getRect(
            find.byKey(V3SavingDetailSheet.rowKey('Amount')));
        final edit = tester.getRect(find.byKey(V3SavingDetailSheet.editButtonKey));
        expect(edit.top, lessThan(title.top));
        expect(title.top, lessThan(amountRow.top));
        expect(edit.height, greaterThanOrEqualTo(44));
        // The form at 200%: Delete is reachable at its end.
        await tester.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3SavingSheet.deleteButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _tapVisible(tester, find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3SavingDetailSheet.rowKey('Amount'))),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(find
              .descendant(
                of: find.byKey(V3SavingDetailSheet.rowKey('Amount')),
                matching: find.byType(Semantics),
              )
              .first),
          isSemantics(label: 'Amount, ₹7,500'),
        );
        expect(tester.takeException(), isNull);
      });
      semantics.dispose();
    });
  });
}
