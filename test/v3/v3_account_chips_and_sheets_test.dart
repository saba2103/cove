import 'dart:async';

import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add_picker_sheet.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/gallery/v3_gallery_screen.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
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

class _TestActivePartnerNotifier extends ActiveHomePartnerNotifier {
  final bool _hasPartner;
  _TestActivePartnerNotifier(this._hasPartner);

  @override
  bool build() => _hasPartner;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

class _LiveAccountsTestEnv {
  final AppDatabase db;
  final HomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  final List<Override> overrides;

  _LiveAccountsTestEnv({
    required this.db,
    required this.keyStore,
    required this.crypto,
    required this.homeKey,
    required this.overrides,
  });

  static Future<_LiveAccountsTestEnv> create({
    DateTime? now,
    bool hasPartner = true,
    String homeId = 'home_1',
    String userId = 'user_saba',
    String userName = 'Saba',
    String partnerUserId = 'user_ancy',
    String partnerName = 'Ancy',
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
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

    final effectiveNow = now ?? DateTime(2026, 10, 21, 18, 30);

    final overrides = <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier(homeId)),
      activeHomeHasPartnerProvider
          .overrideWith(() => _TestActivePartnerNotifier(hasPartner)),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(
            id: userId,
            email: '$userId@cove.app',
            displayName: userName,
          ),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(
            userId: partnerUserId,
            displayName: partnerName,
          ),
        ),
      ),
    ];

    return _LiveAccountsTestEnv(
      db: db,
      keyStore: keyStore,
      crypto: crypto,
      homeKey: homeKey,
      overrides: overrides,
    );
  }

  Future<String> decryptOutboxRow(LocalOutboxEvent row) async {
    final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
    return crypto.decrypt(payload: enc, homeKey: homeKey);
  }

  Future<void> dispose() async {
    await db.close();
  }
}

/// Runs [body] with a live in-memory Drift [AppDatabase] and cleanly unmounts
/// `ProviderScope` + flushes Drift's `Duration.zero` stream-close timer while
/// still inside `FakeAsync` before closing SQLite.
Future<void> _withLiveEnv(
  WidgetTester tester,
  Future<void> Function(_LiveAccountsTestEnv env) body, {
  DateTime? now,
  bool hasPartner = true,
}) async {
  final env = (await tester.runAsync(
    () => _LiveAccountsTestEnv.create(now: now, hasPartner: hasPartner),
  ))!;
  try {
    await body(env);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
  }
}

Future<void> _tapVisibleAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pumpAndSettle();
}

class _ChipsStatefulHarness extends StatefulWidget {
  final AccountChipPlace place;

  const _ChipsStatefulHarness({
    required this.place,
  });

  @override
  State<_ChipsStatefulHarness> createState() => _ChipsStatefulHarnessState();
}

class _ChipsStatefulHarnessState extends State<_ChipsStatefulHarness> {
  final GlobalKey<V3ToastHostState> toastHostKey =
      GlobalKey<V3ToastHostState>();
  String? selectedId;

  @override
  Widget build(BuildContext context) {
    return V3ToastHost(
      key: toastHostKey,
      child: Scaffold(
        backgroundColor: V3Colors.bg,
        body: Padding(
          padding: const EdgeInsets.all(V3Space.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('SELECTED:${selectedId ?? "none"}'),
              const SizedBox(height: V3Space.md),
              V3AccountChips(
                place: widget.place,
                selectedAccountId: selectedId,
                onSelected: (next) => setState(() => selectedId = next),
                toastHost: toastHostKey.currentState,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _wrapWithApp({
  required List<Override> overrides,
  required Widget home,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: CoveTheme.lightTheme.copyWith(
        scaffoldBackgroundColor: V3Colors.bg,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
  });

  setUp(() {
    PartnerProfileNotifier.resetCache();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3Sheet.resetTestState();
  });

  // ===========================================================================
  // 1. V3AccountChips — places, deduplication, 36dp height, 200% wrap & a11y
  // ===========================================================================
  group('V3AccountChips — places, formatting, 200% text & semantics', () {
    testWidgets(
      'renders the right label and eligible account kinds for each AccountChipPlace',
      (tester) async {
        await loadV3GoldenAssets(tester);
        final fixture = V3AccountFixtures.today();

        // 1. Spend (`PAID WITH`): cards first, then banks, plus `+ Add account`.
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: fixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(
                  place: AccountChipPlace.spend,
                  selectedAccountId: V3AccountFixture.bank7781Id,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('HDFC Regalia ··4821'), findsOneWidget);
        expect(find.text('Amex ··1009'), findsOneWidget);
        expect(find.text('Bank ··7781'), findsOneWidget);
        expect(find.text('Bank ··2290'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);

        // Cards appear above/before banks in Spend order:
        final regaliaPos = tester.getTopLeft(find.text('HDFC Regalia ··4821'));
        final bankPos = tester.getTopLeft(find.text('Bank ··7781'));
        expect(
          regaliaPos.dy < bankPos.dy ||
              (regaliaPos.dy == bankPos.dy && regaliaPos.dx < bankPos.dx),
          isTrue,
        );

        // 2. Auto-debit bill (`PAID WITH` / banks only):
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: fixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(place: AccountChipPlace.autoBill),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('Bank ··7781'), findsOneWidget);
        expect(find.text('Bank ··2290'), findsOneWidget);
        expect(find.text('HDFC Regalia ··4821'), findsNothing);
        expect(find.text('+ Add account'), findsOneWidget);

        // 3. Bank loan (`PAID FROM` / banks only):
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: fixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(place: AccountChipPlace.bankLoan),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PAID FROM'), findsOneWidget);
        expect(find.text('Bank ··7781'), findsOneWidget);
        expect(find.text('HDFC Regalia ··4821'), findsNothing);
        expect(find.text('+ Add account'), findsOneWidget);

        // 4. Income (`GOES INTO` / banks only):
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: fixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(place: AccountChipPlace.income),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('GOES INTO'), findsOneWidget);
        expect(find.text('Bank ··7781'), findsOneWidget);
        expect(find.text('Bank ··2290'), findsOneWidget);
        expect(find.text('HDFC Regalia ··4821'), findsNothing);
        expect(find.text('+ Add account'), findsOneWidget);

        // 5. Card EMI (`CARD` / cards only):
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: fixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(place: AccountChipPlace.cardEmi),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('CARD'), findsOneWidget);
        expect(find.text('HDFC Regalia ··4821'), findsOneWidget);
        expect(find.text('Amex ··1009'), findsOneWidget);
        expect(find.text('Bank ··7781'), findsNothing);
        expect(find.text('+ Add account'), findsOneWidget);

        // 6. None yet (`V3AccountFixtures.none`): shows ONLY `+ Add account`:
        final noneFixture = V3AccountFixtures.none();
        await tester.pumpWidget(
          _wrapWithApp(
            overrides: noneFixture.providerOverrides(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(V3Space.pageMargin),
                child: V3AccountChips(place: AccountChipPlace.spend),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);
        expect(find.byType(V3AccountChipItem), findsNothing);
      },
    );

    testWidgets(
      'deduplicates nickname ending in last4, enforces 36dp visual height / >=44dp hit target, wraps at 200% text on 320dp, and announces "Bank, ending 7781, selected"',
      (tester) async {
        await loadV3GoldenAssets(tester);
        final semHandle = tester.ensureSemantics();
        try {
          final anchor = DateTime.utc(2026, 6, 1);
          final accounts = <LocalAccount>[
            LocalAccount(
              id: 'b_7781',
              homeId: 'home_1',
              kind: 'bank',
              nickname: 'Bank 7781',
              last4: '7781',
              ownerUserId: 'user_saba',
              topUpDay: 28,
              createdAt: anchor,
              createdBy: 'user_saba',
              updatedAt: anchor,
            ),
            LocalAccount(
              id: 'c_4521',
              homeId: 'home_1',
              kind: 'card',
              nickname: 'HDFC Regalia ··4521',
              last4: '4521',
              ownerUserId: 'user_saba',
              statementDay: 12,
              topUpDay: 28,
              createdAt: anchor,
              createdBy: 'user_saba',
              updatedAt: anchor,
            ),
            LocalAccount(
              id: 'c_long',
              homeId: 'home_1',
              kind: 'card',
              nickname:
                  'Very Long Household Travel Rewards Platinum Credit Card',
              last4: '9012',
              ownerUserId: 'user_saba',
              statementDay: 15,
              topUpDay: 28,
              createdAt: anchor,
              createdBy: 'user_saba',
              updatedAt: anchor,
            ),
          ];

          await tester.binding.setSurfaceSize(const Size(320, 780));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            _wrapWithApp(
              overrides: V3AccountFixtures.none().providerOverrides(),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(V3Space.pageMargin),
                  child: V3AccountChips(
                    place: AccountChipPlace.spend,
                    accountsOverride: accounts,
                    selectedAccountId: 'b_7781',
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Bank ··7781'), findsOneWidget);
          expect(find.text('Bank 7781 ··7781'), findsNothing);
          expect(find.text('HDFC Regalia ··4521'), findsOneWidget);
          expect(find.text('HDFC Regalia ··4521 ··4521'), findsNothing);

          final bankChipSize = tester.getSize(
            find.byKey(V3AccountChips.accountChipKey('b_7781')),
          );
          expect(bankChipSize.height, greaterThanOrEqualTo(44.0));
          expect(bankChipSize.width, greaterThanOrEqualTo(44.0));

          final addChipSize =
              tester.getSize(find.byKey(V3AccountChips.addAccountChipKey));
          expect(addChipSize.height, greaterThanOrEqualTo(44.0));
          expect(addChipSize.width, greaterThanOrEqualTo(44.0));

          expect(
            tester.getSemantics(
              find.byKey(V3AccountChips.accountChipKey('b_7781')),
            ),
            matchesSemantics(
              isButton: true,
              isSelected: true,
              hasSelectedState: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              label: 'Bank, ending 7781, selected',
            ),
          );
          expect(
            tester.getSemantics(
              find.byKey(V3AccountChips.accountChipKey('c_4521')),
            ),
            matchesSemantics(
              isButton: true,
              isSelected: false,
              hasSelectedState: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              label: 'HDFC Regalia, ending 4521',
            ),
          );

          await tester.pumpWidget(
            _wrapWithApp(
              overrides: V3AccountFixtures.none().providerOverrides(),
              textScale: 2.0,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(V3Space.pageMargin),
                  child: V3AccountChips(
                    place: AccountChipPlace.spend,
                    accountsOverride: accounts,
                    selectedAccountId: 'b_7781',
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        } finally {
          semHandle.dispose();
        }
      },
    );
  });

  // ===========================================================================
  // 2. Add flow for Bank account and Card, + Add account auto-selection & Undo
  // ===========================================================================
  group('Add account flow (Bank & Card), + Add account selection, and Undo', () {
    testWidgets(
      'tapping "+ Add account" opens Add account sheet, saves a Bank account (default 28th top-up), selects it on the chip row, and shows 3.2 s Undo toast',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
          await _withLiveEnv(tester, (env) async {
            await tester.pumpWidget(
              _wrapWithApp(
                overrides: env.overrides,
                home:
                    const _ChipsStatefulHarness(place: AccountChipPlace.income),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('SELECTED:none'), findsOneWidget);
            expect(find.byType(V3AccountChipItem), findsNothing);
            expect(find.text('+ Add account'), findsOneWidget);

            await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
            await tester.pumpAndSettle();
            await _pickCardIfAsked(tester);

            expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
            expect(find.text('Add account'), findsOneWidget);
            expect(
              find.text(
                'Nickname and last 4 only. Cove never connects to your bank.',
              ),
              findsOneWidget,
            );
            expect(find.text('Top up reminder on'), findsOneWidget);
            expect(find.text('28th of every month'), findsOneWidget);

            // Change top-up day to 25th via picker:
            await tester.tap(find.byKey(V3AccountSheet.topUpDayRowKey));
            await tester.pumpAndSettle();
            expect(find.byType(V3DayOfMonthPicker), findsOneWidget);
            expect(
              find.byKey(V3DayOfMonthPicker.lastDayKey),
              findsNothing,
            );
            await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(25)));
            await tester.pumpAndSettle();
            expect(find.text('25th of every month'), findsOneWidget);

            // Pick Whose -> Ancy (V3.21r: TYPE makes the sheet taller):
            await tester.ensureVisible(
              find.byKey(V3AccountSheet.whoseChipKey(V3AccountWhose.partner)),
            );
            await tester.pumpAndSettle();
            await tester.tap(
              find.byKey(V3AccountSheet.whoseChipKey(V3AccountWhose.partner)),
            );
            await tester.pumpAndSettle();

            await tester.enterText(
              find.byKey(V3AccountSheet.nicknameInputKey),
              'Salary bank',
            );
            await tester.enterText(
              find.byKey(V3AccountSheet.last4InputKey),
              '7781',
            );
            await tester.pumpAndSettle();

            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.saveButtonKey),
            );

            expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
            expect(find.text('Salary bank ··7781'), findsOneWidget);
            expect(find.text('Salary bank ··7781 added'), findsOneWidget);
            expect(find.text('Undo'), findsOneWidget);

            final stored =
                (await tester.runAsync(() => env.db.getAccounts('home_1')))!;
            expect(stored, hasLength(1));
            expect(stored.single.kind, 'bank');
            expect(stored.single.nickname, 'Salary bank');
            expect(stored.single.last4, '7781');
            expect(stored.single.ownerUserId, 'user_ancy');
            expect(stored.single.topUpDay, 25);
            expect(find.text('SELECTED:${stored.single.id}'), findsOneWidget);

            // Tap Undo on the toast -> deletes the newly added bank account:
            await _tapVisibleAndSettle(tester, find.text('Undo'));
            final afterUndo =
                (await tester.runAsync(() => env.db.getAccounts('home_1')))!;
            expect(afterUndo, isEmpty);
          });
        });
      },
    );

    testWidgets(
      'adds a Card with Statement day ("Last day") and optional Payment due day (set then cleared)',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
          await _withLiveEnv(tester, (env) async {
            await tester.pumpWidget(
              _wrapWithApp(
                overrides: env.overrides,
                home: const _ChipsStatefulHarness(
                  place: AccountChipPlace.cardEmi,
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
            await tester.pumpAndSettle();
            await _pickCardIfAsked(tester);

            expect(find.text('Statement on'), findsOneWidget);
            expect(find.text('12th'), findsOneWidget);
            expect(find.text('Pay by'), findsOneWidget);
            expect(find.text('Optional'), findsOneWidget);

            // Pick Statement day -> "Last day":
            await tester.tap(find.byKey(V3AccountSheet.statementDayRowKey));
            await tester.pumpAndSettle();
            expect(
              find.byKey(V3DayOfMonthPicker.lastDayKey),
              findsOneWidget,
            );
            await tester.tap(find.byKey(V3DayOfMonthPicker.lastDayKey));
            await tester.pumpAndSettle();
            expect(find.text('Last day'), findsOneWidget);

            // Pick optional Payment due day -> 18th, then reopen and Clear back to Optional:
            await tester.tap(find.byKey(V3AccountSheet.dueDayRowKey));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(18)));
            await tester.pumpAndSettle();
            expect(find.text('18th of next month'), findsOneWidget);

            await tester.tap(find.byKey(V3AccountSheet.dueDayRowKey));
            await tester.pumpAndSettle();
            expect(find.byKey(V3DayOfMonthPicker.clearKey), findsOneWidget);
            await tester.tap(find.byKey(V3DayOfMonthPicker.clearKey));
            await tester.pumpAndSettle();
            expect(find.text('Optional'), findsOneWidget);

            // Now set explicit Payment due day = 20th:
            await tester.tap(find.byKey(V3AccountSheet.dueDayRowKey));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(20)));
            await tester.pumpAndSettle();

            await tester.enterText(
              find.byKey(V3AccountSheet.nicknameInputKey),
              'HDFC Regalia',
            );
            await tester.enterText(
              find.byKey(V3AccountSheet.last4InputKey),
              '4521',
            );
            await tester.pumpAndSettle();

            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.saveButtonKey),
            );

            final stored =
                (await tester.runAsync(() => env.db.getAccounts('home_1')))!;
            expect(stored, hasLength(1));
            expect(stored.single.kind, 'card');
            expect(stored.single.nickname, 'HDFC Regalia');
            expect(stored.single.last4, '4521');
            expect(stored.single.statementDay, kCardStatementLastDay);
            expect(stored.single.dueDay, 20);
            expect(find.text('HDFC Regalia ··4521'), findsOneWidget);
            expect(find.text('SELECTED:${stored.single.id}'), findsOneWidget);
          });
        });
      },
    );

    test(
      'V3AddType (+ picker) still contains only Spend, Saving, Plan, and To-do (nothing added to + picker)',
      () {
        expect(
          V3AddType.values.map((t) => t.tileLabel).toList(),
          equals(<String>['Spend', 'Saving', 'Plan', 'To-do']),
        );
      },
    );
  });

  // ===========================================================================
  // 3. Four-digit rule, validation, and "Discard this?" (Rule 6)
  // ===========================================================================
  group('Four-digit rule, validation & "Discard this?" guard', () {
    testWidgets(
      'rejects >4 digits without truncating and explains why, rejects non-digits and <4 digits, and blocks Save',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await _withLiveEnv(tester, (env) async {
          await tester.pumpWidget(
            _wrapWithApp(
              overrides: env.overrides,
              home: const _ChipsStatefulHarness(place: AccountChipPlace.spend),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
          await tester.pumpAndSettle();
          await _pickCardIfAsked(tester);

          await tester.enterText(
            find.byKey(V3AccountSheet.nicknameInputKey),
            'HDFC Regalia',
          );

          // 1. Enter 5 digits (`45219`) -> NOT truncated, rejected immediately, says why:
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            '45219',
          );
          await tester.pumpAndSettle();

          final textField = tester.widget<TextField>(
            find.byKey(V3AccountSheet.last4InputKey),
          );
          expect(textField.controller!.text, '45219');
          expect(
            find.text(
              'Last 4 digits only. Cove never stores full card or account numbers.',
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AccountSheet.saveButtonKey))
                .onPressed,
            isNull,
          );

          // 2. Paste full 16-digit card number with spaces -> rejected, says why:
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            '4532 1234 5678 9012',
          );
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Last 4 digits only. Cove never stores full card or account numbers.',
            ),
            findsOneWidget,
          );
          expect(
            (await tester.runAsync(() => env.db.getAccounts('home_1')))!,
            isEmpty,
          );

          // 3. Non-numeric (`12a4`) -> rejected immediately:
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            '12a4',
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Last 4 digits must be numbers only, 0 to 9.'),
            findsOneWidget,
          );

          // 4. Fewer than 4 digits (`123`) -> rejected on blur:
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            '123',
          );
          await tester.tap(find.byKey(V3AccountSheet.nicknameInputKey));
          await tester.pumpAndSettle();
          expect(find.text('Enter all 4 digits.'), findsOneWidget);

          // 5. Fix to exact 4 digits (`4521`), clear nickname -> nickname error on blur:
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            '4521',
          );
          await tester.enterText(
            find.byKey(V3AccountSheet.nicknameInputKey),
            '',
          );
          await tester.tap(find.byKey(V3AccountSheet.last4InputKey));
          await tester.pumpAndSettle();
          expect(find.text('Enter a nickname.'), findsOneWidget);
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AccountSheet.saveButtonKey))
                .onPressed,
            isNull,
          );
        });
      },
    );

    testWidgets(
      'closing untouched sheet dismisses immediately; closing with something typed asks "Discard this?"',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await _withLiveEnv(tester, (env) async {
          await tester.pumpWidget(
            _wrapWithApp(
              overrides: env.overrides,
              home: const _ChipsStatefulHarness(place: AccountChipPlace.spend),
            ),
          );
          await tester.pumpAndSettle();

          // 1. Open, touch nothing, tap scrim -> closes without prompt:
          await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
          await tester.pumpAndSettle();
          await _pickCardIfAsked(tester);
          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
          expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);

          // 1b. Change 49: a tap inside (a Whose chip) counts as a change, so
          // the scrim asks; Discard closes.
          await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
          await tester.pumpAndSettle();
          await _pickCardIfAsked(tester);
          await tester.tap(
            find.byKey(V3AccountSheet.whoseChipKey(V3AccountWhose.you)),
          );
          await tester.pumpAndSettle();
          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
          expect(find.byType(V3Popup), findsOneWidget);
          await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);

          // 2. Open, type nickname, tap scrim -> asks "Discard this?" -> "Keep it":
          await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
          await tester.pumpAndSettle();
          await _pickCardIfAsked(tester);
          await tester.enterText(
            find.byKey(V3AccountSheet.nicknameInputKey),
            'Axis Atlas',
          );
          await tester.pumpAndSettle();

          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
          expect(find.text('DISCARD THIS?'), findsOneWidget);

          await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
          expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
          expect(find.text('Axis Atlas'), findsOneWidget);

          // 3. Tap scrim again -> "Discard" closes without saving:
          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
          expect(
            (await tester.runAsync(() => env.db.getAccounts('home_1')))!,
            isEmpty,
          );
        });
      },
    );
  });

  // ===========================================================================
  // 4. Edit, Stop tracking, Delete (unlinked vs linked) & Undo (V3.5a rules)
  // ===========================================================================
  group('openEditAccount, Stop tracking, Delete & V3.5a link rules', () {
    testWidgets(
      'edits an account, deletes when unlinked with Undo, and offers Stop tracking instead when linked',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
          await _withLiveEnv(tester, (env) async {
            final toastHostKey = GlobalKey<V3ToastHostState>();
            late BuildContext hostContext;

            await tester.pumpWidget(
              _wrapWithApp(
                overrides: env.overrides,
                home: V3ToastHost(
                  key: toastHostKey,
                  child: Scaffold(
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

            final container = ProviderScope.containerOf(hostContext);
            final accountsCtrl = container.read(accountsControllerProvider);

            final added = (await tester.runAsync(
              () => accountsCtrl.addAccount(
                kind: AccountKind.bank,
                nickname: 'Bank',
                last4: '7781',
                topUpDay: 28,
              ),
            ))!;
            await tester.pumpAndSettle();

            // 1. Edit nickname -> "Main bank":
            unawaited(
              openEditAccount(
                hostContext,
                added.accountId,
                toastHost: toastHostKey.currentState,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Edit account'), findsOneWidget);
            expect(find.text('BANK ACCOUNT'), findsOneWidget);

            await tester.enterText(
              find.byKey(V3AccountSheet.nicknameInputKey),
              'Main bank',
            );
            await tester.pumpAndSettle();
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.saveButtonKey),
            );

            expect(find.text('Changes saved'), findsOneWidget);
            final editedRow = (await tester.runAsync(
              () => env.db.getAccountById(added.accountId),
            ))!;
            expect(editedRow.nickname, 'Main bank');
            await tester.pump(const Duration(seconds: 4));

            // 2. Unlinked delete -> asks "Delete Main bank ··7781?", deletes, and Undo restores it:
            unawaited(
              openEditAccount(
                hostContext,
                added.accountId,
                toastHost: toastHostKey.currentState,
              ),
            );
            await tester.pumpAndSettle();
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.deleteButtonKey),
            );

            expect(
              find.byKey(V3DeleteAccountConfirmSheet.sheetKey),
              findsOneWidget,
            );
            // Change 49: a pop-up, the question in caps, the name alone.
            expect(find.byType(V3ConfirmPopup), findsOneWidget);
            expect(find.text('DELETE THIS ACCOUNT?'), findsOneWidget);
            expect(find.text('Main bank ··7781'), findsOneWidget);
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3DeleteAccountConfirmSheet.confirmButtonKey),
            );

            expect(
              await tester
                  .runAsync(() => env.db.getAccountById(added.accountId)),
              isNull,
            );
            expect(find.text('Main bank ··7781 deleted'), findsOneWidget);

            // Undo restores the deleted account:
            await _tapVisibleAndSettle(tester, find.text('Undo'));
            expect(
              await tester
                  .runAsync(() => env.db.getAccountById(added.accountId)),
              isNotNull,
            );
            await tester.pump(const Duration(seconds: 4));

            // 3. Link a spend to this bank -> Delete now offers "Stop tracking instead?":
            final expId = (await tester.runAsync(
              () => container.read(expenseControllerProvider).logExpense(
                    title: 'Rent transfer',
                    amount: 22000,
                    category: 'Home',
                    paidBy: 'user_saba',
                    paymentMethod: 'bank_transfer',
                    accountRef: added.accountId,
                  ),
            ))!;
            await tester.pumpAndSettle();

            unawaited(
              openEditAccount(
                hostContext,
                added.accountId,
                toastHost: toastHostKey.currentState,
              ),
            );
            await tester.pumpAndSettle();
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.deleteButtonKey),
            );

            expect(
              find.byKey(V3CannotDeleteAccountSheet.sheetKey),
              findsOneWidget,
            );
            expect(find.byType(V3ConfirmPopup), findsOneWidget);
            expect(find.text('STOP TRACKING INSTEAD?'), findsOneWidget);
            expect(
              find.textContaining('Main bank ··7781 is linked to 1 spend'),
              findsOneWidget,
            );

            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3CannotDeleteAccountSheet.stopTrackingButtonKey),
            );

            final stoppedAcc = (await tester.runAsync(
              () => env.db.getAccountById(added.accountId),
            ))!;
            expect(stoppedAcc.closedAt, isNotNull);
            final linkedExp = (await tester.runAsync(
              () => env.db.getExpenseById(expId),
            ))!;
            expect(linkedExp.accountRef, added.accountId);
            expect(
              find.text('Stopped tracking Main bank ··7781'),
              findsOneWidget,
            );

            // Undo resumes tracking:
            await _tapVisibleAndSettle(tester, find.text('Undo'));
            final resumedAcc = (await tester.runAsync(
              () => env.db.getAccountById(added.accountId),
            ))!;
            expect(resumedAcc.closedAt, isNull);
          });
        });
      },
    );
  });

  // ===========================================================================
  // 5. EMI link offer sheet ("Link 2 EMIs to Amex?", "Link them" / "Not now")
  // ===========================================================================
  group('EMI link offer sheet after saving a card', () {
    testWidgets(
      'shows "Link 2 EMIs to Amex?" after saving Amex; "Not now" leaves EMIs unlinked and "Link them" links with Undo',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
          await _withLiveEnv(tester, (env) async {
            await tester.pumpWidget(
              _wrapWithApp(
                overrides: env.overrides,
                home: const _ChipsStatefulHarness(
                  place: AccountChipPlace.cardEmi,
                ),
              ),
            );
            await tester.pumpAndSettle();

            final container = ProviderScope.containerOf(
              tester.element(find.byType(_ChipsStatefulHarness)),
            );
            final commitmentsCtrl =
                container.read(commitmentsControllerProvider);

            final (emi1, emi2) = (await tester.runAsync(() async {
              final r1 = await commitmentsCtrl.addLoan(
                name: 'MacBook EMI',
                loanType: CommitmentLoanType.cardEmi,
                lender: 'Amex card',
                amount: 5500,
                dueDay: 18,
                whoPays: CommitmentWhoPays.you,
                totalInstallments: 12,
                paidInstallments: 4,
              );
              final r2 = await commitmentsCtrl.addLoan(
                name: 'Camera lens EMI',
                loanType: CommitmentLoanType.cardEmi,
                lender: 'Amex card',
                amount: 2500,
                dueDay: 18,
                whoPays: CommitmentWhoPays.you,
                totalInstallments: 6,
                paidInstallments: 2,
              );
              return (r1, r2);
            }))!;
            await tester.pumpAndSettle();

            // 1. Add Amex #1 and choose "Not now":
            await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
            await tester.pumpAndSettle();
            await _pickCardIfAsked(tester);
            await tester.enterText(
              find.byKey(V3AccountSheet.nicknameInputKey),
              'Amex',
            );
            await tester.enterText(
              find.byKey(V3AccountSheet.last4InputKey),
              '1009',
            );
            await tester.pumpAndSettle();
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.saveButtonKey),
            );

            expect(find.byKey(V3EmiLinkOfferSheet.sheetKey), findsOneWidget);
            expect(find.text('Link EMIs to Amex?'), findsOneWidget);
            expect(find.text('MacBook EMI'), findsOneWidget);
            expect(find.text('Camera lens EMI'), findsOneWidget);
            expect(find.text('Link 2 EMIs'), findsOneWidget);
            expect(find.text('Not now'), findsOneWidget);

            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3EmiLinkOfferSheet.notNowButtonKey),
            );

            expect(find.byKey(V3EmiLinkOfferSheet.sheetKey), findsNothing);
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi1.subscriptionId),
              ))!
                  .accountRef,
              isNull,
            );
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi2.subscriptionId),
              ))!
                  .accountRef,
              isNull,
            );
            expect(find.text('Amex ··1009 added'), findsOneWidget);
            await tester.pump(const Duration(seconds: 4));

            // 2. Add second Amex card ("Amex Platinum") and choose "Link them":
            await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
            await tester.pumpAndSettle();
            await _pickCardIfAsked(tester);
            await tester.enterText(
              find.byKey(V3AccountSheet.nicknameInputKey),
              'Amex Platinum',
            );
            await tester.enterText(
              find.byKey(V3AccountSheet.last4InputKey),
              '2024',
            );
            await tester.pumpAndSettle();
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3AccountSheet.saveButtonKey),
            );

            expect(
              find.text('Link EMIs to Amex Platinum?'),
              findsOneWidget,
            );
            await _tapVisibleAndSettle(
              tester,
              find.byKey(V3EmiLinkOfferSheet.linkThemButtonKey),
            );

            final cards =
                (await tester.runAsync(() => env.db.getAccounts('home_1')))!;
            final platCard =
                cards.firstWhere((c) => c.nickname == 'Amex Platinum');
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi1.subscriptionId),
              ))!
                  .accountRef,
              platCard.id,
            );
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi2.subscriptionId),
              ))!
                  .accountRef,
              platCard.id,
            );
            expect(
              find.text('Linked 2 EMIs to Amex Platinum'),
              findsOneWidget,
            );

            // Undo unlinks both EMIs:
            await _tapVisibleAndSettle(tester, find.text('Undo'));
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi1.subscriptionId),
              ))!
                  .accountRef,
              isNull,
            );
            expect(
              (await tester.runAsync(
                () => env.db.getSubscriptionById(emi2.subscriptionId),
              ))!
                  .accountRef,
              isNull,
            );
          });
        });
      },
    );
  });

  // ===========================================================================
  // 6. Dev gallery states & Private text / full card numbers never logged
  // ===========================================================================
  group('Dev gallery states & private text never logged', () {
    testWidgets(
      'V3GalleryScreen renders all V3.5b chip states and opens the account sheets cleanly',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await _withLiveEnv(tester, (env) async {
          await tester.pumpWidget(
            _wrapWithApp(
              overrides: env.overrides,
              home: const V3GalleryScreen(isDebugOverride: true),
            ),
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byKey(V3GalleryScreen.accountsSectionKey),
            400,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          expect(find.text('Account chips and sheets'), findsOneWidget);
          expect(find.byKey(V3GalleryScreen.chipsNoneKey), findsOneWidget);
          expect(find.byKey(V3GalleryScreen.chipsOneBankKey), findsOneWidget);
          expect(find.byKey(V3GalleryScreen.chipsManyKey), findsOneWidget);
          expect(
            find.byKey(V3GalleryScreen.chipsLongNicknamesKey),
            findsOneWidget,
          );
          expect(find.byKey(V3GalleryScreen.chips200TextKey), findsOneWidget);

          await tester.scrollUntilVisible(
            find.byKey(V3GalleryScreen.openEmiOfferButtonKey),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3GalleryScreen.openEmiOfferButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3EmiLinkOfferSheet.sheetKey), findsOneWidget);
          await tester.tap(find.byKey(V3EmiLinkOfferSheet.notNowButtonKey));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      },
    );

    testWidgets(
      'private nicknames and rejected >4-digit numbers are never printed to debugPrint/print or stored in SQLite/outbox/activity logs',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final capturedLogs = <String>[];
        final originalDebugPrint = debugPrint;

        const secretNickname = 'PrivateVaultReserveNick';
        const fullCardNumber = '4532998877665544';
        const validLast4 = '5544';

        await _withLiveEnv(tester, (env) async {
          debugPrint = (String? message, {int? wrapWidth}) {
            if (message != null) capturedLogs.add(message);
          };
          try {
            await runZoned(
              () async {
                await tester.pumpWidget(
                  _wrapWithApp(
                    overrides: env.overrides,
                    home: const _ChipsStatefulHarness(
                      place: AccountChipPlace.spend,
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
                await tester.pumpAndSettle();
                await _pickCardIfAsked(tester);

                await tester.enterText(
                  find.byKey(V3AccountSheet.nicknameInputKey),
                  secretNickname,
                );
                await tester.enterText(
                  find.byKey(V3AccountSheet.last4InputKey),
                  fullCardNumber,
                );
                await tester.pumpAndSettle();

                await tester.enterText(
                  find.byKey(V3AccountSheet.last4InputKey),
                  validLast4,
                );
                await tester.pumpAndSettle();
                await _tapVisibleAndSettle(
                  tester,
                  find.byKey(V3AccountSheet.saveButtonKey),
                );
              },
              zoneSpecification: ZoneSpecification(
                print: (self, parent, zone, line) {
                  capturedLogs.add(line);
                },
              ),
            );
          } finally {
            debugPrint = originalDebugPrint;
          }

          for (final line in capturedLogs) {
            expect(line, isNot(contains(secretNickname)));
            expect(line, isNot(contains(fullCardNumber)));
            expect(line, isNot(contains(validLast4)));
          }

          final (accounts, outbox, decryptedClearTexts, activityRows) =
              (await tester.runAsync(() async {
            final accs = await env.db.getAccounts('home_1');
            final out = await env.db.select(env.db.localOutboxEvents).get();
            final clearTexts = <String>[];
            for (final row in out) {
              clearTexts.add(await env.decryptOutboxRow(row));
            }
            final acts = await env.db.select(env.db.localActivityEvents).get();
            return (accs, out, clearTexts, acts);
          }))!;

          expect(accounts, hasLength(1));
          expect(accounts.single.last4, validLast4);
          expect(accounts.single.nickname, secretNickname);

          for (final row in outbox) {
            expect(row.encryptedPayload, isNot(contains(fullCardNumber)));
            expect(row.encryptedPayload, isNot(contains(secretNickname)));
          }
          for (final clearJson in decryptedClearTexts) {
            expect(clearJson, isNot(contains(fullCardNumber)));
          }
          expect(activityRows, isEmpty);
        });
      },
    );
  });
}

/// V3.16g: where a card and an account both fit, the + asks first.
Future<void> _pickCardIfAsked(WidgetTester tester) async {
  final card = find.text('A card');
  if (card.evaluate().isEmpty) return;
  await tester.tap(card);
  await tester.pumpAndSettle();
}
