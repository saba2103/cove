import 'dart:typed_data';

import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/features/subscriptions/subscriptions_screen.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_card.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
  final bool enabled;
  _FixedShellFlag([this.enabled = true]);

  @override
  bool build() => enabled;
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

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _LiveBillsHarness {
  final AppDatabase db;
  final V3CommitmentFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;

  _LiveBillsHarness._({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
  });

  static Future<_LiveBillsHarness> create({
    bool seedCommitments = false,
    bool seedIncomes = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    V3AutoPaymentOpenGate.resetTestState();

    final resolvedSeed = V3CommitmentFixtures.today();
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
    if (seedCommitments) {
      for (final sub in resolvedSeed.subscriptions) {
        await db.into(db.localSubscriptions).insert(sub);
      }
      for (final pay in resolvedSeed.payments) {
        await db.into(db.localCommitmentPayments).insert(pay);
      }
    }

    return _LiveBillsHarness._(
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
    bool v3Enabled = true,
    bool hasPartner = true,
    bool onAncysPhone = false,
  }) {
    final effectiveNow = nowOverride ?? seed.now;
    // V3.15c: the same home seen from Ancy's phone (Saba created it).
    final authUser = onAncysPhone
        ? CoveUser(
            id: V3CommitmentFixture.partnerUserId,
            email: 'ancy@cove.app',
            displayName: seed.partnerProfile.displayName,
          )
        : seed.authUser;
    final viewerProfile = onAncysPhone
        ? UserProfileState(
            displayName: seed.partnerProfile.displayName,
            email: 'ancy@cove.app',
          )
        : seed.viewerProfile;
    final partnerProfile = onAncysPhone
        ? PartnerProfileState(
            displayName: seed.viewerProfile.displayName,
            userId: V3CommitmentFixture.viewerUserId,
          )
        : seed.partnerProfile;
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(() => _FixedShellFlag(v3Enabled)),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(hasPartner),
      ),
      authProvider.overrideWith(() => _FixedAuth(authUser)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfile(viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfile(partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedMonthlyBudget(seed.home.monthlyBudget),
      ),
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      for (final screen in CoveScreen.values)
        firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
      expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }
}

Future<void> _pumpLiveApp(
  WidgetTester tester, {
  required _LiveBillsHarness harness,
  required Widget home,
  Size size = const Size(393, 950),
  double textScale = 1.0,
  bool boldText = false,
  bool v3Enabled = true,
  bool hasPartner = true,
  bool onAncysPhone = false,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides(
        v3Enabled: v3Enabled,
        hasPartner: hasPartner,
        onAncysPhone: onAncysPhone,
      ),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: scaler,
          boldText: boldText,
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: v3Enabled ? buildV3GoldenTheme() : CoveTheme.darkTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: V3ToastHost(child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _teardownLiveApp(
  WidgetTester tester,
  _LiveBillsHarness harness,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 4));
  await harness.dispose();
}

Future<void> _scrollSheetTo(WidgetTester tester, Finder target) async {
  var sheetScroll = find.descendant(
    of: find.byKey(V3BillSheet.sheetKey),
    matching: find.byType(Scrollable),
  );
  // V3.14d: Edit bill inside the bill's item sheet scrolls with the sheet.
  if (sheetScroll.evaluate().isEmpty) {
    sheetScroll = find.descendant(
      of: find.byKey(V3ItemSheet.sheetKey),
      matching: find.byType(Scrollable),
    );
  }
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: sheetScroll.first,
  );
  await tester.pumpAndSettle();
}

void _expectNoClippedParagraphs(WidgetTester tester) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  );
  for (final paragraph in paragraphs) {
    if (paragraph.maxLines == 1 &&
        paragraph.overflow == TextOverflow.ellipsis) {
      continue;
    }
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'Truncated text detected: "${paragraph.text.toPlainText()}"',
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    await loadCoveFonts();
  });

  // ===========================================================================
  // 1. PURE HELPERS & VALIDATION (`bill_sheet_helpers.dart`)
  // ===========================================================================
  group('1. Pure helpers & form validation (V3.4d items 1, 2, 5)', () {
    test('formats ordinals, due-on labels, reminders, splits, and schedule copy',
        () {
      expect(formatBillOrdinal(1), '1st');
      expect(formatBillOrdinal(2), '2nd');
      expect(formatBillOrdinal(3), '3rd');
      expect(formatBillOrdinal(5), '5th');
      expect(formatBillOrdinal(11), '11th');
      expect(formatBillOrdinal(21), '21st');
      expect(formatBillOrdinal(31, lastDay: true), 'Last day');

      expect(
        formatBillDueOnValue(
          cycle: V3BillCycle.monthly,
          dueDay: 5,
          annualMonth: 3,
        ),
        '5th',
      );
      expect(
        formatBillDueOnValue(
          cycle: V3BillCycle.annual,
          dueDay: 15,
          annualMonth: 3,
        ),
        '15 Mar',
      );

      // Frame 486:16384 helper line on Wed 21 Oct 2026 (`dueDay = 5` -> Thu 5 Nov):
      expect(
        formatBillScheduleHelperLine(
          cycle: V3BillCycle.monthly,
          dueDay: 5,
          annualMonth: 3,
          amount: 1500,
          today: DateTime(2026, 10, 21),
        ),
        'First due Thu 5 Nov. Paid early? Mark it paid anytime.',
      );

      // Frame 486:16630 yearly subscription helper line (`₹1,499` -> `₹125` a month):
      expect(computeYearlyMonthlySetAside(1499), 125.0);
      expect(
        formatBillScheduleHelperLine(
          cycle: V3BillCycle.annual,
          dueDay: 15,
          annualMonth: 3,
          amount: 1499,
          today: DateTime(2026, 10, 21),
        ),
        'Renews Mon 15 Mar 2027. Put aside ₹125 a month and it’s ready.',
      );

      // Frame 486:16577 How often? helper line:
      expect(
        formatHowOftenYearlyHelperLine(
          dueDay: 15,
          annualMonth: 3,
          amount: 1499,
        ),
        'Every year on 15 Mar. Put aside ₹125 a month and it’s ready.',
      );

      // Remind me 0..7:
      expect(formatBillRemindMeLabel(0), 'On the day');
      expect(formatBillRemindMeLabel(1), '1 day before');
      expect(formatBillRemindMeLabel(2), '2 days before');
      expect(formatBillRemindMeLabel(7), '1 week before');

      // Who pays equal & custom split:
      expect(
        formatBillWhoPaysValue(
          whoPays: CommitmentWhoPays.both,
          partnerName: 'Ancy',
          amount: 1500,
        ),
        'Both, ₹750 each',
      );
      expect(
        formatBillWhoPaysValue(
          whoPays: CommitmentWhoPays.both,
          partnerName: 'Ancy',
          amount: 1500,
          customSplit: const CommitmentCustomSplit(
            youAmount: 900,
            ancyAmount: 600,
          ),
        ),
        'You ₹900 · Ancy ₹600',
      );
    });

    test('validates amount > 0, defaults blank name to category, and clamps dueDay 1..31',
        () {
      expect(
        validateV3BillForm(
          rawAmount: '',
          rawName: 'Rent',
          selectedCategory: 'Rent',
          dueDay: 5,
          remindDaysBefore: 2,
          whoPays: CommitmentWhoPays.you,
          isCustomSplit: false,
        ).isValid,
        isFalse,
      );
      expect(
        validateV3BillForm(
          rawAmount: '0',
          rawName: 'Rent',
          selectedCategory: 'Rent',
          dueDay: 5,
          remindDaysBefore: 2,
          whoPays: CommitmentWhoPays.you,
          isCustomSplit: false,
        ).isValid,
        isFalse,
      );

      final valid = validateV3BillForm(
        rawAmount: '1,500',
        rawName: '   ',
        selectedCategory: 'Internet',
        dueDay: 45,
        remindDaysBefore: 9,
        whoPays: CommitmentWhoPays.both,
        isCustomSplit: false,
      );
      expect(valid.isValid, isTrue);
      expect(valid.parsedAmount, 1500.0);
      expect(valid.resolvedName, 'Internet');
      expect(valid.clampedDueDay, 31);
      expect(valid.clampedRemindDays, 7);
    });
  });

  // ===========================================================================
  // 2. SAVE MONTHLY BILL, CUSTOM CATEGORY, HIDDEN SECTION & UNDO
  // ===========================================================================
  group('2. Add monthly bill & custom category (V3.4d items 1, 3, 5, 7)', () {
    testWidgets(
        'saves monthly bill with exact kind, cycle, dueDay, markedHow, whoPays, remindDaysBefore, 1 outbox event, Undo, custom + New category, and omits PAID WITH / + Add account',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: const V3BillsPage(),
        );

        // Day-one step 01 opens New monthly bill:
        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();

        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
        expect(find.text('New monthly bill'), findsOneWidget);
        expect(
          find.text('Add it once. Cove reminds you before it’s due.'),
          findsOneWidget,
        );

        // Placeholder "Lyla & Cabo" must NOT be seeded (`V3.4d` item 1):
        expect(find.text('Lyla & Cabo'), findsNothing);

        // Phase 5 (`V3.5d`) `PAID WITH` & `+ Add account` are enabled while unstored `UPI` stays absent:
        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);
        expect(find.text('UPI'), findsNothing);
        expect(find.textContaining('Card ••'), findsNothing);
        expect(find.textContaining('Bank ••'), findsNothing);

        // Save button is disabled while amount is empty:
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        final disabledSave = tester.widget<V3Button>(
          find.byKey(V3BillSheet.saveButtonKey),
        );
        expect(disabledSave.onPressed, isNull);

        // Scroll back up, enter amount (leaving Name blank so it defaults to custom category!),
        // add a custom category via `+ New`, pick dueDay 10, Autopay, Remind 3 days before:
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.amountInputKey));
        await tester.enterText(find.byKey(V3BillSheet.amountInputKey), '1500');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3BillCategoryChips.addNewChipKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3BillCategoryChips.customInputKey),
          'Water',
        );
        await tester.tap(find.byKey(V3BillCategoryChips.customConfirmKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillCategoryChips.chipKey('Water')), findsOneWidget);

        // Pick day 10 in Due on picker:
        await tester.tap(find.byKey(V3BillSheet.dueOnRowKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3DayOfMonthPicker), findsOneWidget);
        await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(10)));
        await tester.pumpAndSettle();
        expect(find.text('10th', findRichText: true), findsOneWidget);

        // Pick Autopay:
        await tester.tap(find.byKey(V3BillSheet.autopayChipKey));
        await tester.pumpAndSettle();

        // Pick Remind me = 3 days before:
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.remindMeRowKey));
        await tester.tap(find.byKey(V3BillSheet.remindMeRowKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3PickerRows<int?>), findsOneWidget);
        await tester.tap(find.byKey(V3PickerRows.rowKey('3 days before')));
        await tester.pumpAndSettle();
        expect(find.text('3 days before', findRichText: true), findsOneWidget);

        // Helper line reflects 10 Nov (`21 Oct` -> `Tue 10 Nov`):
        expect(
          find.text(
            'First due Tue 10 Nov. Paid early? Mark it paid anytime.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        final outboxBefore =
            await harness.db.select(harness.db.localOutboxEvents).get();

        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        // Exactly 1 subscription row & 1 outbox event written:
        final subsAfter =
            await harness.db.select(harness.db.localSubscriptions).get();
        final outboxAfter =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(subsAfter, hasLength(1));
        expect(outboxAfter.length - outboxBefore.length, 1);
        expect(outboxAfter.last.eventType, 'subscription_added');

        final saved = subsAfter.single;
        expect(saved.name, 'Water'); // defaulted to chosen custom category!
        expect(saved.category, 'Water');
        expect(saved.amount, 1500.0);
        expect(saved.kind, 'bill');
        expect(saved.billingCycle, 'monthly');
        expect(saved.dueDay, 10);
        expect(saved.markedHow, 'auto');
        expect(saved.whoPays, 'both');
        expect(saved.splitJson, isNull);
        expect(saved.remindDaysBefore, 3);
        expect(saved.accountRef, isNull);
        expect(saved.nextBillingDate, DateTime(2026, 11, 10));

        // 3.2 s Undo toast is visible and reverses the save:
        expect(find.text('Bill saved'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();

        expect(
          await harness.db.select(harness.db.localSubscriptions).get(),
          isEmpty,
        );
        expect(await harness.db.isTombstoned(saved.id), isTrue);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // 3. YEARLY SUBSCRIPTION & CUSTOM SPLIT (`486:16577`, `486:16630`)
  // ===========================================================================
  group('3. Yearly subscription, half each (V3.4d items 1, 2, 7; V3.15c)', () {
    testWidgets(
        'saves yearly subscription via How often? sheet with monthly set-aside, half each',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: const V3BillsPage(),
        );

        // Day-one step 02 opens New subscription:
        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(2)));
        await tester.pumpAndSettle();

        expect(find.text('New subscription'), findsOneWidget);
        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);

        await tester.enterText(
          find.byKey(V3BillSheet.nameInputKey),
          'Amazon Prime',
        );
        await tester.enterText(
          find.byKey(V3BillSheet.amountInputKey),
          '1499',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3BillCategoryChips.chipKey('Shopping')));
        await tester.pumpAndSettle();

        // Open Due on -> pick 15th:
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.dueOnRowKey));
        await tester.tap(find.byKey(V3BillSheet.dueOnRowKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(15)));
        await tester.pumpAndSettle();

        // Open Repeats -> How often? (`486:16577`) -> Every year -> Mar:
        await tester.tap(find.byKey(V3BillSheet.repeatsRowKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3HowOftenPicker), findsOneWidget);
        await tester.tap(find.byKey(V3PickerRows.rowKey('Every year')));
        await tester.pumpAndSettle();
        expect(find.text('WHICH MONTH'), findsOneWidget);
        await tester.tap(find.byKey(V3HowOftenPicker.monthKey(3)));
        await tester.pumpAndSettle();

        // Due on now shows `15 Mar` and helper shows yearly set-aside (`486:16630`):
        expect(find.text('15 Mar', findRichText: true), findsOneWidget);
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.whoPaysRowKey));

        // V3.15c: WHO PAYS tiles, Both picked, half each (no custom split):
        expect(
          find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.both)),
          findsOneWidget,
        );
        expect(
          find.text('Half each, the same for both of you.'),
          findsOneWidget,
        );

        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        expect(
          find.text(
            'Renews Mon 15 Mar 2027. Put aside ₹125 a month and it’s ready.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final subs =
            await harness.db.select(harness.db.localSubscriptions).get();
        expect(subs, hasLength(1));
        final prime = subs.single;
        expect(prime.kind, 'subscription');
        expect(prime.billingCycle, 'annual');
        expect(prime.amount, 1499.0);
        expect(prime.dueDay, 15);
        expect(prime.nextBillingDate, DateTime(2027, 3, 15));
        expect(prime.whoPays, 'both');
        expect(prime.splitJson, isNull);
        expect(find.text('Saved. Renews 15 Mar'), findsOneWidget);

        // Yearly subscription surfaces under "Yearly, set aside monthly" on V3BillsPage:
        expect(find.byKey(V3BillsPage.yearlySectionKey), findsOneWidget);
        expect(
          find.byKey(V3BillsPage.yearlyRowKey(prime.id)),
          findsOneWidget,
        );
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // 4. EDIT: PRICE WENT UP, MARK IT PAID + UNDO, STOP / CANCEL + UNDO
  // ===========================================================================
  group('4. Edit sheet: price change, mark paid + undo, stop/cancel + undo (V3.4d item 4)',
      () {
    testWidgets(
        'editing subscription price flags "up ₹150 from ₹499" on Bills page, Mark it paid writes payment + shows "Saved. ₹X left this month" with Undo, and Cancel subscription confirms + Undoes',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        final ctrl = ProviderContainer(overrides: harness.overrides());
        final createdSub = await ctrl
            .read(commitmentsControllerProvider)
            .addSubscriptionCommitment(
              id: 'sub_netflix',
              name: 'Netflix',
              amount: 499,
              dueDay: 25,
              nextBillingDate: DateTime(2026, 10, 25),
              category: 'Streaming',
              markedHow: CommitmentMarkedHow.manual,
              whoPays: CommitmentWhoPays.you,
              nowOverride: DateTime(2026, 10, 1),
            );
        ctrl.dispose();

        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: const V3BillsPage(),
        );

        // 1. Tap Netflix row -> its view -> pencil -> Edit subscription ->
        // raise price 499 -> 649:
        await tester.tap(
          find.byKey(V3BillsPage.billRowKey(createdSub.subscriptionId)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        expect(find.text('Edit subscription'), findsOneWidget);
        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);

        await tester.enterText(
          find.byKey(V3BillSheet.amountInputKey),
          '649',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pumpAndSettle();
        // V3.14d: Save lands on the view.
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        expect(find.text('Saved changes'), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        // Bills page flags "up ₹150 from ₹499" alongside new ₹649!
        final updatedRow =
            await harness.db.getSubscriptionById(createdSub.subscriptionId);
        expect(updatedRow!.amount, 649.0);
        expect(updatedRow.lastAmount, 499.0);
        expect(
          find.textContaining('up ₹150 from ₹499', findRichText: true),
          findsOneWidget,
        );

        // 2. Re-open Netflix -> Edit shows "Up ₹150 from ₹499"; Cancel back
        // to the view, then "Mark as paid" there (V3.14d):
        await tester.tap(
          find.byKey(V3BillsPage.billRowKey(createdSub.subscriptionId)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.priceChangeRowKey));
        expect(
          find.text('Up ₹150 from ₹499', findRichText: true),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);

        await tester.tap(find.byKey(V3BillItem.markPaidKey));
        await tester.pumpAndSettle();

        final paymentsAfterMark = await harness.db.getCommitmentPayments(
          createdSub.subscriptionId,
        );
        expect(paymentsAfterMark, hasLength(1));
        expect(paymentsAfterMark.single.state, 'paid');
        expect(paymentsAfterMark.single.dueOn, '2026-10-25');
        expect(
          (await harness.db.getSubscriptionById(createdSub.subscriptionId))!
              .nextBillingDate,
          DateTime(2026, 11, 25),
        );
        // Netflix is the household's only bill, so marking it paid finishes the
        // month: the silent "Every bill is paid" page opens (V3.4k). Leaving it
        // shows the Saved toast again, with its Undo.
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsOneWidget);
        await tester.tap(
          find.byKey(V3AllBillsPaidCelebrationPage.backButtonKey),
        );
        await tester.pumpAndSettle();
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
        expect(
          find.textContaining('Saved. ₹'),
          findsOneWidget,
        );
        expect(
          find.textContaining('left this month'),
          findsOneWidget,
        );

        // Tap Undo on Mark it paid -> removes payment row and restores Oct 25 due date!
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(
          await harness.db.getCommitmentPayments(createdSub.subscriptionId),
          isEmpty,
        );
        expect(
          (await harness.db.getSubscriptionById(createdSub.subscriptionId))!
              .nextBillingDate,
          DateTime(2026, 10, 25),
        );

        // 3. Re-open Netflix -> Edit -> "Cancel this subscription" -> Rule 6
        // confirm -> Undo:
        await tester.tap(
          find.byKey(V3BillsPage.billRowKey(createdSub.subscriptionId)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.stopButtonKey));
        expect(find.text('Cancel this subscription'), findsOneWidget);

        await tester.tap(find.byKey(V3BillSheet.stopButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3StopBillConfirmSheet.sheetKey), findsOneWidget);
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.text('CANCEL THIS SUBSCRIPTION?'), findsOneWidget);

        // "Keep it" dismisses confirmation without cancelling:
        await tester.tap(find.byKey(V3StopBillConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3StopBillConfirmSheet.sheetKey), findsNothing);
        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);

        // Confirm cancellation -> deactivates row + shows Undo toast:
        await tester.tap(find.byKey(V3BillSheet.stopButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3StopBillConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();

        final cancelled =
            await harness.db.getSubscriptionById(createdSub.subscriptionId);
        expect(cancelled!.isActive, isFalse);
        expect(cancelled.closedHow, 'early');
        expect(find.text('Subscription cancelled'), findsOneWidget);

        // Tap Undo -> restores active subscription!
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        final restored =
            await harness.db.getSubscriptionById(createdSub.subscriptionId);
        expect(restored!.isActive, isTrue);
        expect(restored.closedHow, isNull);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // 4b. V3.14b: Stop this bill (ink) above Delete this bill (burnt), both ask
  // ===========================================================================
  group('4b. Edit bill: Stop this bill above Delete this bill (V3.14b)', () {
    testWidgets(
        'the ink Stop link sits above the burnt Delete; each asks once, No '
        'and the dim do nothing, Yes acts and Undo restores', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        final ctrl = ProviderContainer(overrides: harness.overrides());
        final created = await ctrl
            .read(commitmentsControllerProvider)
            .addCommitment(
              id: 'bill_cook',
              kind: CommitmentKind.bill,
              name: 'Cook',
              amount: 7500,
              dueDay: 7,
              nextBillingDate: DateTime(2026, 11, 7),
              category: 'Home',
              nowOverride: DateTime(2026, 10, 1),
            );
        ctrl.dispose();
        final id = created.subscriptionId;

        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: const V3BillsPage(),
        );
        await tester.tap(find.byKey(V3BillsPage.billRowKey(id)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.deleteButtonKey));

        // Order and words: ink "Stop this bill" above burnt "Delete this bill".
        final stop = find.byKey(V3BillSheet.stopButtonKey);
        final del = find.byKey(V3BillSheet.deleteButtonKey);
        expect(find.text('Stop this bill'), findsOneWidget);
        expect(find.text('Delete this bill'), findsOneWidget);
        expect(tester.getTopLeft(stop).dy, lessThan(tester.getTopLeft(del).dy));
        expect(
          tester.widget<Text>(find.text('Stop this bill')).style?.color,
          V3Colors.ink,
        );
        expect(
          tester.widget<Text>(find.text('Delete this bill')).style?.color,
          V3Colors.burnt,
        );

        // Stop this bill?: the frame's words; the dim does nothing.
        await tester.tap(stop);
        await tester.pumpAndSettle();
        expect(find.text('STOP THIS BILL?'), findsOneWidget);
        expect(
          find.text(
            'No reminders from next month. Payments already made stay in '
            'History.',
          ),
          findsOneWidget,
        );
        expect(find.text('Stop bill'), findsOneWidget);
        expect(find.text('Keep it'), findsOneWidget);
        await tester.tapAt(const Offset(8, 8));
        await tester.pumpAndSettle();
        expect(find.byType(V3ConfirmPopup), findsNothing);
        expect((await harness.db.getSubscriptionById(id))!.isActive, isTrue);

        // Delete this bill? (NO-FRAME): Keep it does nothing.
        await tester.tap(del);
        await tester.pumpAndSettle();
        expect(find.text('DELETE THIS BILL?'), findsOneWidget);
        expect(find.text('Removes Cook from Bills.'), findsOneWidget);
        await tester.tap(find.byKey(V3DeleteKind.bill.noKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getSubscriptionById(id), isNotNull);

        // Delete: the bill goes; Undo brings it back.
        await tester.tap(del);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteKind.bill.yesKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getSubscriptionById(id), isNull);
        expect(find.text('Cook deleted'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(await harness.db.getSubscriptionById(id), isNotNull);

        // Stop bill: stops; Undo restores.
        await tester.tap(find.byKey(V3BillsPage.billRowKey(id)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.stopButtonKey));
        await tester.tap(find.byKey(V3BillSheet.stopButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3StopBillConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();
        expect((await harness.db.getSubscriptionById(id))!.isActive, isFalse);
        expect(find.text('Bill stopped'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect((await harness.db.getSubscriptionById(id))!.isActive, isTrue);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  group('V3.14d — the bill as an item sheet, view then edit', () {
    testWidgets(
        'the view is read only; the pencil makes the same sheet Edit bill; '
        'Cancel asks Discard this?; Save lands on the view with "Saved changes"',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        final ctrl = ProviderContainer(overrides: harness.overrides());
        final created = await ctrl
            .read(commitmentsControllerProvider)
            .addCommitment(
              id: 'bill_cook',
              kind: CommitmentKind.bill,
              name: 'Cook',
              amount: 7500,
              dueDay: 7,
              nextBillingDate: DateTime(2026, 11, 7),
              category: 'Home',
              nowOverride: DateTime(2026, 10, 1),
            );
        ctrl.dispose();
        final id = created.subscriptionId;

        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: const V3BillsPage(),
        );
        await tester.tap(find.byKey(V3BillsPage.billRowKey(id)));
        await tester.pumpAndSettle();

        // Read only: no field, no Stop or Delete link; Bills behind.
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        expect(find.byType(V3BillsPage), findsOneWidget);
        expect(find.byType(EditableText), findsNothing);
        expect(find.byKey(V3BillSheet.deleteButtonKey), findsNothing);
        expect(find.byKey(V3BillSheet.stopButtonKey), findsNothing);
        expect(find.text('Cook'), findsWidgets);

        // The pencil: the same sheet, Cancel · Edit bill · Save.
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3Sheet), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit bill',
        );
        expect(find.byKey(V3ItemSheet.cancelKey), findsOneWidget);
        expect(find.byKey(V3ItemSheet.saveKey), findsOneWidget);
        expect(find.byKey(V3BillSheet.saveButtonKey), findsNothing);

        // A change asks Discard this?; Discard lands on the view untouched.
        await tester.enterText(find.byKey(V3BillSheet.amountInputKey), '8000');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        expect((await harness.db.getSubscriptionById(id))!.amount, 7500.0);

        // Save lands on the view with "Saved changes".
        await tester.tap(find.byKey(V3BillItem.editKey));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(V3BillSheet.amountInputKey), '8000');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        expect(find.text('Saved changes'), findsOneWidget);
        expect((await harness.db.getSubscriptionById(id))!.amount, 8000.0);
        expect(find.text('₹8,000', findRichText: true), findsWidgets);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // 5. DISCARD PROMPT, PRIVATE BILLS OUTBOX GUARD & ENTRY POINTS
  // ===========================================================================
  group('5. Discard prompt, private outbox guard, entry points & flag-off v2 (V3.4d items 5, 6, 7)',
      () {
    testWidgets(
        'closing untouched sheet closes immediately; closing with typed input asks "Discard this?"',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: const V3BillsPage(),
        );

        // 1. Open and dismiss untouched -> no "Discard this?" prompt:
        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);

        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsNothing);
        expect(find.byKey(V3BillSheet.sheetKey), findsNothing);

        // 2. Open, type name, tap scrim -> asks "Discard this?":
        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3BillSheet.nameInputKey),
          'Broadband',
        );
        await tester.pumpAndSettle();

        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);

        // Keep it keeps the sheet open with typed text intact:
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
        expect(find.text('Broadband'), findsOneWidget);

        // Tap scrim -> Discard closes without writing to DB:
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillSheet.sheetKey), findsNothing);
        expect(
          await harness.db.select(harness.db.localSubscriptions).get(),
          isEmpty,
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets(
        'private bills never reach the outbox across add, edit, mark paid, stop, and undo',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => openAddBill(
                    context,
                    kind: CommitmentKind.bill,
                    isPrivate: true,
                  ),
                  child: const Text('Open private add'),
                ),
              ),
            ),
          ),
        );

        final outboxInitial =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outboxInitial, isEmpty);

        await tester.tap(find.text('Open private add'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3BillSheet.nameInputKey),
          'Therapy bill',
        );
        await tester.enterText(
          find.byKey(V3BillSheet.amountInputKey),
          '2500',
        );
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final subs =
            await harness.db.select(harness.db.localSubscriptions).get();
        expect(subs, hasLength(1));
        expect(subs.single.isPrivate, isTrue);
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );

        // Edit, mark paid, and stop private bill via openEditBill -> still 0 outbox events!
        final hostContext = tester.element(find.text('Open private add'));
        // ignore: unawaited_futures
        openEditBill(hostContext, subs.single.id);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(V3BillSheet.amountInputKey),
          '2800',
        );
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );

        // Mark paid + undo:
        // ignore: unawaited_futures
        openEditBill(hostContext, subs.single.id);
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.markPaidButtonKey));
        await tester.tap(find.byKey(V3BillSheet.markPaidButtonKey));
        await tester.pumpAndSettle();
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );

        // Stop this bill + undo:
        // ignore: unawaited_futures
        openEditBill(hostContext, subs.single.id);
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BillSheet.stopButtonKey));
        await tester.tap(find.byKey(V3BillSheet.stopButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3StopBillConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets(
        'Home Bills widget empty state opens openAddBill with the flag on or off (never the v2 SubscriptionsScreen), and + picker stays at 4 items',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);

      // 1. + picker has strictly 4 items (`Spend`, `Saving`, `Plan`, `To-do`) — no Bill item added:
      await _pumpLiveApp(
        tester,
        harness: harness,
        home: Scaffold(
          body: V3AddPickerSheet(
            onSelectType: (_) {},
            onSelectRepeatSpend: (_) {},
          ),
        ),
      );
      expect(find.text('Spend'), findsOneWidget);
      expect(find.text('Saving'), findsOneWidget);
      expect(find.text('Plan'), findsOneWidget);
      expect(find.text('To-do'), findsOneWidget);
      expect(find.text('Monthly bill'), findsNothing);
      expect(find.text('Subscription'), findsNothing);

      // 2. Home V3BillsWidget empty state (`Add your bills`) with v3 flag ON -> opens V3BillSheet:
      await _pumpLiveApp(
        tester,
        harness: harness,
        v3Enabled: true,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 170.5,
              child: V3BillsWidget(data: V3BillsWidgetData.empty()),
            ),
          ),
        ),
      );
      expect(find.text('Add your bills'), findsOneWidget);
      await tester.tap(find.byKey(V3BillsWidget.cardKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
      expect(find.text('New monthly bill'), findsOneWidget);

      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // Tear down before switching ProviderScope overrides:
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      // 3. Flag OFF (`v3ShellProvider == false`) -> the v3 widget still opens the v3 sheet (v2 screens are
      //    reachable only from the v2 shell, `V3.4k` item 4), and the v2 SubscriptionController add +
      //    renewOrPaySubscription work unchanged:
      await _pumpLiveApp(
        tester,
        harness: harness,
        v3Enabled: false,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 170.5,
              child: V3BillsWidget(data: V3BillsWidgetData.empty()),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(V3BillsWidget.cardKey));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionsScreen), findsNothing);
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);

      final scopeContainer = ProviderScope.containerOf(
        tester.element(find.byKey(V3BillSheet.sheetKey)),
        listen: false,
      );
      final v2Ctrl = scopeContainer.read(subscriptionControllerProvider);
      await v2Ctrl.createSubscription(
        name: 'Legacy Wi-Fi',
        amount: 999,
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 25),
        category: 'Home',
        isPrivate: false,
      );
      final legacySubs =
          await harness.db.select(harness.db.localSubscriptions).get();
      expect(legacySubs, hasLength(1));
      await v2Ctrl.renewOrPaySubscription(
        legacySubs.single.id,
        isPrivate: false,
      );
      final afterPay =
          await harness.db.getSubscriptionById(legacySubs.single.id);
      expect(afterPay!.nextBillingDate, DateTime(2026, 11, 25));
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // 6. 200% TEXT SCALE, BOLD TEXT & TAP TARGETS ACROSS 320 / 411 / 840dp
  // ===========================================================================
  group('6. Accessibility & 200% text scale at 320 / 411 / 840dp', () {
    testWidgets(
        'Add, How often, and Edit sheets render with zero overflow, zero clipped text, and >=48dp tap targets at 2.0x text scale',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: true);
      final carBill =
          harness.seed.subscriptions.firstWhere((s) => s.id == 'u22');

      for (final width in <double>[320, 411, 840]) {
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: Size(width, 1100),
          textScale: 2.0,
          boldText: true,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3BillSheet(existingSubscription: carBill),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        _expectNoClippedParagraphs(tester);

        await _scrollSheetTo(tester, find.byKey(V3BillSheet.stopButtonKey));
        expect(tester.takeException(), isNull);
        _expectNoClippedParagraphs(tester);

        for (final key in <Key>[
          V3BillSheet.saveButtonKey,
          V3BillSheet.markPaidButtonKey,
          V3BillSheet.stopButtonKey,
        ]) {
          final size = tester.getSize(find.byKey(key));
          expect(size.width, greaterThanOrEqualTo(48.0));
          expect(size.height, greaterThanOrEqualTo(48.0));
        }
      }
      await _teardownLiveApp(tester, harness);
    });
  });

  group('7. Time bought on a bill (V3.7j items 3, 4)', () {
    Future<void> openEdit(WidgetTester tester, _LiveBillsHarness h) async {
      final cook = (await h.db.getSubscriptionById('u9'))!;
      await tester.tap(find.byKey(const ValueKey<String>('open_cook')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
      expect(cook.id, 'u9');
    }

    Future<void> save(WidgetTester tester) async {
      await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
      await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'Buys time with the hint chip saves the hours, shows the card, and '
        'clearing them removes it; other fields stay as they were',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: true);
      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: Consumer(
            builder: (context, ref, _) => Center(
              child: TextButton(
                key: const ValueKey<String>('open_cook'),
                onPressed: () async {
                  final row = await ref
                      .read(appDatabaseProvider)
                      .getSubscriptionById('u9');
                  if (!context.mounted) return;
                  await V3BillSheet.showEdit(
                    context: context,
                    subscription: row!,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        final before = (await harness.db.getSubscriptionById('u9'))!;
        expect(before.timeBoughtMinutesPerMonth, isNull);

        // No hours yet: no card, Buys time off.
        await openEdit(tester, harness);
        expect(find.byKey(V3TimeBoughtCard.cardKey), findsNothing);
        await _scrollSheetTo(tester, find.byKey(V3BuysTimeField.switchKey));
        await tester.tap(find.byKey(V3BuysTimeField.switchKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3BuysTimeField.hintKey(22)));
        await tester.tap(find.byKey(V3BuysTimeField.hintKey(22)));
        await tester.pumpAndSettle();
        await save(tester);
        final saved = (await harness.db.getSubscriptionById('u9'))!;
        expect(saved.timeBoughtMinutesPerMonth, 22 * 60);
        expect(saved.amount, before.amount);
        expect(saved.whoPays, before.whoPays);

        // Reopen: the card, "both" because the bill is shared.
        await openEdit(tester, harness);
        expect(find.byKey(V3TimeBoughtCard.cardKey), findsOneWidget);
        expect(
          find.textContaining(
            'About 22 hours a month, back to you both.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // V3.7m: the card opens Routines, and back returns to the sheet.
        await tester.tap(find.byKey(V3TimeBoughtCard.cardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3RoutinesPage), findsOneWidget);
        Navigator.of(tester.element(find.byType(V3RoutinesPage))).pop();
        await tester.pumpAndSettle();
        expect(find.byKey(V3TimeBoughtCard.cardKey), findsOneWidget);

        // Clear the hours: the card goes everywhere.
        await _scrollSheetTo(tester, find.byKey(V3BuysTimeField.hoursKey));
        await tester.enterText(find.byKey(V3BuysTimeField.hoursKey), '');
        await tester.pumpAndSettle();
        await save(tester);
        expect(
          (await harness.db.getSubscriptionById('u9'))!
              .timeBoughtMinutesPerMonth,
          isNull,
        );
        await openEdit(tester, harness);
        expect(find.byKey(V3TimeBoughtCard.cardKey), findsNothing);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('subscriptions never get the Buys time row', (tester) async {
      final harness = await _LiveBillsHarness.create();
      await withClock(Clock.fixed(harness.seed.now), () async {
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: const V3BillSheet(initialKind: CommitmentKind.subscription),
        );
        expect(find.byKey(V3BuysTimeField.switchKey), findsNothing);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // V3.15c: WHO PAYS tiles, saved through V3.15a's writer
  // ===========================================================================
  group('V3.15c who pays tiles save', () {
    Future<LocalSubscription> addGardener(
      WidgetTester tester,
      _LiveBillsHarness harness, {
      required CommitmentWhoPays pick,
      bool onAncysPhone = false,
    }) async {
      await _pumpLiveApp(
        tester,
        harness: harness,
        home: const V3BillSheet(
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500.01',
            category: 'Home',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            remindDaysBefore: 2,
          ),
        ),
        onAncysPhone: onAncysPhone,
      );
      await _scrollSheetTo(tester, find.byKey(V3WhoPaysKeys.tile(pick)));
      await tester.tap(find.byKey(V3WhoPaysKeys.tile(pick)));
      await tester.pumpAndSettle();
      await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
      await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
      await tester.pumpAndSettle();
      final subs = await harness.db.select(harness.db.localSubscriptions).get();
      return subs.single;
    }

    CommitmentWhoPays reads(LocalSubscription sub, String viewerId) =>
        resolveWhoPaysForViewer(
          whoPays: sub.whoPays,
          paidBy: sub.paidBy,
          createdBy: sub.createdBy,
          viewerId: viewerId,
          homeCreatorId: V3CommitmentFixture.viewerUserId,
        );

    testWidgets('Saba picks Ancy: the id is Ancy’s, no split', (tester) async {
      final harness = await _LiveBillsHarness.create();
      await withClock(Clock.fixed(harness.seed.now), () async {
        final sub = await addGardener(
          tester,
          harness,
          pick: CommitmentWhoPays.ancy,
        );
        expect(sub.paidBy, V3CommitmentFixture.partnerUserId);
        expect(sub.whoPays, 'ancy');
        expect(sub.splitJson, isNull);
        expect(
          reads(sub, V3CommitmentFixture.partnerUserId),
          CommitmentWhoPays.you,
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('Ancy saves You: Saba’s phone reads Ancy', (tester) async {
      final harness = await _LiveBillsHarness.create();
      await withClock(Clock.fixed(harness.seed.now), () async {
        final sub = await addGardener(
          tester,
          harness,
          pick: CommitmentWhoPays.you,
          onAncysPhone: true,
        );
        expect(sub.paidBy, V3CommitmentFixture.partnerUserId);
        expect(sub.whoPays, 'ancy');
        expect(
          reads(sub, V3CommitmentFixture.viewerUserId),
          CommitmentWhoPays.ancy,
        );
        expect(
          reads(sub, V3CommitmentFixture.partnerUserId),
          CommitmentWhoPays.you,
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('Both: half each, no split saved', (tester) async {
      final harness = await _LiveBillsHarness.create();
      await withClock(Clock.fixed(harness.seed.now), () async {
        final sub = await addGardener(
          tester,
          harness,
          pick: CommitmentWhoPays.both,
        );
        expect(sub.paidBy, 'split');
        expect(sub.whoPays, 'both');
        expect(sub.splitJson, isNull);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets(
        'a legacy split: opening changes nothing; Save makes it half each',
        (tester) async {
      final harness = await _LiveBillsHarness.create();
      await withClock(Clock.fixed(harness.seed.now), () async {
        final cook = harness.seed.subscriptions
            .firstWhere((s) => s.id == 'u9')
            .copyWith(
              splitJson: const Value<String?>('{"you":4500,"ancy":3000}'),
            );
        await harness.db.into(harness.db.localSubscriptions).insert(cook);
        var closed = false;
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: V3BillSheet(
            existingSubscription: cook,
            onEditCompleted: (_) => closed = true,
          ),
        );
        await _scrollSheetTo(tester, find.byKey(V3WhoPaysKeys.legacyLine));
        expect(
          find.text(
            'Saved with ₹4,500 and ₹3,000. Saving makes it half each.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        // Opening it wrote nothing.
        final before = await harness.db.getSubscriptionById('u9');
        expect(before!.splitJson, '{"you":4500,"ancy":3000}');

        await _scrollSheetTo(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(closed, isTrue);
        final after = await harness.db.getSubscriptionById('u9');
        expect(after!.splitJson, isNull);
        expect(after.whoPays, 'both');
        expect(after.amount, 7500);
      });
      await _teardownLiveApp(tester, harness);
    });
  });

  // ===========================================================================
  // V3.16a: Mark as paid and Skip this month, the Skipped list
  // ===========================================================================
  group('V3.16a — Skip this month', () {
    Future<String> addBill(
      _LiveBillsHarness harness,
      String id,
      String name,
      double amount,
      int day, {
      CommitmentKind kind = CommitmentKind.bill,
      bool paid = false,
    }) async {
      final c = ProviderContainer(overrides: harness.overrides());
      final ctrl = c.read(commitmentsControllerProvider);
      final r = await ctrl.addCommitment(
        id: id,
        kind: kind,
        name: name,
        amount: amount,
        dueDay: day,
        nextBillingDate: DateTime(2026, 10, day),
        category: 'Home',
        nowOverride: DateTime(2026, 10, 1),
      );
      if (paid) {
        await ctrl.markCommitmentPaid(
          id: r.subscriptionId,
          dueOn: '2026-10-${day.toString().padLeft(2, '0')}',
          nowOverride: DateTime(2026, 10, day),
        );
      }
      c.dispose();
      return r.subscriptionId;
    }

    Future<void> openBill(WidgetTester tester, String id) async {
      await tester.ensureVisible(find.byKey(V3BillsPage.billRowKey(id)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3BillsPage.billRowKey(id)));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'a bill still to pay: Mark as paid and Skip this month; Skip writes '
        'the month, shows "Skipped for October", lists it under Skipped in '
        'October, and Undo puts it all back', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      expect(harness.seed.now.month, 10);
      expect(harness.seed.now.day, 21);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final cook = await addBill(harness, 'cook', 'Cook', 7500, 25);
        await addBill(harness, 'wifi', 'Wi-Fi', 1178, 28);
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3BillsPage(),
        );
        expect(find.byKey(V3BillsPage.skippedSectionKey), findsNothing);
        await openBill(tester, cook);

        expect(find.byKey(V3BillItem.markPaidKey), findsOneWidget);
        expect(find.byKey(V3BillItem.skipKey), findsOneWidget);
        expect(find.byKey(V3BillItem.closeButtonKey), findsNothing);
        expect(find.bySemanticsLabel('Skip Cook for October'), findsOneWidget);
        // Burnt first, white second, side by side.
        expect(
          tester.getTopLeft(find.byKey(V3BillItem.markPaidKey)).dx,
          lessThan(tester.getTopLeft(find.byKey(V3BillItem.skipKey)).dx),
        );

        await tester.tap(find.byKey(V3BillItem.skipKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillItem.viewKey), findsNothing);
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(cook, '2026-10-25'))!
              .state,
          'skipped',
        );
        expect(
          (await harness.db.getSubscriptionById(cook))!.nextBillingDate,
          DateTime(2026, 11, 25),
        );
        expect(find.byKey(V3BillsPage.skippedSectionKey), findsOneWidget);
        expect(find.text('Skipped in October'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(V3BillsPage.skippedSectionKey),
            matching: find.text('Cook'),
          ),
          findsOneWidget,
        );

        // The toast's Undo (the list has its own).
        await tester.tap(find.text('Undo').last);
        await tester.pumpAndSettle();
        expect(
          await harness.db.getCommitmentPaymentByDueOn(cook, '2026-10-25'),
          isNull,
        );
        expect(
          (await harness.db.getSubscriptionById(cook))!.nextBillingDate,
          DateTime(2026, 10, 25),
        );
        expect(find.byKey(V3BillsPage.skippedSectionKey), findsNothing);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('a missed bill shows Missed and Skip this month; a paid or '
        'skipped bill shows only Close', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final laundry = await addBill(harness, 'laundry', 'Laundry', 1500, 20);
        final paid =
            await addBill(harness, 'milk', 'Milk', 2700, 6, paid: true);
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3BillsPage(),
        );
        await openBill(tester, laundry);
        expect(
          find.text('Missed · due Tue 20 Oct', findRichText: true),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3BillItem.skipKey));
        await tester.pumpAndSettle();
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(laundry, '2026-10-20'))!
              .state,
          'skipped',
        );

        // Skipped: Close only.
        await openBill(tester, laundry);
        expect(find.text('Skipped', findRichText: true), findsWidgets);
        expect(find.byKey(V3BillItem.skipKey), findsNothing);
        expect(find.byKey(V3BillItem.closeButtonKey), findsOneWidget);
        await tester.tap(find.byKey(V3BillItem.closeButtonKey));
        await tester.pumpAndSettle();

        // Paid: Close only.
        await openBill(tester, paid);
        expect(find.byKey(V3BillItem.markPaidKey), findsNothing);
        expect(find.byKey(V3BillItem.skipKey), findsNothing);
        expect(find.byKey(V3BillItem.closeButtonKey), findsOneWidget);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('a subscription gets the same pair and skips the same way',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final netflix = await addBill(
          harness,
          'netflix',
          'Netflix',
          649,
          26,
          kind: CommitmentKind.subscription,
        );
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3BillsPage(),
        );
        await openBill(tester, netflix);
        expect(find.byKey(V3BillItem.markPaidKey), findsOneWidget);
        await tester.tap(find.byKey(V3BillItem.skipKey));
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(netflix, '2026-10-26'))!
              .state,
          'skipped',
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('the Skipped list Undo brings the bill back after the toast '
        'is gone', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final cook = await addBill(harness, 'cook', 'Cook', 7500, 25);
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3BillsPage(),
        );
        await openBill(tester, cook);
        await tester.tap(find.byKey(V3BillItem.skipKey));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsNothing);

        final undo = find.byKey(V3BillsPage.skippedUndoKey(cook));
        await tester.ensureVisible(undo);
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Undo skip, Cook for October'),
          findsOneWidget,
        );
        await tester.tap(undo);
        await tester.pumpAndSettle();
        expect(find.text('Cook is back in October'), findsOneWidget);
        expect(find.byKey(V3BillsPage.skippedSectionKey), findsNothing);
        expect(
          (await harness.db.getSubscriptionById(cook))!.nextBillingDate,
          DateTime(2026, 10, 25),
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets("Saba's view: the joint bill lists at her half", (
      tester,
    ) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final c = ProviderContainer(overrides: harness.overrides());
        await c.read(commitmentsControllerProvider).addCommitment(
              id: 'rent',
              kind: CommitmentKind.bill,
              name: 'Rent',
              amount: 9000,
              dueDay: 27,
              nextBillingDate: DateTime(2026, 10, 27),
              category: 'Home',
              whoPays: CommitmentWhoPays.both,
              nowOverride: DateTime(2026, 10, 1),
            );
        await c
            .read(commitmentsControllerProvider)
            .skipCommitmentMonth(id: 'rent', nowOverride: harness.seed.now);
        c.dispose();
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3BillsPage(),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(V3BillsPage)),
        );
        expect(
          container.read(v3CurrentBillsPageOverviewProvider).skippedTotal,
          9000.0,
        );
        container.read(v3ViewProvider.notifier).pick(V3View.viewer);
        await tester.pumpAndSettle();
        final mine = container.read(v3CurrentBillsPageOverviewProvider);
        expect(mine.skippedTotal, 4500.0);
        expect(find.text('Skipped in October'), findsOneWidget);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('200% text on 320 x 568: the pair stacks, no overflow, Skip '
        'is reachable', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final cook = await addBill(harness, 'cook', 'Cook', 7500, 25);
        final sub = (await harness.db.getSubscriptionById(cook))!;
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(320, 568),
          textScale: 2.0,
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => V3BillItem.open(context, cook, fallback: sub),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final skip = find.byKey(V3BillItem.skipKey);
        await tester.ensureVisible(skip);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(skip).dy,
          greaterThan(tester.getTopLeft(find.byKey(V3BillItem.markPaidKey)).dy),
        );
        expect(tester.getSize(skip).height, greaterThanOrEqualTo(44.0));
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets("Home's missed stack: a missed bill's Skip this month skips "
        'it with the same toast', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final laundry = await addBill(harness, 'laundry', 'Laundry', 1500, 20);
        final sub = (await harness.db.getSubscriptionById(laundry))!;
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: V3MissedStack(
                items: <V3MissedStackItem>[
                  V3MissedStackItem(
                    kind: V3MissedStackKind.bill,
                    id: '$laundry|2026-10-20',
                    name: 'Laundry',
                    amount: 1500,
                    dueDate: DateTime(2026, 10, 20),
                    dueOn: '2026-10-20',
                    subscription: sub,
                  ),
                ],
              ),
            ),
          ),
        );
        expect(find.bySemanticsLabel('Skip Laundry for October'), findsOneWidget);
        await tester.tap(find.byKey(V3MissedStack.secondaryButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(laundry, '2026-10-20'))!
              .state,
          'skipped',
        );
      });
      await _teardownLiveApp(tester, harness);
    });
  });
  group('V3.16b — loans Skip this month', () {
    Future<String> addLoan(
      _LiveBillsHarness harness,
      String id,
      String name, {
      int day = 25,
      double amount = 25201,
      CommitmentLoanType type = CommitmentLoanType.bank,
    }) async {
      final c = ProviderContainer(overrides: harness.overrides());
      final r = await c.read(commitmentsControllerProvider).addLoan(
            id: id,
            name: name,
            loanType: type,
            lender: 'Cred',
            amount: amount,
            dueDay: day,
            nextBillingDate: DateTime(2026, 10, day),
            totalInstallments: 48,
            paidInstallments: 14,
            firstEmiMonth: '2025-08',
            nowOverride: DateTime(2026, 10, 1),
          );
      c.dispose();
      return r.subscriptionId;
    }

    Widget opener(String id) => Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => V3LoanItem.open(context, id),
                child: const Text('open'),
              ),
            ),
          ),
        );

    testWidgets(
        'a loan EMI still to pay: Mark as paid and Skip this month; Skip '
        'shows "Skipped for October", lists it under Skipped in October with '
        'the quiet line on the sheet, and the list\'s Undo puts it back',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final id = await addLoan(harness, 'wedding', 'Wedding loan');
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1800),
          home: const V3LoansPage(hasBottomNav: false),
        );
        expect(find.byKey(V3LoansPage.skippedSectionKey), findsNothing);
        final row = find.byKey(V3LoansPage.loanRowKey(id));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();

        final skip = find.byKey(V3LoanView.skipKey);
        await tester.ensureVisible(skip);
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.markPaidKey), findsOneWidget);
        expect(
          find.bySemanticsLabel('Skip Wedding loan for October'),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(find.byKey(V3LoanView.markPaidKey)).dx,
          lessThan(tester.getTopLeft(skip).dx),
        );
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.pageKey), findsNothing);
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(id, '2026-10-25'))!
              .state,
          'skipped',
        );
        expect(find.byKey(V3LoansPage.skippedSectionKey), findsOneWidget);
        expect(find.text('Skipped in October'), findsOneWidget);
        expect(find.byKey(V3LoansPage.loanRowKey(id)), findsNothing);

        // The sheet again: the quiet line, no pair.
        final skippedRow = find.byKey(V3LoansPage.skippedRowKey(id));
        await tester.ensureVisible(skippedRow);
        await tester.tap(skippedRow);
        await tester.pumpAndSettle();
        expect(
          find.text('Skipped for October. The last EMI moves out a month.'),
          findsOneWidget,
        );
        expect(find.byKey(V3LoanView.skipKey), findsNothing);
        expect(find.byKey(V3LoanView.markPaidKey), findsNothing);
        expect(find.text('AUG 2029'), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 4));

        final undo = find.byKey(V3LoansPage.skippedUndoKey(id));
        await tester.ensureVisible(undo);
        await tester.tap(undo);
        await tester.pumpAndSettle();
        expect(find.text('Wedding loan is back in October'), findsOneWidget);
        expect(
          await harness.db.getCommitmentPaymentByDueOn(id, '2026-10-25'),
          isNull,
        );
        expect(find.byKey(V3LoansPage.skippedSectionKey), findsNothing);
        expect(find.byKey(V3LoansPage.loanRowKey(id)), findsOneWidget);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('the toast\'s Undo after a skip from the sheet', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final id = await addLoan(
          harness,
          'iphone',
          'iPhone EMI',
          amount: 6658,
          type: CommitmentLoanType.cardEmi,
        );
        await _pumpLiveApp(tester, harness: harness, home: opener(id));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final skip = find.byKey(V3LoanView.skipKey);
        await tester.ensureVisible(skip);
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(
          await harness.db.getCommitmentPaymentByDueOn(id, '2026-10-25'),
          isNull,
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('a missed EMI: Skip this month on the Loans card and on the '
        "loan's missed card", (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final car = await addLoan(harness, 'car', 'Car loan', day: 18);
        final wedding =
            await addLoan(harness, 'wedding', 'Wedding loan', day: 20);
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1400),
          home: const V3LoansPage(hasBottomNav: false),
        );
        expect(find.byKey(V3LoansPage.missedSkipButtonKey), findsOneWidget);
        expect(
          find.bySemanticsLabel('Skip Car loan for October'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3LoansPage.missedSkipButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(car, '2026-10-18'))!
              .state,
          'skipped',
        );
        // The wedding loan is the missed one now.
        expect(
          find.bySemanticsLabel('Skip Wedding loan for October'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 4));

        await _pumpLiveApp(tester, harness: harness, home: opener(wedding));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.missedCardKey), findsOneWidget);
        expect(find.byKey(V3LoanView.skipKey), findsNothing);
        await tester.tap(find.byKey(V3LoanView.missedSkipButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(wedding, '2026-10-20'))!
              .state,
          'skipped',
        );
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets('200% text on 320 x 568: the pair stacks, nothing overflows, '
        'Skip is at least 44 high', (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final id = await addLoan(harness, 'wedding', 'Wedding loan');
        await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(320, 568),
          textScale: 2.0,
          home: opener(id),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final skip = find.byKey(V3LoanView.skipKey);
        await tester.ensureVisible(skip);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getTopLeft(skip).dy,
          greaterThan(tester.getTopLeft(find.byKey(V3LoanView.markPaidKey)).dy),
        );
        expect(tester.getSize(skip).height, greaterThanOrEqualTo(44.0));
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Skipped for October'), findsOneWidget);
      });
      await _teardownLiveApp(tester, harness);
    });

    testWidgets("Home's missed stack: a missed EMI's Skip this month sits "
        'between Mark it paid and Remind me tonight and skips it',
        (tester) async {
      final harness = await _LiveBillsHarness.create(seedCommitments: false);
      await withClock(Clock.fixed(harness.seed.now), () async {
        final id = await addLoan(harness, 'wedding', 'Wedding loan', day: 20);
        final sub = (await harness.db.getSubscriptionById(id))!;
        await _pumpLiveApp(
          tester,
          harness: harness,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: V3MissedStack(
                items: <V3MissedStackItem>[
                  V3MissedStackItem(
                    kind: V3MissedStackKind.emi,
                    id: '$id|2026-10-20',
                    name: 'Wedding loan',
                    amount: 25201,
                    dueDate: DateTime(2026, 10, 20),
                    dueOn: '2026-10-20',
                    subscription: sub,
                  ),
                ],
              ),
            ),
          ),
        );
        final skip = find.byKey(V3MissedStack.skipEmiButtonKey);
        expect(skip, findsOneWidget);
        expect(find.text('Remind me tonight'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Skip Wedding loan for October'),
          findsOneWidget,
        );
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(find.text('Skipped for October'), findsOneWidget);
        expect(
          (await harness.db.getCommitmentPaymentByDueOn(id, '2026-10-20'))!
              .state,
          'skipped',
        );
      });
      await _teardownLiveApp(tester, harness);
    });
  });
}
