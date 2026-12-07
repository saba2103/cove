import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _InMemoryHomeKeyStore extends HomeKeyStore {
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

class _FixedShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _FixedHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuth extends AuthNotifier {
  final CoveUser user;
  _FixedAuth(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

/// Live in-memory SQLite + real `SyncEngineImpl` harness so every UI action
/// writes through `IncomeController` -> `SyncEngineImpl.dispatchLocalEvent` ->
/// `LocalIncomes`, `LocalIncomeAmounts`, `LocalDeletedTombstones`, and real
/// encrypted `LocalOutboxEvents` rows.
class _LiveIncomeHarness {
  final AppDatabase db;
  final V3MoneyFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;

  _LiveIncomeHarness._({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
  });

  static Future<_LiveIncomeHarness> create({
    V3MoneyFixture? fixture,
    bool seedIncomes = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();

    final resolvedSeed = fixture ?? V3MoneyFixtures.today();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(resolvedSeed.home.id, crypto.generateHomeKey());

    await db.into(db.localHomes).insert(resolvedSeed.home);
    for (final row in resolvedSeed.budgetRows) {
      await db.into(db.localBudgetMonths).insert(row);
    }
    if (seedIncomes) {
      for (final inc in resolvedSeed.incomes) {
        await db.into(db.localIncomes).insert(inc);
      }
      for (final amt in resolvedSeed.incomeAmounts) {
        await db.into(db.localIncomeAmounts).insert(amt);
      }
      for (final rec in resolvedSeed.incomeReceipts) {
        await db.into(db.localIncomeReceipts).insert(rec);
      }
    }

    return _LiveIncomeHarness._(
      db: db,
      seed: resolvedSeed,
      keyStore: keyStore,
      crypto: crypto,
    );
  }

  Future<void> dispose() async {
    await db.close();
  }

  List<Override> overrides({
    DateTime? nowOverride,
    PartnerProfileState? partnerOverride,
  }) {
    final effectiveNow = nowOverride ?? seed.now;
    final effectivePartner = partnerOverride ?? seed.partnerProfile;
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(_FixedShellFlag.new),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(seed.hasPartner),
      ),
      authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfile(seed.viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfile(effectivePartner),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedMonthlyBudget(seed.home.monthlyBudget),
      ),
      expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
      subscriptionControllerProvider.overrideWithValue(
        _NoopSubscriptionController(),
      ),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }
}

Widget _buildLauncherApp({
  required List<Override> overrides,
  required Widget Function(BuildContext launcherContext) builder,
  Size size = CoveWidth.phone,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: V3ToastHost(
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

/// Disposes the tree inside fake time so drift's stream-close timers flush
/// (the sheets read savings goals from SQLite since V3.6i).
Future<void> _unmountLive(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('V3.3c — Pure income sheet helpers & formatters', () {
    test('live Indian amount formatter groups digits and supports paise', () {
      const fmt = V3IndianAmountInputFormatter();
      TextEditingValue apply(String text) => fmt.formatEditUpdate(
            TextEditingValue.empty,
            TextEditingValue(text: text),
          );

      expect(apply('320000').text, '3,20,000');
      expect(apply('40000').text, '40,000');
      expect(apply('320000.5').text, '3,20,000.5');
      expect(apply('320000.567').text, '3,20,000.56');
      expect(apply('00450').text, '450');
      expect(apply('0').text, '0');
      expect(apply('abc').text, '');

      expect(parseV3IncomeInputAmount('3,20,000'), 320000.0);
      expect(parseV3IncomeInputAmount('40,000.50'), 40000.5);
      expect(parseV3IncomeInputAmount('0'), 0.0);
      expect(parseV3IncomeInputAmount(''), 0.0);
    });

    test('ordinals, payday defaults, and real-data copy lines match frames', () {
      expect(formatIncomeComesInOnLabel(1), '1st of every month');
      expect(formatIncomeComesInOnLabel(2), '2nd of every month');
      expect(formatIncomeComesInOnLabel(3), '3rd of every month');
      expect(formatIncomeComesInOnLabel(11), '11th of every month');
      expect(formatIncomeComesInOnLabel(12), '12th of every month');
      expect(formatIncomeComesInOnLabel(13), '13th of every month');
      expect(formatIncomeComesInOnLabel(21), '21st of every month');
      expect(formatIncomeComesInOnLabel(22), '22nd of every month');
      expect(formatIncomeComesInOnLabel(23), '23rd of every month');
      expect(formatIncomeComesInOnLabel(31), '31st of every month');

      final fixture = V3MoneyFixtures.today();
      final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
      final salaryAmounts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i1')
          .toList(growable: false);

      final nextPayday = computeDefaultNewAmountFromDate(
        today: fixture.now,
        dayOfMonth: salary.dayOfMonth!,
        existingAmounts: salaryAmounts,
      );
      expect(formatIncomeDateKey(nextPayday), '2026-11-01');
      expect(
        formatIncomeNewAmountFromLabel(
          selectedDate: nextPayday,
          defaultNextPayday: nextPayday,
          referenceYear: fixture.now.year,
        ),
        'Sun 1 Nov · next payday',
      );
      expect(
        formatEditSalaryPastMonthsLine(
          income: salary,
          existingAmounts: salaryAmounts,
          newAmountFrom: nextPayday,
          today: fixture.now,
        ),
        'October stays ₹3.2L. Past months keep their income.',
      );

      // Different month & amount proves the line is computed from real data, never hardcoded.
      final aSalary = fixture.incomes.firstWhere((i) => i.id == 'i2');
      final aAmounts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i2')
          .toList(growable: false);
      expect(
        formatEditSalaryPastMonthsLine(
          income: aSalary,
          existingAmounts: aAmounts,
          newAmountFrom: DateTime.utc(2026, 10, 1),
          today: DateTime(2026, 9, 20),
        ),
        'September stays ₹1.9L. Past months keep their income.',
      );

      expect(
        formatEditOneTimeSubtitle(
          category: 'Freelance',
          source: 'Ria’s café',
        ),
        'Freelance from Ria’s café. Change it, or delete it if it didn’t come in.',
      );
      expect(
        formatEditOneTimeSubtitle(
          category: 'Bonus',
          source: '',
        ),
        'Bonus. Change it, or delete it if it didn’t come in.',
      );
    });
  });

  group('V3.3c — Save, raise, stop, delete & Undo with SQLite + Outbox', () {
    testWidgets(
        'openAddIncome (monthly) defaults blank name to category, supports + New custom category, writes LocalIncomes + LocalIncomeAmounts + 1 outbox event, and 3.2s Undo toast',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixedNow = DateTime(2026, 10, 21, 10, 30);

      await withClock(Clock.fixed(fixedNow), () async {
        final harness = await _LiveIncomeHarness.create(seedIncomes: false);
        addTearDown(harness.dispose);

        String? returnedId;
        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: harness.overrides(
              partnerOverride: const PartnerProfileState(
                userId: 'user_rohan',
                displayName: 'Rohan',
              ),
            ),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open_add_monthly'),
                onPressed: () async {
                  returnedId = await openAddIncome(ctx);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open_add_monthly')));
        await tester.pumpAndSettle();

        expect(find.text('New income'), findsOneWidget);
        expect(find.text('Add it once. Cove does the rest.'), findsOneWidget);
        // Uses the other person's real profile name ("Rohan sees").
        expect(find.text('Rohan sees'), findsOneWidget);

        // Save button is disabled while amount is empty (amount > 0 validation).
        expect(
          tester
              .widget<V3Button>(find.byKey(V3AddIncomeSheet.saveButtonKey))
              .onPressed,
          isNull,
        );

        // Add a custom category in place via "+ New".
        await tester.tap(find.byKey(V3IncomeCategoryChips.addNewChipKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3IncomeCategoryChips.customInputKey),
          'Consulting',
        );
        await tester.tap(find.byKey(V3IncomeCategoryChips.customConfirmKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3IncomeCategoryChips.chipKey('Consulting')),
          findsOneWidget,
        );

        // Switch back to Salary and leave Name blank so it defaults to "Salary".
        await tester.tap(find.byKey(V3IncomeCategoryChips.chipKey('Salary')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(V3AddIncomeSheet.fromInputKey),
          'Studio Nine',
        );
        await tester.enterText(
          find.byKey(V3AddIncomeSheet.amountInputKey),
          '320000',
        );
        await tester.pumpAndSettle();

        // Pick day 25 via Comes in on day-of-month picker.
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.comesInOnRowKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.comesInOnRowKey));
        await tester.pumpAndSettle();
        expect(find.text('Which day of the month?'), findsOneWidget);
        await tester.tap(find.byKey(V3IncomeDayOfMonthPickerSheet.dayKey(25)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomeDayOfMonthPickerSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('25th of every month'), findsOneWidget);

        // Toggle visibility to "Only the total" and add a note.
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.visibilityRowKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.visibilityRowKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            V3AddIncomeSheet.visibilityChipKey(IncomeVisibility.total),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Only the total'), findsOneWidget);

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.noteRowKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.noteRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3IncomeNoteSheet.textFieldKey),
          'Direct credit',
        );
        await tester.tap(find.byKey(V3IncomeNoteSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Direct credit'), findsOneWidget);

        // Save income.
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(returnedId, isNotNull);
        expect(find.byKey(V3AddIncomeSheet.sheetKey), findsNothing);

        // Verify LocalIncomes, LocalIncomeAmounts, and exactly ONE outbox event.
        final savedRow = await harness.db.getIncome(returnedId!);
        expect(savedRow, isNotNull);
        expect(savedRow!.name, 'Salary'); // defaulted to category
        expect(savedRow.kind, 'monthly');
        expect(savedRow.category, 'Salary');
        expect(savedRow.source, 'Studio Nine');
        expect(savedRow.dayOfMonth, 25);
        expect(savedRow.markedHow, 'auto');
        expect(savedRow.startsOn, '2026-10-25');
        expect(savedRow.visibility, 'total');
        expect(savedRow.note, 'Direct credit');
        expect(savedRow.accountRef, isNull);
        expect(savedRow.goalRef, isNull);

        final savedAmounts = await harness.db.getIncomeAmounts(returnedId!);
        expect(savedAmounts, hasLength(1));
        expect(savedAmounts.single.effectiveFrom, '2026-10-25');
        expect(savedAmounts.single.amount, 320000.0);

        final outboxAfterCreate =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outboxAfterCreate, hasLength(1));
        expect(outboxAfterCreate.single.eventType, IncomeEventTypes.created);

        // Toast is visible for 3.2s with Undo; auto-dismisses at 3.2s.
        expect(find.text('Saved ₹3,20,000 income'), findsOneWidget);
        expect(find.byKey(const ValueKey('v3_toast_undo')), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 3100));
        expect(find.text('Saved ₹3,20,000 income'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Saved ₹3,20,000 income'), findsNothing);
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'openAddIncome (one-time) & segmented switch writes LocalIncomes + LocalIncomeAmounts + 1 outbox event, and Undo removes it',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 10, 30);

      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create(seedIncomes: false);
        addTearDown(harness.dispose);

        String? savedId;
        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: harness.overrides(),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open_add_onetime'),
                onPressed: () async {
                  savedId = await openAddIncome(ctx, kind: IncomeKind.oneTime);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open_add_onetime')));
        await tester.pumpAndSettle();

        expect(find.text('One-time income'), findsOneWidget);
        expect(
          find.text('Freelance, a bonus, rent: add it any day.'),
          findsOneWidget,
        );
        expect(find.text('AMOUNT'), findsOneWidget);
        expect(find.text('Came in on'), findsOneWidget);
        expect(find.text('Today, 21 Oct'), findsOneWidget);

        await tester.enterText(
          find.byKey(V3AddIncomeSheet.nameInputKey),
          'Logo for Ria’s café',
        );
        await tester.enterText(
          find.byKey(V3AddIncomeSheet.fromInputKey),
          'Ria’s café',
        );
        await tester.enterText(
          find.byKey(V3AddIncomeSheet.amountInputKey),
          '40000',
        );
        await tester.pumpAndSettle();

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(savedId, isNotNull);
        final row = await harness.db.getIncome(savedId!);
        expect(row, isNotNull);
        expect(row!.kind, 'one_time');
        expect(row.name, 'Logo for Ria’s café');
        expect(row.category, 'Freelance');
        expect(row.source, 'Ria’s café');
        expect(row.receivedOn, '2026-10-21');
        expect(row.dayOfMonth, isNull);

        final amts = await harness.db.getIncomeAmounts(savedId!);
        expect(amts, hasLength(1));
        expect(amts.single.effectiveFrom, '2026-10-21');
        expect(amts.single.amount, 40000.0);

        final outbox =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outbox, hasLength(1));
        expect(outbox.single.eventType, IncomeEventTypes.created);

        // Tap Undo on the toast -> tombstones and removes the one-time income.
        now = now.add(const Duration(seconds: 1));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();

        expect(await harness.db.getIncome(savedId!), isNull);
        expect(
          await harness.db.isTombstoned(incomeTombstoneId(savedId!)),
          isTrue,
        );
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'openEditIncome (salary): a raise writes a new LocalIncomeAmounts row + 1 outbox event while keeping old amount for past months, and Undo reverts it',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);

      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);

        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: harness.overrides(nowOverride: now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open_edit_sal'),
                onPressed: () => openEditIncome(ctx, 'i1'),
                child: const Text('Launch salary editor'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open_edit_sal')));
        await tester.pumpAndSettle();

        expect(find.text('Edit salary'), findsOneWidget);
        expect(find.text('Sun 1 Nov · next payday'), findsOneWidget);
        expect(
          find.text('October stays ₹3.2L. Past months keep their income.'),
          findsOneWidget,
        );

        // Enter raise from ₹3,20,000 to ₹3,40,000.
        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '340000',
        );
        await tester.pumpAndSettle();

        // With no savings goals the raise card stays out even when raised (V3.6i).
        expect(find.textContaining('Your pay goes up'), findsNothing);
        expect(find.textContaining('Put half'), findsNothing);

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final updatedIncome = await harness.db.getIncome('i1');
        expect(updatedIncome, isNotNull);
        final amounts = await harness.db.getIncomeAmounts('i1');
        expect(amounts, hasLength(2));
        expect(amounts[0].effectiveFrom, '2026-06-01');
        expect(amounts[0].amount, 320000.0);
        expect(amounts[1].effectiveFrom, '2026-11-01');
        expect(amounts[1].amount, 340000.0);

        // Past & current months keep ₹3,20,000; November onwards gets ₹3,40,000.
        expect(
          resolveIncomeAmountForMonth(
            income: updatedIncome!,
            month: '2026-09',
            amounts: amounts,
          ),
          320000.0,
        );
        expect(
          resolveIncomeAmountForMonth(
            income: updatedIncome,
            month: '2026-10',
            amounts: amounts,
          ),
          320000.0,
        );
        expect(
          resolveIncomeAmountForMonth(
            income: updatedIncome,
            month: '2026-11',
            amounts: amounts,
          ),
          340000.0,
        );

        final outbox =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outbox, hasLength(1));
        expect(outbox.single.eventType, IncomeEventTypes.updated);

        expect(find.text('From 1 Nov: ₹3,40,000 a month'), findsOneWidget);

        // Undo removes the dated raise row and restores single 3,20,000 row.
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();

        final restoredAmounts = await harness.db.getIncomeAmounts('i1');
        expect(restoredAmounts, hasLength(1));
        expect(restoredAmounts.single.amount, 320000.0);
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'Stop this salary asks confirmation, sets stoppedOn preserving past months, and Undo restores active salary',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);

      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);

        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: harness.overrides(nowOverride: now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open_edit_sal_stop'),
                onPressed: () => openEditIncome(ctx, 'i1'),
                child: const Text('Edit salary'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open_edit_sal_stop')));
        await tester.pumpAndSettle();

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.stopButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.stopButtonKey));
        await tester.pumpAndSettle();

        // Confirmation sheet appears ("Stop this salary?").
        expect(find.byKey(V3StopSalaryConfirmSheet.sheetKey), findsOneWidget);
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.text('STOP THIS SALARY?'), findsOneWidget);

        // "Keep it" cancels without stopping.
        await tester.tap(find.byKey(V3StopSalaryConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsOneWidget);
        expect((await harness.db.getIncome('i1'))!.stoppedOn, isNull);

        // Tap again and confirm "Stop salary".
        await tester.tap(find.byKey(V3EditSalarySheet.stopButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3StopSalaryConfirmSheet.confirmButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final stopped = await harness.db.getIncome('i1');
        expect(stopped, isNotNull);
        expect(stopped!.stoppedOn, '2026-11-01');
        expect(
          isMonthlyIncomeActiveInMonth(income: stopped, month: '2026-10'),
          isTrue,
        );
        expect(
          isMonthlyIncomeActiveInMonth(income: stopped, month: '2026-11'),
          isFalse,
        );

        final outbox =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outbox, hasLength(1));
        expect(outbox.single.eventType, IncomeEventTypes.updated);

        expect(find.text('Salary stopped from November'), findsOneWidget);

        // Undo clears stoppedOn.
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();

        expect((await harness.db.getIncome('i1'))!.stoppedOn, isNull);
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'openEditIncome (one-time): edits amount/date and deletes with tombstone + Undo toast restoring exact record',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);

      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);

        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: harness.overrides(nowOverride: now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open_edit_one_time'),
                onPressed: () => openEditIncome(ctx, 'i3'),
                child: const Text('Edit one-time'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Edit amount and save.
        await tester.tap(find.byKey(const ValueKey('open_edit_one_time')));
        await tester.pumpAndSettle();

        expect(find.text('Logo for Ria’s café'), findsOneWidget);
        expect(
          find.text(
            'Freelance from Ria’s café. Change it, or delete it if it didn’t come in.',
          ),
          findsOneWidget,
        );
        expect(find.text('YOU · 21 OCT'), findsOneWidget);

        await tester.enterText(
          find.byKey(V3EditOneTimeIncomeSheet.amountInputKey),
          '45000',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditOneTimeIncomeSheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final editedAmounts = await harness.db.getIncomeAmounts('i3');
        expect(editedAmounts, hasLength(1));
        expect(editedAmounts.single.amount, 45000.0);
        expect(find.text('Saved changes'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 3300));

        // 2. Reopen and delete -> writes tombstone + 1 delete outbox event + Undo toast.
        now = now.add(const Duration(seconds: 5));
        await tester.tap(find.byKey(const ValueKey('open_edit_one_time')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3EditOneTimeIncomeSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        // V3.14b: it asks once first (NO-FRAME Delete this income?).
        expect(find.text('DELETE THIS INCOME?'), findsOneWidget);
        await tester.tap(find.byKey(V3DeleteKind.income.yesKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(await harness.db.getIncome('i3'), isNull);
        expect(await harness.db.getIncomeAmounts('i3'), isEmpty);
        expect(await harness.db.isTombstoned(incomeTombstoneId('i3')), isTrue);
        expect(find.text('Logo for Ria’s café deleted'), findsOneWidget);

        final outboxBeforeUndo =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outboxBeforeUndo.last.eventType, IncomeEventTypes.deleted);

        // 3. Tap Undo -> clears tombstone and restores exact record & amount.
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();

        expect(await harness.db.isTombstoned(incomeTombstoneId('i3')), isFalse);
        final restored = await harness.db.getIncome('i3');
        expect(restored, isNotNull);
        expect(restored!.name, 'Logo for Ria’s café');
        final restoredAmts = await harness.db.getIncomeAmounts('i3');
        expect(restoredAmts, hasLength(1));
        expect(restoredAmts.single.amount, 45000.0);
        await _unmountLive(tester);
      });
    });
  });

  group('V3.3c — Phase-gated sections absent, validation, Discard guard & + picker', () {
    testWidgets(
        'Phase 5 ("GOES INTO" / "+ Add account") is enabled while, with no savings goals, "Put some aside? Optional" / goal chips / raise SIP card stay absent everywhere, and + picker stays at 4 types',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today();

      // Verify + picker enum has not gained an Income item.
      expect(
        V3AddType.values.map((t) => t.tileLabel).toList(),
        const <String>['Spend', 'Saving', 'Plan', 'To-do'],
      );

      void assertDeferredSectionsAbsent() {
        expect(find.text('GOES INTO'), findsOneWidget);
        expect(find.text('Goes into'), findsNothing);
        expect(find.text('+ Add account'), findsOneWidget);
        expect(find.textContaining('7781'), findsNothing);
        expect(find.text('PUT SOME ASIDE? · OPTIONAL'), findsNothing);
        expect(find.textContaining('Put some aside'), findsNothing);
        expect(find.text('+ New goal'), findsNothing);
        expect(find.text('No goal'), findsNothing);
        expect(find.textContaining('Your pay goes up'), findsNothing);
        expect(find.textContaining('Put half'), findsNothing);
        expect(find.text('Yes, save half'), findsNothing);
      }

      // 1. Add monthly
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (_) => const V3AddIncomeSheet(
            initialKind: IncomeKind.monthly,
          ),
        ),
      );
      await tester.pumpAndSettle();
      assertDeferredSectionsAbsent();

      // 2. Switch to Add one-time via segmented control
      await tester.tap(find.byKey(V3IncomeKindSwitch.oneTimeKey));
      await tester.pumpAndSettle();
      assertDeferredSectionsAbsent();

      // 3. Edit salary (with raise amount)
      final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
      final salaryAmts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i1')
          .toList(growable: false);
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (_) => V3EditSalarySheet(
            income: salary,
            existingAmounts: salaryAmts,
            initialRawAmountOverride: '3,40,000',
          ),
        ),
      );
      await tester.pumpAndSettle();
      assertDeferredSectionsAbsent();

      // 4. Edit one-time
      final oneTime = fixture.incomes.firstWhere((i) => i.id == 'i3');
      final oneTimeAmts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i3')
          .toList(growable: false);
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (_) => V3EditOneTimeIncomeSheet(
            income: oneTime,
            existingAmounts: oneTimeAmts,
          ),
        ),
      );
      await tester.pumpAndSettle();
      assertDeferredSectionsAbsent();
    });

    testWidgets(
        'validation blocks monthly salary save when dayOfMonth is outside 1..31 or amount <= 0',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today();

      for (final invalidDay in <int>[0, -1, 32, 99]) {
        expect(isValidIncomeDayOfMonth(invalidDay), isFalse);
        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: fixture.providerOverrides(),
            builder: (_) => V3AddIncomeSheet(
              initialKind: IncomeKind.monthly,
              initialDraft: V3AddIncomeDraft(
                rawAmount: '3,20,000',
                dayOfMonth: invalidDay,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final saveBtn = tester.widget<V3Button>(
          find.byKey(V3AddIncomeSheet.saveButtonKey),
        );
        expect(
          saveBtn.onPressed,
          isNull,
          reason: 'Save income must be disabled when dayOfMonth=$invalidDay',
        );
      }

      // Amount == 0 also disables Save income.
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (_) => const V3AddIncomeSheet(
            initialKind: IncomeKind.monthly,
            initialDraft: V3AddIncomeDraft(
              rawAmount: '0',
              dayOfMonth: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final zeroBtn = tester.widget<V3Button>(
        find.byKey(V3AddIncomeSheet.saveButtonKey),
      );
      expect(zeroBtn.onPressed, isNull);
    });

    testWidgets(
        'closing untouched Add sheet dismisses immediately, whereas closing with something typed asks "Discard this?"',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today();

      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (ctx) => Center(
            child: ElevatedButton(
              key: const ValueKey('launch_add'),
              onPressed: () => openAddIncome(ctx),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Untouched sheet closes without asking "Discard this?".
      await tester.tap(find.byKey(const ValueKey('launch_add')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsNothing);

      // 2. Typing text then closing asks "Discard this?".
      await tester.tap(find.byKey(const ValueKey('launch_add')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(V3AddIncomeSheet.fromInputKey),
        'Studio Nine',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);

      // "Keep it" stays on the sheet with typed text intact.
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
      expect(find.text('Studio Nine'), findsOneWidget);

      // Closing again and choosing "Discard" closes the sheet.
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsNothing);
    });

    testWidgets(
        'all four income sheets survive 320dp cover width at 200% text scale with zero overflow and >= 48dp tap targets',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today();
      final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
      final salaryAmts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i1')
          .toList(growable: false);
      final oneTime = fixture.incomes.firstWhere((i) => i.id == 'i3');
      final oneTimeAmts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i3')
          .toList(growable: false);

      final sheets = <Widget>[
        const V3AddIncomeSheet(initialKind: IncomeKind.monthly),
        const V3AddIncomeSheet(initialKind: IncomeKind.oneTime),
        V3EditSalarySheet(income: salary, existingAmounts: salaryAmts),
        V3EditOneTimeIncomeSheet(income: oneTime, existingAmounts: oneTimeAmts),
      ];

      tester.view
        ..physicalSize = CoveWidth.cover * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      for (final sheet in sheets) {
        await tester.pumpWidget(
          _buildLauncherApp(
            overrides: fixture.providerOverrides(),
            size: CoveWidth.cover,
            textScale: 2.0,
            builder: (_) => Align(
              alignment: Alignment.bottomCenter,
              child: sheet,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // Verify primary action & chip tap target heights >= 44dp at 1.0x.
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          size: CoveWidth.phone,
          textScale: 1.0,
          builder: (_) => const Align(
            alignment: Alignment.bottomCenter,
            child: V3AddIncomeSheet(
              initialKind: IncomeKind.monthly,
              initialDraft: V3AddIncomeDraft(rawAmount: '3,20,000'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byKey(V3IncomeKindSwitch.everyMonthKey)).height,
        greaterThanOrEqualTo(44.0),
      );
      expect(
        tester.getSize(find.byKey(V3IncomeKindSwitch.oneTimeKey)).height,
        greaterThanOrEqualTo(44.0),
      );
      expect(
        tester
            .getSize(find.byKey(V3IncomeCategoryChips.chipKey('Salary')))
            .height,
        greaterThanOrEqualTo(44.0),
      );
      expect(
        tester.getSize(find.byKey(V3IncomeCategoryChips.addNewChipKey)).height,
        greaterThanOrEqualTo(44.0),
      );
    });
  });

  group('V3.11b — Edit salary never hides a month', () {
    testWidgets(
        'moving the day before Starts from shows the line and keeps Save off; a later day clears it',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today(); // Wed 21 Oct 2026
      // Started 15 Oct, paid on the 25th: October counts.
      final salary = fixture.incomes
          .firstWhere((i) => i.id == 'i1')
          .copyWith(dayOfMonth: const Value(25), startsOn: const Value('2026-10-15'));
      final amounts = <LocalIncomeAmount>[
        const LocalIncomeAmount(
          incomeId: 'i1',
          effectiveFrom: '2026-10-15',
          amount: 320000,
        ),
      ];
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: fixture.providerOverrides(),
          builder: (_) => Align(
            alignment: Alignment.bottomCenter,
            child: V3EditSalarySheet(income: salary, existingAmounts: amounts),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSalarySheet.hiddenMonthsLineKey), findsNothing);

      Future<void> pickDay(int day) async {
        await tester.ensureVisible(
          find.byKey(V3EditSalarySheet.comesInOnRowKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.comesInOnRowKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomeDayOfMonthPickerSheet.dayKey(day)));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3IncomeDayOfMonthPickerSheet.doneButtonKey),
        );
        await tester.pumpAndSettle();
      }

      await pickDay(1);
      final line = find.byKey(V3EditSalarySheet.hiddenMonthsLineKey);
      expect(line, findsOneWidget);
      expect(
        tester.widget<V3InlineMonoText>(line).text,
        'With pay on the 1st, October would no longer count. '
        'Pick the 15th or later.',
      );
      final save = tester.widget<V3Button>(
        find.byKey(V3EditSalarySheet.saveButtonKey),
      );
      expect(save.onPressed, isNull);

      await pickDay(15);
      expect(find.byKey(V3EditSalarySheet.hiddenMonthsLineKey), findsNothing);
      expect(
        tester
            .widget<V3Button>(find.byKey(V3EditSalarySheet.saveButtonKey))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('V3.11c — Edit salary: start date and a complete delete', () {
    Future<void> openEdit(WidgetTester tester, _LiveIncomeHarness h, DateTime now) async {
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: h.overrides(nowOverride: now),
          builder: (ctx) => Center(
            child: ElevatedButton(
              key: const ValueKey('open_edit_v311c'),
              onPressed: () => openEditIncome(ctx, 'i1'),
              child: const Text('Edit salary'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open_edit_v311c')));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'Starts shows the current date; a later start says which months stop counting, saves, syncs and Undo puts it back',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);
        final startBefore = (await harness.db.getIncome('i1'))!.startsOn!;
        await openEdit(tester, harness, now);

        final startsRow = find.byKey(V3EditSalarySheet.startsRowKey);
        await Scrollable.ensureVisible(tester.element(startsRow));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: startsRow,
            matching: find.text(
              formatIncomeShortWeekdayDate(
                parseIncomeDateKey(startBefore),
                referenceYear: 2026,
              ),
            ),
          ),
          findsOneWidget,
        );
        expect(find.byKey(V3EditSalarySheet.startChangeLineKey), findsNothing);

        // Pay on the 1st from 1 Jun; a start of 15 Jun drops June.
        await tester.tap(startsRow);
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeDatePickerSheet.sheetKey), findsOneWidget);
        await tester.tap(
          find.byKey(V3IncomeDatePickerSheet.dayCellKey(DateTime.utc(2026, 6, 15))),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
        await tester.pumpAndSettle();

        final line = find.byKey(V3EditSalarySheet.startChangeLineKey);
        expect(line, findsOneWidget);
        expect(
          tester.widget<V3InlineMonoText>(line).text,
          'June will no longer count.',
        );

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect((await harness.db.getIncome('i1'))!.startsOn, '2026-06-15');
        final outbox =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outbox.first.eventType, IncomeEventTypes.updated);
        expect(find.text('Saved changes'), findsOneWidget);

        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect((await harness.db.getIncome('i1'))!.startsOn, startBefore);
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'Delete this salary asks first (Cancel keeps it), deletes everything with an Undo toast, and Undo restores it',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);
        final amountsBefore = await harness.db.getIncomeAmounts('i1');
        final receiptsBefore = await harness.db.getIncomeReceipts('i1');
        await openEdit(tester, harness, now);

        final delete = find.byKey(V3EditSalarySheet.deleteButtonKey);
        await Scrollable.ensureVisible(tester.element(delete));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: delete, matching: find.text('Delete this salary')),
          findsOneWidget,
        );
        // Below "Stop this salary".
        expect(
          tester.getTopLeft(delete).dy,
          greaterThan(
            tester.getTopLeft(find.byKey(V3EditSalarySheet.stopButtonKey)).dy,
          ),
        );

        await tester.tap(delete);
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeConfirmSheet.deleteSheetKey), findsOneWidget);
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.text('DELETE THIS SALARY?'), findsOneWidget);
        await tester.tap(find.byKey(V3IncomeConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i1'), isNotNull);
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsOneWidget);

        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomeConfirmSheet.confirmButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(await harness.db.getIncome('i1'), isNull);
        expect(await harness.db.getIncomeAmounts('i1'), isEmpty);
        expect(await harness.db.getIncomeReceipts('i1'), isEmpty);
        expect(await harness.db.isTombstoned(incomeTombstoneId('i1')), isTrue);
        final outbox =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outbox.single.eventType, IncomeEventTypes.deleted);
        expect(find.text('Salary deleted'), findsOneWidget);

        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i1'), isNotNull);
        expect(
          (await harness.db.getIncomeAmounts('i1'))
              .map((a) => '${a.effectiveFrom}=${a.amount}'),
          amountsBefore.map((a) => '${a.effectiveFrom}=${a.amount}'),
        );
        expect(
          (await harness.db.getIncomeReceipts('i1')).map((r) => '${r.month}:${r.state}'),
          receiptsBefore.map((r) => '${r.month}:${r.state}'),
        );
        await _unmountLive(tester);
      });
    });
  });

  group('V3.14d — income as an item sheet, view then edit', () {
    Future<void> openView(
      WidgetTester tester,
      _LiveIncomeHarness harness,
      DateTime now,
      String id,
    ) async {
      await tester.pumpWidget(
        _buildLauncherApp(
          overrides: harness.overrides(nowOverride: now),
          builder: (ctx) => Center(
            child: ElevatedButton(
              key: const ValueKey('open_income_view'),
              onPressed: () => V3IncomeItem.open(ctx, id),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open_income_view')));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'salary: read-only view; pencil makes the same sheet Edit salary; '
        'Cancel and Discard this?; Save lands on the view with "Saved changes"; '
        'Delete asks and Undo restores', (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);
        await openView(tester, harness, now, 'i1');

        // The view: read only, no field, no Delete, a pencil.
        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
        expect(find.byType(EditableText), findsNothing);
        expect(find.byKey(V3EditSalarySheet.deleteButtonKey), findsNothing);
        expect(find.byKey(V3IncomeItem.editKey), findsOneWidget);
        expect(find.text('Goes into'), findsOneWidget);
        expect(find.text('Who earns it'), findsOneWidget);
        expect(find.text('Comes in'), findsOneWidget);

        // The pencil: the same sheet becomes Edit salary.
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3Sheet), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit salary',
        );
        expect(
          find.text('Changes count from today. Past months stay.'),
          findsOneWidget,
        );
        expect(find.byKey(V3EditSalarySheet.saveButtonKey), findsNothing);

        // Cancel untouched lands on the view.
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);

        // A change asks Discard this? on Cancel: Keep editing, then Discard.
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '340000',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
        expect(await harness.db.getIncomeAmounts('i1'), hasLength(1));

        // Save lands on the view with "Saved changes".
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '340000',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
        expect(find.text('Saved changes'), findsOneWidget);
        expect(await harness.db.getIncomeAmounts('i1'), hasLength(2));
        await tester.pump(const Duration(milliseconds: 3300));
        await tester.pumpAndSettle();

        // Delete this salary is at the end of the form; it asks; Undo.
        now = now.add(const Duration(seconds: 5));
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        final delete = find.byKey(V3EditSalarySheet.deleteButtonKey);
        await tester.ensureVisible(delete);
        await tester.pumpAndSettle();
        await tester.tap(delete);
        await tester.pumpAndSettle();
        expect(find.text('DELETE THIS SALARY?'), findsOneWidget);
        await tester.tap(find.byKey(V3IncomeConfirmSheet.confirmButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i1'), isNull);
        expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
        expect(find.text('Salary deleted'), findsOneWidget);
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i1'), isNotNull);
        await _unmountLive(tester);
      });
    });

    testWidgets(
        'one-time: view, pencil opens Edit income, Save lands on the view, '
        'Delete asks and Undo restores', (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock(() => now), () async {
        final harness = await _LiveIncomeHarness.create();
        addTearDown(harness.dispose);
        await openView(tester, harness, now, 'i3');

        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
        expect(find.byType(EditableText), findsNothing);
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditOneTimeIncomeSheet.sheetKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit income',
        );
        expect(
          find.byKey(V3EditOneTimeIncomeSheet.saveButtonKey),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(V3EditOneTimeIncomeSheet.amountInputKey),
          '45000',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
        expect(find.text('Saved changes'), findsOneWidget);
        expect(
          (await harness.db.getIncomeAmounts('i3')).single.amount,
          45000.0,
        );
        await tester.pump(const Duration(milliseconds: 3300));
        await tester.pumpAndSettle();

        now = now.add(const Duration(seconds: 5));
        await tester.tap(find.byKey(V3IncomeItem.editKey));
        await tester.pumpAndSettle();
        final delete = find.byKey(V3EditOneTimeIncomeSheet.deleteButtonKey);
        await tester.ensureVisible(delete);
        await tester.pumpAndSettle();
        await tester.tap(delete);
        await tester.pumpAndSettle();
        expect(find.text('DELETE THIS INCOME?'), findsOneWidget);
        await tester.tap(find.byKey(V3DeleteKind.income.noKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i3'), isNotNull);
        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteKind.income.yesKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i3'), isNull);
        expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(await harness.db.getIncome('i3'), isNotNull);
        await _unmountLive(tester);
      });
    });
  });
}
