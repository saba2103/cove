import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v17.dart' as v17;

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

class _TestActivePartnerNotifier extends ActiveHomePartnerNotifier {
  final bool _hasPartner;
  _TestActivePartnerNotifier(this._hasPartner);

  @override
  bool build() => _hasPartner;
}

class _TestUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState _profile;
  _TestUserProfileNotifier(this._profile);

  @override
  UserProfileState build() => _profile;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

class _TestV3ShellFlag extends V3ShellFlagNotifier {
  final bool _enabled;
  _TestV3ShellFlag(this._enabled);

  @override
  bool build() => _enabled;
}

class _TestBudgetNotifier extends MonthlyBudgetNotifier {
  final double? _budget;
  _TestBudgetNotifier(this._budget);

  @override
  double? build() => _budget;
}

class _LiveSpendAccountsEnv {
  final AppDatabase db;
  final HomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  final SyncEngineImpl engine;
  final String homeId;
  final DateTime now;
  final List<Override> overrides;

  _LiveSpendAccountsEnv({
    required this.db,
    required this.keyStore,
    required this.crypto,
    required this.homeKey,
    required this.engine,
    required this.homeId,
    required this.now,
    required this.overrides,
  });

  static Future<_LiveSpendAccountsEnv> create({
    DateTime? now,
    bool hasPartner = true,
    String homeId = 'home_v3_5c',
    String userId = 'user_saba',
    String userName = 'Saba',
    String partnerUserId = 'user_ancy',
    String partnerName = 'Ancy',
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    final effectiveNow = now ?? DateTime(2026, 10, 21, 18, 30);

    await db.into(db.localHomes).insertOnConflictUpdate(
          LocalHomesCompanion.insert(
            id: homeId,
            name: 'Our Cove',
            currency: const Value('INR'),
            monthlyBudget: const Value(50000.0),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: userId,
          ),
        );

    final crypto = SodiumCryptoService();
    final homeKey = crypto.generateHomeKey();
    final keyStore = HomeKeyStore();
    await keyStore.saveKey(homeId, homeKey);

    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: eventStore,
      localStateStore: stateStore,
      encryptionService: crypto,
      keyStore: keyStore,
      getCurrentUserId: () => userId,
      getActiveHomeId: () => homeId,
    );

    final overrides = <Override>[
      v3ShellProvider.overrideWith(() => _TestV3ShellFlag(true)),
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier(homeId)),
      activeHomeProvider.overrideWithValue(
        AsyncData<LocalHome?>(
          LocalHome(
            id: homeId,
            name: 'Our Cove',
            currency: 'INR',
            monthlyBudget: 50000.0,
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: userId,
          ),
        ),
      ),
      activeHomeHasPartnerProvider
          .overrideWith(() => _TestActivePartnerNotifier(hasPartner)),
      monthlyBudgetProvider.overrideWith(() => _TestBudgetNotifier(50000.0)),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(
            id: userId,
            email: '$userId@cove.app',
            displayName: userName,
          ),
        ),
      ),
      userProfileProvider.overrideWith(
        () => _TestUserProfileNotifier(
          UserProfileState(
            displayName: userName,
            email: '$userId@cove.app',
          ),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(
            userId: partnerUserId,
            displayName: partnerName,
            hasCustomName: hasPartner,
          ),
        ),
      ),
      v3HomeHeaderProvider.overrideWithValue(
        V3HomeHeaderData(
          viewer: V3AvatarPerson(
            name: userName,
            imageProvider: kV3FixtureAvatarImage,
          ),
          partner: hasPartner
              ? V3AvatarPerson(
                  name: partnerName,
                  imageProvider: kV3FixtureAvatarImage,
                )
              : null,
          currentUserId: userId,
          partnerUserId: hasPartner ? partnerUserId : null,
        ),
      ),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        const AsyncData<List<LocalBudgetMonth>>(<LocalBudgetMonth>[]),
      ),
      activeHomeSubscriptionsProvider.overrideWithValue(
        const AsyncData<List<LocalSubscription>>(<LocalSubscription>[]),
      ),
      activeHomeCommitmentPaymentsProvider.overrideWithValue(
        const AsyncData<List<LocalCommitmentPayment>>(
          <LocalCommitmentPayment>[],
        ),
      ),
      activeHomeIncomesProvider.overrideWithValue(
        const AsyncData<List<LocalIncome>>(<LocalIncome>[]),
      ),
      activeHomeIncomeAmountsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeAmount>>(<LocalIncomeAmount>[]),
      ),
      activeHomeIncomeReceiptsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeReceipt>>(<LocalIncomeReceipt>[]),
      ),
      activeHomeMoneyDateMarksProvider.overrideWithValue(
        const AsyncData<List<LocalMoneyDateMark>>(<LocalMoneyDateMark>[]),
      ),
      activeHomePayAllocationsProvider.overrideWithValue(
        const AsyncData<List<LocalPayAllocation>>(<LocalPayAllocation>[]),
      ),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.account)
          .overrideWithValue(const <String>{}),
    ];

    return _LiveSpendAccountsEnv(
      db: db,
      keyStore: keyStore,
      crypto: crypto,
      homeKey: homeKey,
      engine: engine,
      homeId: homeId,
      now: effectiveNow,
      overrides: overrides,
    );
  }

  Future<List<LocalOutboxEvent>> getOutboxRows() {
    return (db.select(db.localOutboxEvents)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<Map<String, dynamic>> decryptOutboxRow(LocalOutboxEvent row) async {
    final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
    final plaintext = await crypto.decrypt(payload: enc, homeKey: homeKey);
    return jsonDecode(plaintext) as Map<String, dynamic>;
  }

  Future<void> dispose() async {
    await db.close();
  }
}

Future<void> _withLiveEnv(
  WidgetTester tester,
  Future<void> Function(_LiveSpendAccountsEnv env) body, {
  DateTime? now,
  bool hasPartner = true,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final env = (await tester.runAsync(
    () => _LiveSpendAccountsEnv.create(now: now, hasPartner: hasPartner),
  ))!;
  try {
    await body(env);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
  }
}

Widget _wrapApp({
  required List<Override> overrides,
  required Widget child,
  Key? scopeKey,
}) {
  return ProviderScope(
    key: scopeKey,
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: CoveTheme.lightTheme,
      home: V3ToastHost(
        child: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      ),
    ),
  );
}

Future<void> _applyEventAsSimulatedV17Receiver({
  required v17.DatabaseAtV17 db17,
  required String eventId,
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  final already = await (db17.select(db17.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (already != null) return;

  await db17.into(db17.localAppliedEvents).insertOnConflictUpdate(
        v17.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
        ),
      );

  switch (eventType) {
    case 'expense_logged':
    case 'expense_updated':
      final expId = payload['id'] as String?;
      if (expId == null) break;
      final expDate =
          DateTime.tryParse(payload['expense_date']?.toString() ?? '') ??
              timestamp;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localExpenses).insertOnConflictUpdate(
            v17.LocalExpensesCompanion.insert(
              id: expId,
              homeId: homeId,
              title: (payload['title'] as String?) ?? 'Spend',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              paidBy: (payload['paid_by'] as String?) ?? authorId,
              splitRatio: Value(
                (payload['split_ratio'] as num?)?.toDouble() ?? 0.5,
              ),
              expenseDate: expDate.toUtc().millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              paymentMethod: Value(payload['payment_method'] as String?),
              isTransfer:
                  Value((payload['is_transfer'] as bool? ?? false) ? 1 : 0),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
            ),
          );
      break;
    default:
      // Unknown v18 events (`account_added`, `account_updated`, ...) ignored cleanly.
      break;
  }
}

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('V3.5c — Pure maths: display labels, last-used card rule & filter', () {
    test(
      'resolveSpendPaidWithLabel shows Nickname ··last4 for active & stopped accounts and plain method otherwise',
      () {
        final fixture = V3AccountFixtures.today();
        final stoppedRegalia = fixture
            .accountById(V3AccountFixture.cardRegaliaId)!
            .copyWith(closedAt: Value(DateTime.utc(2026, 10, 21, 9, 0)));
        final accountsById = <String, LocalAccount>{
          for (final a in fixture.accounts) a.id: a,
          stoppedRegalia.id: stoppedRegalia,
        };

        final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
        final namdharis = fixture.expenses.firstWhere((e) => e.id == 's38');
        final unlinkedCard = fixture.expenses.firstWhere((e) => e.id == 's34');
        final upiSpend = fixture.expenses.firstWhere((e) => e.id == 's2');

        expect(
          resolveSpendPaidWithLabel(toit, accountsById: accountsById),
          'HDFC Regalia ··4821',
        );
        expect(
          resolveSpendPaidWithLabel(namdharis, accountsById: accountsById),
          'Bank ··7781',
        );
        expect(
          resolveSpendPaidWithLabel(unlinkedCard, accountsById: accountsById),
          'Card',
        );
        expect(
          resolveSpendPaidWithLabel(upiSpend, accountsById: accountsById),
          'UPI',
        );
      },
    );

    test(
      'resolveLastUsedCardIdForSpend preselects only when viewer used an active card last',
      () {
        final fixture = V3AccountFixtures.today();
        final regalia = fixture.accountById(V3AccountFixture.cardRegaliaId)!;
        final amex = fixture.accountById(V3AccountFixture.cardAmexId)!;

        LocalExpense makeSpend({
          required String id,
          required DateTime at,
          required String method,
          String? accountRef,
          String paidBy = V3AccountFixture.viewerUserId,
        }) {
          return LocalExpense(
            id: id,
            homeId: fixture.home.id,
            title: 'Test spend',
            amount: 500,
            currency: 'INR',
            paidBy: paidBy,
            splitRatio: 0.5,
            expenseDate: at,
            category: 'Groceries',
            paymentMethod: method,
            accountRef: accountRef,
            isTransfer: false,
            createdAt: at,
          );
        }

        // 1. Latest viewer spend used HDFC Regalia -> preselects Regalia
        expect(
          resolveLastUsedCardIdForSpend(
            expenses: <LocalExpense>[
              makeSpend(
                id: 'e1',
                at: DateTime(2026, 10, 20, 10, 0),
                method: 'upi',
              ),
              makeSpend(
                id: 'e2',
                at: DateTime(2026, 10, 21, 12, 0),
                method: 'card',
                accountRef: regalia.id,
              ),
            ],
            accounts: <LocalAccount>[regalia, amex],
            currentUserId: V3AccountFixture.viewerUserId,
          ),
          regalia.id,
        );

        // 2. Latest viewer spend used Cash after a card -> returns null (nothing else guessed)
        expect(
          resolveLastUsedCardIdForSpend(
            expenses: <LocalExpense>[
              makeSpend(
                id: 'e1',
                at: DateTime(2026, 10, 21, 12, 0),
                method: 'card',
                accountRef: regalia.id,
              ),
              makeSpend(
                id: 'e2',
                at: DateTime(2026, 10, 21, 14, 0),
                method: 'cash',
              ),
            ],
            accounts: <LocalAccount>[regalia, amex],
            currentUserId: V3AccountFixture.viewerUserId,
          ),
          isNull,
        );

        // 3. Latest viewer spend used Bank transfer -> returns null
        expect(
          resolveLastUsedCardIdForSpend(
            expenses: <LocalExpense>[
              makeSpend(
                id: 'e1',
                at: DateTime(2026, 10, 21, 15, 0),
                method: 'bank_transfer',
              ),
            ],
            accounts: <LocalAccount>[regalia, amex],
            currentUserId: V3AccountFixture.viewerUserId,
          ),
          isNull,
        );

        // 4. Latest viewer spend used a card that was subsequently stopped -> returns null
        final stoppedRegalia =
            regalia.copyWith(closedAt: Value(DateTime.utc(2026, 10, 21, 16, 0)));
        expect(
          resolveLastUsedCardIdForSpend(
            expenses: <LocalExpense>[
              makeSpend(
                id: 'e1',
                at: DateTime(2026, 10, 21, 12, 0),
                method: 'card',
                accountRef: regalia.id,
              ),
            ],
            accounts: <LocalAccount>[stoppedRegalia, amex],
            currentUserId: V3AccountFixture.viewerUserId,
          ),
          isNull,
        );
      },
    );

    test(
      'filterAndSearchSpends filters strictly by card accountRef vs plain method',
      () {
        final fixture = V3AccountFixtures.today();
        final accountsById = <String, LocalAccount>{
          for (final a in fixture.accounts) a.id: a,
        };

        // Filter by HDFC Regalia ··4821 (`k1`) in October 2026:
        // 9 linked October spends (`s5`, `s9`, `s10`, `s12`, `s19` from 3..12 Oct +
        // `s24`, `s25`, `s35`, `s37` from 14..21 Oct).
        // Unlinked card spend s34 (`Blinkit, milk and bread`, accountRef: null)
        // and other cards' spends (`s16`, `s21`, `s33`, `s36`) are NOT included.
        final regaliaMatches = filterAndSearchSpends(
          expenses: fixture.expenses,
          filter: const V3SpendFilter(accountId: V3AccountFixture.cardRegaliaId),
          viewedMonth: '2026-10',
          now: fixture.now,
          currentUserId: V3AccountFixture.viewerUserId,
          accountsById: accountsById,
        );
        expect(
          regaliaMatches.map((e) => e.id).toSet(),
          equals(<String>{
            's5',
            's9',
            's10',
            's12',
            's19',
            's24',
            's25',
            's35',
            's37',
          }),
        );
        expect(regaliaMatches.any((e) => e.id == 's34'), isFalse);
        expect(regaliaMatches.any((e) => e.id == 's16'), isFalse);

        // Filter by Bank ··7781 (`bank_7781`) in October 2026 -> s18 & s38
        final bankMatches = filterAndSearchSpends(
          expenses: fixture.expenses,
          filter: const V3SpendFilter(accountId: V3AccountFixture.bank7781Id),
          viewedMonth: '2026-10',
          now: fixture.now,
          currentUserId: V3AccountFixture.viewerUserId,
          accountsById: accountsById,
        );
        expect(
          bankMatches.map((e) => e.id).toSet(),
          equals(<String>{'s18', 's38'}),
        );

        // Filter by method ('cash') keeps exact Phase 2 behaviour
        final cashMatches = filterAndSearchSpends(
          expenses: fixture.expenses,
          filter: const V3SpendFilter(paymentMethod: 'cash'),
          viewedMonth: '2026-10',
          now: fixture.now,
          currentUserId: V3AccountFixture.viewerUserId,
          accountsById: accountsById,
        );
        expect(cashMatches, isNotEmpty);
        expect(cashMatches.every((e) => e.paymentMethod == 'cash'), isTrue);

        // With zero accounts, buildV3FilterPaymentOptions returns Phase 2 methods
        final phase2Opts = buildV3FilterPaymentOptions(
          expenses: V3SpendFixtures.today().expenses,
        );
        expect(
          phase2Opts.map((o) => o.label).toList(),
          equals(<String>['UPI', 'Cash', 'Card', 'Bank transfer']),
        );
      },
    );
  });

  group('V3.5c — Add a spend Step 2, + Add account, last-used rule & Same spend', () {
    testWidgets(
      'none-yet and bank-only cases keep plain Card chip and save paymentMethod card with null accountRef',
      (tester) async {
        await _withLiveEnv(tester, (env) async {
          // Seed one bank account (0 cards) to prove bank-only also keeps plain Card chip
          final container = ProviderContainer(overrides: env.overrides);
          addTearDown(container.dispose);
          await tester.runAsync(
            () => container.read(accountsControllerProvider).addAccount(
                  kind: AccountKind.bank,
                  nickname: 'Joint Bank',
                  last4: '7781',
                ),
          );

          String? savedId;
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '450',
                  amount: 450,
                  category: 'Groceries',
                ),
                onClose: (id) => savedId = id,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Plain Card chip stays alongside UPI, Cash, Bank transfer, + Add account
          expect(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.upi),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.card),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.cash),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(
                V3SpendPaymentMethod.bankTransfer,
              ),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(V3AddSpendStep2Sheet.addAccountChipKey),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.card),
            ),
          );
          await tester.pump();
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(savedId, isNotNull);
          final stored = await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(savedId!)))
                .getSingle(),
          );
          expect(stored!.paymentMethod, 'card');
          expect(stored.accountRef, isNull);
        });
      },
    );

    testWidgets(
      'tracked cards replace plain Card in frame order, + Add account creates & selects a card, and last-used rule holds',
      (tester) async {
        await _withLiveEnv(tester, (env) async {
          final setupContainer = ProviderContainer(overrides: env.overrides);
          addTearDown(setupContainer.dispose);
          final regaliaRes = (await tester.runAsync(
            () => setupContainer.read(accountsControllerProvider).addAccount(
                  kind: AccountKind.card,
                  nickname: 'HDFC Regalia',
                  last4: '4521',
                  statementDay: 12,
                ),
          ))!;
          final regaliaId = regaliaRes.accountId;

          final sharedScopeKey = GlobalKey();

          Future<String?> runStep2Session({
            required double amount,
            required String category,
            required Future<void> Function() interactBeforeSave,
          }) async {
            String? createdId;
            await tester.pumpWidget(
              _wrapApp(
                scopeKey: sharedScopeKey,
                overrides: env.overrides,
                child: V3AddSpendStep2Sheet(
                  key: UniqueKey(),
                  step1Draft: V3SpendStep1Draft(
                    rawAmount: amount.toInt().toString(),
                    amount: amount,
                    category: category,
                  ),
                  onClose: (id) => createdId = id,
                ),
              ),
            );
            await tester.pumpAndSettle();
            await interactBeforeSave();
            await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
            await tester.pumpAndSettle();
            return createdId;
          }

          // 1. Spend #1: plain Card chip is gone; UPI is selected by default;
          //    order is UPI -> HDFC Regalia ··4521 -> Cash -> Bank transfer -> + Add account.
          final id1 = await runStep2Session(
            amount: 842,
            category: 'Groceries',
            interactBeforeSave: () async {
              expect(
                find.byKey(
                  V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.card),
                ),
                findsNothing,
              );
              expect(find.text('HDFC Regalia ··4521'), findsOneWidget);

              final upiX = tester
                  .getTopLeft(
                    find.byKey(
                      V3AddSpendStep2Sheet.paymentChipKey(
                        V3SpendPaymentMethod.upi,
                      ),
                    ),
                  )
                  .dx;
              final cardX = tester
                  .getTopLeft(
                    find.byKey(V3AddSpendStep2Sheet.cardChipKey(regaliaId)),
                  )
                  .dx;
              expect(upiX, lessThan(cardX));

              // Tap HDFC Regalia ··4521
              await tester.tap(
                find.byKey(V3AddSpendStep2Sheet.cardChipKey(regaliaId)),
              );
              await tester.pump();
            },
          );

          final exp1 = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(id1!)))
                .getSingle(),
          ))!;
          expect(exp1.paymentMethod, 'card');
          expect(exp1.accountRef, regaliaId);

          // 2. Spend #2: because Spend #1 used HDFC Regalia ··4521, it is preselected!
          //    Tap "+ Add account" to add Axis Atlas ··8899 -> auto-selected & saved!
          String? atlasId;
          final id2 = await runStep2Session(
            amount: 620,
            category: 'Eating out',
            interactBeforeSave: () async {
              final regaliaChip = tester.widget<V3AccountChipItem>(
                find.byKey(V3AddSpendStep2Sheet.cardChipKey(regaliaId)),
              );
              expect(regaliaChip.entry.isSelected, isTrue);

              await tester.ensureVisible(
                find.byKey(V3AddSpendStep2Sheet.addAccountChipKey),
              );
              await tester.pumpAndSettle();
              await tester.tap(
                find.byKey(V3AddSpendStep2Sheet.addAccountChipKey),
              );
              await tester.pumpAndSettle();
              // V3.16g: the + asks "A card / An account" first.
              await tester.tap(find.text('A card'));
              await tester.pumpAndSettle();

              await tester.enterText(
                find.byKey(V3AccountSheet.nicknameInputKey),
                'Axis Atlas',
              );
              await tester.enterText(
                find.byKey(V3AccountSheet.last4InputKey),
                '8899',
              );
              await tester.pump();
              await tester.ensureVisible(
                find.byKey(V3AccountSheet.saveButtonKey),
              );
              await tester.pumpAndSettle();
              await tester.tap(find.byKey(V3AccountSheet.saveButtonKey));
              await tester.pumpAndSettle();

              final accounts = await tester.runAsync(
                () => env.db.getAccounts(env.homeId),
              );
              atlasId = accounts
                  !.firstWhere((a) => a.nickname == 'Axis Atlas')
                  .id;

              final atlasChip = tester.widget<V3AccountChipItem>(
                find.byKey(V3AddSpendStep2Sheet.cardChipKey(atlasId!)),
              );
              expect(atlasChip.entry.isSelected, isTrue);
            },
          );

          final exp2 = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(id2!)))
                .getSingle(),
          ))!;
          expect(exp2.paymentMethod, 'card');
          expect(exp2.accountRef, atlasId);

          // 3. Spend #3: Axis Atlas ··8899 is preselected; switch to Cash and save.
          await runStep2Session(
            amount: 300,
            category: 'Fuel',
            interactBeforeSave: () async {
              final atlasChip = tester.widget<V3AccountChipItem>(
                find.byKey(V3AddSpendStep2Sheet.cardChipKey(atlasId!)),
              );
              expect(atlasChip.entry.isSelected, isTrue);

              await tester.ensureVisible(
                find.byKey(
                  V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.cash),
                ),
              );
              await tester.pumpAndSettle();
              await tester.tap(
                find.byKey(
                  V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.cash),
                ),
              );
              await tester.pump();
            },
          );

          // 4. Spend #4: because Spend #3 used Cash (NOT a card), UPI is selected —
          //    Cash is NOT guessed and neither card is preselected!
          await tester.pumpWidget(
            _wrapApp(
              scopeKey: sharedScopeKey,
              overrides: env.overrides,
              child: V3AddSpendStep2Sheet(
                key: UniqueKey(),
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '250',
                  amount: 250,
                  category: 'Home',
                ),
                onClose: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          final upiChip = tester.widget<V3Chip>(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.upi),
            ),
          );
          final cashChip = tester.widget<V3Chip>(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.cash),
            ),
          );
          expect(upiChip.selected, isTrue);
          expect(cashChip.selected, isFalse);
        });
      },
    );

    testWidgets(
      'Same spend twice ("Add it again") and V3AddAgainSpendSheet both copy accountRef',
      (tester) async {
        await _withLiveEnv(tester, (env) async {
          final container = ProviderContainer(overrides: env.overrides);
          addTearDown(container.dispose);
          final cardRes = (await tester.runAsync(
            () => container.read(accountsControllerProvider).addAccount(
                  kind: AccountKind.card,
                  nickname: 'HDFC Regalia',
                  last4: '4521',
                  statementDay: 12,
                ),
          ))!;
          final cardId = cardRes.accountId;

          // Seed an existing spend today (`Toit`, ₹620)
          final firstId = (await tester.runAsync(
            () => container.read(expenseControllerProvider).logExpense(
                  title: 'Toit',
                  amount: 620,
                  currency: 'INR',
                  expenseDate: env.now.subtract(const Duration(hours: 2)),
                  paidBy: 'user_saba',
                  category: 'Eating out',
                  paymentMethod: 'upi',
                  visibility: ExpenseVisibility.shared,
                ),
          ))!;

          // 1. Add duplicate spend on Step 2 with HDFC Regalia ··4521 -> Same spend sheet -> Add it again
          String? dupSavedId;
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '620',
                  amount: 620,
                  category: 'Eating out',
                ),
                initialStep2Draft: V3SpendStep2Draft(
                  whose: V3SpendWhose.both,
                  paymentMethod: V3SpendPaymentMethod.card,
                  accountRef: cardId,
                  when: env.now,
                  note: 'Toit',
                ),
                onClose: (id) => dupSavedId = id,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('ADDED ALREADY?'), findsOneWidget);
          await tester.tap(find.text('Add it again'));
          await tester.pumpAndSettle();

          expect(dupSavedId, isNotNull);
          expect(dupSavedId, isNot(equals(firstId)));
          final dupRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(dupSavedId!)))
                .getSingle(),
          ))!;
          expect(dupRow.paymentMethod, 'card');
          expect(dupRow.accountRef, cardId);

          // 2. V3AddAgainSpendSheet displays linked card label and copies accountRef
          var closed = false;
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3AddAgainSpendSheet(
                sourceExpense: dupRow,
                initialRawAmount: '740',
                onClose: () => closed = true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.textContaining('HDFC Regalia ··4521'),
            findsOneWidget,
          );
          await tester.tap(find.byKey(V3AddAgainSpendSheet.saveButtonKey));
          await tester.pumpAndSettle();
          expect(closed, isTrue);

          final allRows = await tester.runAsync(
            () => env.db.select(env.db.localExpenses).get(),
          );
          final repeatedRow = allRows!.firstWhere((e) => e.amount == 740);
          expect(repeatedRow.paymentMethod, 'card');
          expect(repeatedRow.accountRef, cardId);
        });
      },
    );
  });

  group('V3.5c — Edit spend, old spends untouched, stopped-card & Search/Filter UI', () {
    testWidgets(
      'Edit spend links, switches, and unlinks cards; preserves old unlinked card spends; and shows stopped card name',
      (tester) async {
        await _withLiveEnv(tester, (env) async {
          final container = ProviderContainer(overrides: env.overrides);
          addTearDown(container.dispose);

          final cardARes = (await tester.runAsync(
            () => container.read(accountsControllerProvider).addAccount(
                  kind: AccountKind.card,
                  nickname: 'HDFC Regalia',
                  last4: '4521',
                  statementDay: 12,
                  nowOverride: DateTime.utc(2026, 10, 1, 9, 0),
                ),
          ))!;
          final cardAId = cardARes.accountId;
          final cardBRes = (await tester.runAsync(
            () => container.read(accountsControllerProvider).addAccount(
                  kind: AccountKind.card,
                  nickname: 'Amex',
                  last4: '1009',
                  statementDay: 18,
                  nowOverride: DateTime.utc(2026, 10, 1, 9, 5),
                ),
          ))!;
          final cardBId = cardBRes.accountId;

          // Seed an old unlinked 'card' spend (`accountRef == null`) and a UPI spend
          final oldCardSpendId = (await tester.runAsync(
            () => container.read(expenseControllerProvider).logExpense(
                  title: 'Old card dinner',
                  amount: 900,
                  currency: 'INR',
                  expenseDate: env.now.subtract(const Duration(days: 3)),
                  paidBy: 'user_saba',
                  category: 'Eating out',
                  paymentMethod: 'card',
                  visibility: ExpenseVisibility.shared,
                ),
          ))!;
          final targetSpendId = (await tester.runAsync(
            () => container.read(expenseControllerProvider).logExpense(
                  title: 'Toit',
                  amount: 620,
                  currency: 'INR',
                  expenseDate: env.now.subtract(const Duration(days: 1)),
                  paidBy: 'user_saba',
                  category: 'Eating out',
                  paymentMethod: 'upi',
                  visibility: ExpenseVisibility.shared,
                ),
          ))!;

          // Verify adding cards NEVER moved oldCardSpend automatically
          var oldRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(oldCardSpendId)))
                .getSingle(),
          ))!;
          expect(oldRow.accountRef, isNull);

          // 1. Opening V3EditSpendSheet on oldCardSpend keeps plain 'Card' selected
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3EditSpendSheet(
                expense: oldRow,
                onClose: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          final plainCardChip = tester.widget<V3Chip>(
            find.byKey(V3EditSpendSheet.paymentChipKey('card')),
          );
          expect(plainCardChip.selected, isTrue);

          // 2. Edit targetSpend from UPI -> HDFC Regalia ··4521
          var targetRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(targetSpendId)))
                .getSingle(),
          ))!;
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3EditSpendSheet(
                key: const ValueKey<String>('edit_1'),
                expense: targetRow,
                onClose: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(
            find.byKey(V3EditSpendSheet.cardChipKey(cardAId)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3EditSpendSheet.cardChipKey(cardAId)));
          await tester.pump();
          await tester.tap(find.byKey(V3EditSpendSheet.saveButtonKey));
          await tester.pumpAndSettle();

          targetRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(targetSpendId)))
                .getSingle(),
          ))!;
          expect(targetRow.paymentMethod, 'card');
          expect(targetRow.accountRef, cardAId);

          // 3. Stop HDFC Regalia ··4521 -> Spend detail AND Edit sheet still show HDFC Regalia ··4521!
          await tester.runAsync(
            () => container
                .read(accountsControllerProvider)
                .stopTrackingAccount(id: cardAId),
          );

          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3ItemSheetPreview(
                background: const SizedBox.expand(),
                page: V3SpendSheet.pageById(targetSpendId),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('HDFC Regalia ··4521'), findsOneWidget);

          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3EditSpendSheet(
                key: const ValueKey<String>('edit_stopped'),
                expense: targetRow,
                onClose: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          final stoppedChip = tester.widget<V3AccountChipItem>(
            find.byKey(V3EditSpendSheet.cardChipKey(cardAId)),
          );
          expect(stoppedChip.entry.isSelected, isTrue);
          expect(stoppedChip.entry.label, 'HDFC Regalia ··4521');

          // Switch from stopped Card A -> Amex ··1009, then save
          await tester.ensureVisible(
            find.byKey(V3EditSpendSheet.cardChipKey(cardBId)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3EditSpendSheet.cardChipKey(cardBId)));
          await tester.pump();
          await tester.tap(find.byKey(V3EditSpendSheet.saveButtonKey));
          await tester.pumpAndSettle();

          targetRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(targetSpendId)))
                .getSingle(),
          ))!;
          expect(targetRow.accountRef, cardBId);

          // 4. Unlink from Amex ··1009 -> Cash (`clearAccountRef: true`)
          await tester.pumpWidget(
            _wrapApp(
              overrides: env.overrides,
              child: V3EditSpendSheet(
                key: const ValueKey<String>('edit_unlink'),
                expense: targetRow,
                onClose: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(
            find.byKey(V3EditSpendSheet.paymentChipKey('cash')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3EditSpendSheet.paymentChipKey('cash')));
          await tester.pump();
          await tester.tap(find.byKey(V3EditSpendSheet.saveButtonKey));
          await tester.pumpAndSettle();

          targetRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(targetSpendId)))
                .getSingle(),
          ))!;
          expect(targetRow.paymentMethod, 'cash');
          expect(targetRow.accountRef, isNull);

          // Old unlinked card spend was never touched throughout
          oldRow = (await tester.runAsync(
            () => (env.db.select(env.db.localExpenses)
                  ..where((t) => t.id.equals(oldCardSpendId)))
                .getSingle(),
          ))!;
          expect(oldRow.paymentMethod, 'card');
          expect(oldRow.accountRef, isNull);
        });
      },
    );

    testWidgets(
      'Spends Search and Filter sheet list tracked cards/accounts, update Any account label, and show exact linked spends',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fixture = V3AccountFixtures.today();
        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: fixture.providerOverrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme,
                home: const V3SpendsSearchPage(
                  debounceDuration: Duration.zero,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Default dropdown says "Any account"
          expect(find.text('Any account'), findsOneWidget);

          // Open Filter spends via "Any account" dropdown
          await tester.ensureVisible(
            V3SpendsSearchPage.filterChipKey('payment').finder,
          );
          await tester.pumpAndSettle();
          await tester.tap(V3SpendsSearchPage.filterChipKey('payment').finder);
          await tester.pumpAndSettle();

          expect(find.text('Filter spends'), findsOneWidget);
          expect(find.text('HDFC Regalia ··4821'), findsWidgets);
          expect(find.text('Bank ··7781'), findsWidgets);

          final regaliaKey = V3SpendsFilterSheet.paymentChipKey(
            V3SpendPaymentFilterOption.accountFilterKey(
              V3AccountFixture.cardRegaliaId,
            ),
          );
          await tester.tap(find.byKey(regaliaKey));
          await tester.pump();

          // Live count button shows exact 9 linked October spends for HDFC Regalia
          expect(find.text('Show 9 spends'), findsOneWidget);

          await tester.ensureVisible(
            find.byKey(V3SpendsFilterSheet.showButtonKey),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3SpendsFilterSheet.showButtonKey));
          await tester.pumpAndSettle();

          // Dropdown chip on Search now shows "HDFC Regalia ··4821"
          expect(
            find.descendant(
              of: find.byKey(V3SpendsSearchPage.filterChipKey('payment')),
              matching: find.text('HDFC Regalia ··4821'),
            ),
            findsOneWidget,
          );
          // Summary shows 9 spends, Toit is visible, and unlinked card spend s34 is absent
          expect(find.textContaining('9 spends'), findsOneWidget);
          expect(find.text('Toit'), findsOneWidget);
          expect(find.text('Blinkit, milk and bread'), findsNothing);
        });
      },
    );
  });

  group('V3.5c — Outbox payload & schema-v17 receiver compatibility', () {
    test(
      'expense_logged and expense_updated carry account_ref; v17 receiver ignores account_ref cleanly and v17 updates preserve v18 accountRef',
      () async {
        final env = await _LiveSpendAccountsEnv.create();
        addTearDown(env.dispose);

        final container = ProviderContainer(overrides: env.overrides);
        addTearDown(container.dispose);

        final cardRes = await container
            .read(accountsControllerProvider)
            .addAccount(
              kind: AccountKind.card,
              nickname: 'HDFC Regalia',
              last4: '4521',
              statementDay: 12,
            );
        final cardId = cardRes.accountId;
        expect(cardId, isNotEmpty);

        // 1. Log spend linked to cardId
        final expId = await container.read(expenseControllerProvider).logExpense(
              title: 'Toit',
              amount: 620,
              currency: 'INR',
              expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
              paidBy: 'user_saba',
              category: 'Eating out',
              paymentMethod: 'card',
              accountRef: cardId,
              visibility: ExpenseVisibility.shared,
            );

        // 2. Update spend (amount change keeping cardId)
        await container.read(expenseControllerProvider).updateExpense(
              id: expId,
              title: 'Toit',
              amount: 680,
              currency: 'INR',
              expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
              paidBy: 'user_saba',
              category: 'Eating out',
              paymentMethod: 'card',
              accountRef: cardId,
              oldVisibility: ExpenseVisibility.shared,
              visibility: ExpenseVisibility.shared,
            );

        final outboxRows = await env.getOutboxRows();
        expect(
          outboxRows.map((r) => r.eventType).toList(),
          equals(<String>['account_added', 'expense_logged', 'expense_updated']),
        );

        final loggedPayload = await env.decryptOutboxRow(outboxRows[1]);
        expect(loggedPayload['payment_method'], 'card');
        expect(loggedPayload['account_ref'], cardId);

        final updatedPayload = await env.decryptOutboxRow(outboxRows[2]);
        expect(updatedPayload['amount'], 680.0);
        expect(updatedPayload['account_ref'], cardId);

        // 3. Replay all encrypted v18 outbox events onto a genuine schema-v17 SQLite DB
        final verifier = SchemaVerifier(GeneratedHelper());
        final schema17 = await verifier.schemaAt(17);
        final db17 = v17.DatabaseAtV17(schema17.newConnection());
        addTearDown(db17.close);

        await db17.into(db17.localHomes).insert(
              v17.LocalHomesCompanion.insert(
                id: env.homeId,
                name: 'Our Cove',
                createdAt:
                    DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
                createdBy: 'user_saba',
              ),
            );

        for (final row in outboxRows) {
          final decrypted = await env.decryptOutboxRow(row);
          await _applyEventAsSimulatedV17Receiver(
            db17: db17,
            eventId: row.id,
            homeId: row.homeId,
            eventType: row.eventType,
            payload: decrypted,
            timestamp: row.createdAt,
            authorId: 'user_saba',
          );
        }

        final v17Row = await (db17.select(db17.localExpenses)
              ..where((t) => t.id.equals(expId)))
            .getSingle();
        expect(v17Row.title, 'Toit');
        expect(v17Row.amount, 680.0);
        expect(v17Row.paymentMethod, 'card');

        // 4. Simulate the v17 partner editing title/amount (no `account_ref` or
        //    `account_ref_cleared` in payload) and syncing back to v18:
        final localStoreV18 = LocalStateStoreImpl(env.db);
        await localStoreV18.applyEvent(
          eventId: 'evt_from_v17_partner',
          homeId: env.homeId,
          eventType: 'expense_updated',
          payload: <String, dynamic>{
            'id': expId,
            'home_id': env.homeId,
            'title': 'Toit brewpub',
            'amount': 700.0,
            'currency': 'INR',
            'paid_by': 'user_saba',
            'split_ratio': 0.5,
            'expense_date': DateTime.utc(2026, 10, 20, 16, 10).toIso8601String(),
            'category': 'Eating out',
            'payment_method': 'card',
          },
          timestamp: DateTime.utc(2026, 10, 21, 19, 0),
          authorId: 'user_ancy',
        );

        final afterV17Edit = await (env.db.select(env.db.localExpenses)
              ..where((t) => t.id.equals(expId)))
            .getSingle();
        expect(afterV17Edit.title, 'Toit brewpub');
        expect(afterV17Edit.amount, 700.0);
        expect(afterV17Edit.accountRef, cardId);

        // 5. Unlinking on v18 emits `account_ref_cleared: true`
        await container.read(expenseControllerProvider).updateExpense(
              id: expId,
              title: 'Toit brewpub',
              amount: 700,
              currency: 'INR',
              expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
              paidBy: 'user_saba',
              category: 'Eating out',
              paymentMethod: 'upi',
              accountRef: null,
              clearAccountRef: true,
              oldVisibility: ExpenseVisibility.shared,
              visibility: ExpenseVisibility.shared,
            );

        final latestOutbox = (await env.getOutboxRows()).last;
        final unlinkedPayload = await env.decryptOutboxRow(latestOutbox);
        expect(unlinkedPayload['payment_method'], 'upi');
        expect(unlinkedPayload.containsKey('account_ref'), isFalse);
        expect(unlinkedPayload['account_ref_cleared'], isTrue);
      },
    );
  });
}

extension on ValueKey<String> {
  Finder get finder => find.byKey(this);
}
