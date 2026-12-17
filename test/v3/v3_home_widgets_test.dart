import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/add/add_flow.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/features/calendar/calendar_screen.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/expenses_screen.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/lists/lists_screen.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/features/subscriptions/subscriptions_screen.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/charts/v3_time_strip.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/launch/v3_launch_handoff.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/widgets/money_left_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

part 'launch_to_home_cases.dart';

class _EnabledV3ShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _TestAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser user;
  _TestAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Priya',
    String email = 'priya@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _TestActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_v3';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _TestHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool hasPartner;
  _TestHasPartnerNotifier(this.hasPartner);

  @override
  bool build() => hasPartner;
}

class _TestUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _TestUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _TestPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _TestMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _TestMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

final _kTestHome = LocalHome(
  id: 'home_v3',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

class _RecordingSubscriptionController extends Fake
    implements SubscriptionController {
  final List<String> renewedIds = <String>[];
  final List<Map<String, Object?>> updatedCalls = <Map<String, Object?>>[];
  final ValueNotifier<List<LocalSubscription>>? liveSubs;

  _RecordingSubscriptionController({this.liveSubs});

  @override
  Future<String?> renewOrPaySubscription(
    String id, {
    required bool isPrivate,
    bool logExpense = false,
  }) async {
    renewedIds.add(id);
    if (liveSubs != null) {
      liveSubs!.value = liveSubs!.value.map((s) {
        if (s.id != id) return s;
        return s.copyWith(
          nextBillingDate: DateTime(
            s.nextBillingDate.year,
            s.nextBillingDate.month + 1,
            s.nextBillingDate.day,
          ),
        );
      }).toList();
    }
    return null;
  }

  @override
  Future<void> updateSubscription({
    required String id,
    required String name,
    required double amount,
    String? currency,
    String billingCycle = 'monthly',
    required DateTime nextBillingDate,
    String? category,
    required bool isPrivate,
    DateTime? endDate,
    String? paidBy,
    String? financedThrough,
    int? totalInstallments,
    int? paidInstallments,
  }) async {
    updatedCalls.add(<String, Object?>{
      'id': id,
      'name': name,
      'nextBillingDate': nextBillingDate,
    });
    if (liveSubs != null) {
      liveSubs!.value = liveSubs!.value.map((s) {
        if (s.id != id) return s;
        return s.copyWith(nextBillingDate: nextBillingDate);
      }).toList();
    }
  }
}

class _RecordingCommitmentsController extends Fake
    implements CommitmentsController {
  final List<String> markedIds = <String>[];
  int undoCount = 0;
  final ValueNotifier<List<LocalSubscription>> liveSubs;

  _RecordingCommitmentsController({required this.liveSubs});

  @override
  Future<CommitmentMutationResult> markCommitmentPaid({
    required String id,
    String? dueOn,
    String? paidOn,
    double? amount,
    CommitmentPaymentSource source = CommitmentPaymentSource.exact,
    bool? isPrivateOverride,
    DateTime? nowOverride,
  }) async {
    markedIds.add(id);
    final before = List<LocalSubscription>.of(liveSubs.value);
    liveSubs.value = liveSubs.value.map((s) {
      if (s.id != id) return s;
      return s.copyWith(
        nextBillingDate: DateTime(
          s.nextBillingDate.year,
          s.nextBillingDate.month + 1,
          s.nextBillingDate.day,
        ),
      );
    }).toList();
    return CommitmentMutationResult(
      subscriptionId: id,
      paymentId: 'pay_$id',
      dueOn: dueOn,
      onUndo: () async {
        undoCount++;
        liveSubs.value = before;
      },
    );
  }
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _RecordingListController extends Fake implements ListController {
  final List<(String id, bool completed)> toggles = <(String, bool)>[];
  final StreamController<List<LocalListItem>>? itemsStream;
  List<LocalListItem> currentItems;

  _RecordingListController({
    this.itemsStream,
    this.currentItems = const <LocalListItem>[],
  });

  @override
  Future<void> ensureDefaultLists() async {}

  @override
  Future<void> toggleItem({
    required String itemId,
    required bool isCompleted,
    String? itemTitle,
    String? listName,
  }) async {
    toggles.add((itemId, isCompleted));
    if (itemsStream != null) {
      currentItems = currentItems.map((item) {
        if (item.id != itemId) return item;
        return item.copyWith(isCompleted: isCompleted);
      }).toList();
      itemsStream!.add(currentItems);
    }
  }
}

final _kNow = DateTime(2026, 10, 21, 18, 30);

LocalSubscription _makeBill({
  required String id,
  required String name,
  required double amount,
  required DateTime due,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_v3',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: due,
    category: 'Utilities',
    isActive: true,
    isPrivate: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

List<Override> _buildHomeOverrides({
  String viewerName = 'Priya',
  String partnerName = 'Rohan',
  bool hasPartner = true,
  double? monthlyBudget = 50000,
  List<LocalExpense> expenses = const <LocalExpense>[],
  List<LocalSubscription> subscriptions = const <LocalSubscription>[],
  List<LocalCalendarEvent> calendarEvents = const <LocalCalendarEvent>[],
  List<Routine> routines = const <Routine>[],
  List<RoutineEvent> routineEvents = const <RoutineEvent>[],
  List<LocalList> lists = const <LocalList>[],
  List<LocalListItem> listItems = const <LocalListItem>[],
  Stream<List<LocalListItem>>? listItemsStream,
  SubscriptionController? subController,
  CommitmentsController? commitmentsController,
  ListController? listController,
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kTestHome)),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _TestAuthNotifier(
        CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: viewerName,
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_TestActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _TestHasPartnerNotifier(hasPartner),
    ),
    userProfileProvider.overrideWith(
      () => _TestUserProfileNotifier(
        UserProfileState(displayName: viewerName, email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _TestPartnerProfileNotifier(
        PartnerProfileState(displayName: partnerName, userId: 'user_rohan'),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _TestMonthlyBudgetNotifier(monthlyBudget),
    ),
    activeHomeExpensesProvider.overrideWith((ref) => Stream.value(expenses)),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(subscriptions),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(calendarEvents),
    ),
    activeHomeRoutinesProvider.overrideWith((ref) => Stream.value(routines)),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(routineEvents),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeListsProvider.overrideWith((ref) => Stream.value(lists)),
    activeHomeListItemsProvider.overrideWith(
      (ref, listId) => listItemsStream ?? Stream.value(listItems),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => listItemsStream ?? Stream.value(listItems),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(
      listController ?? _RecordingListController(),
    ),
    if (subController != null)
      subscriptionControllerProvider.overrideWithValue(subController),
    if (commitmentsController != null)
      commitmentsControllerProvider.overrideWithValue(commitmentsController),
  ];
}

Widget _wrapMaterial(
  Widget child, {
  List<Override> overrides = const <Override>[],
  Size size = const Size(393, 852),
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
          autoDismiss: false,
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  group('HomeWidgetRegistry', () {
    test('registers all 15 HomeWidgetKind values and hides future-phase kinds', () {
      // V3.12i: mood, documents, routines and freeTogether.
      expect(HomeWidgetKind.values.length, equals(15));
      for (final kind in HomeWidgetKind.values) {
        expect(HomeWidgetRegistry.entries.containsKey(kind), isTrue);
      }

      final dummyData = V3HomeData(
        viewer: const V3AvatarPerson(name: 'Priya'),
        partner: const V3AvatarPerson(name: 'Rohan'),
        headline: ('Free at 7:30.', 'Movie night?'),
        spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
        bills: const V3BillsWidgetData.empty(),
        nextPlan: V3NextPlanWidgetData(now: DateTime(2026, 10, 21, 18, 30)),
        todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
      );

      // Kinds whose data does not exist yet MUST report unavailable.
      for (final unavailable in <HomeWidgetKind>[
        HomeWidgetKind.bigDays,
        HomeWidgetKind.goal,
        HomeWidgetKind.savings,
      ]) {
        expect(
          HomeWidgetRegistry.specFor(unavailable).isAvailable(dummyData),
          isFalse,
          reason: '${unavailable.name} must report unavailable until its phase',
        );
      }

      // V3.12p: Money left is not offered in Add a widget until income has
      // landed this month; once on Home it stays (day-one state).
      final moneyLeft = HomeWidgetRegistry.specFor(HomeWidgetKind.moneyLeft);
      expect(moneyLeft.isOffered(dummyData), isFalse,
          reason: 'no Money left data: not offered');
      expect(
        moneyLeft.isOffered(dummyData.copyWith(
          moneyLeft: const V3MoneyLeftWidgetData.empty(),
        )),
        isFalse,
        reason: 'no income yet: not offered',
      );
      expect(
        moneyLeft.isOffered(dummyData.copyWith(
          moneyLeft:
              const V3MoneyLeftWidgetData(left: 207363, hasIncome: true),
        )),
        isTrue,
      );
      expect(moneyLeft.isAvailable(dummyData), isTrue,
          reason: 'one already on Home shows its day-one state');
      expect(HomeWidgetRegistry.defaultOrder,
          isNot(contains(HomeWidgetKind.moneyLeft)));

      // V3.1d: habit and photo are available; loanFree is hidden when loanFree == null
      // and available when active EMIs exist.
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.habit).isAvailable(dummyData),
        isTrue,
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.habit).isTall,
        isTrue,
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.photo).isAvailable(dummyData),
        isTrue,
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.loanFree).isAvailable(dummyData),
        isFalse,
      );

      final withEmiData = V3HomeData(
        viewer: const V3AvatarPerson(name: 'Priya'),
        partner: const V3AvatarPerson(name: 'Rohan'),
        headline: ('Free at 7:30.', 'Movie night?'),
        spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
        bills: const V3BillsWidgetData.empty(),
        nextPlan: V3NextPlanWidgetData(now: DateTime(2026, 10, 21, 18, 30)),
        todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
        loanFree: V3LoanFreeWidgetData(
          remainingAmount: 2330000,
          totalAmount: 4390000,
          lastInstalmentMonth: DateTime(2029, 8, 1),
          candleCounts: const <num>[48, 40, 32, 24, 16, 8],
          paidCandleCount: 2,
        ),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.loanFree).isAvailable(withEmiData),
        isTrue,
      );

      final visible = HomeWidgetRegistry.resolveAvailableKinds(dummyData);
      expect(
        visible,
        equals(const <HomeWidgetKind>[
          HomeWidgetKind.spent,
          HomeWidgetKind.bills,
          HomeWidgetKind.nextPlan,
          HomeWidgetKind.habit,
          HomeWidgetKind.todo,
          HomeWidgetKind.photo,
        ]),
      );

      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.spent).size,
        equals(HomeWidgetSize.half),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.bills).size,
        equals(HomeWidgetSize.half),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.nextPlan).size,
        equals(HomeWidgetSize.wide),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.habit).size,
        equals(HomeWidgetSize.half),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.photo).size,
        equals(HomeWidgetSize.half),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.loanFree).size,
        equals(HomeWidgetSize.half),
      );
      expect(
        HomeWidgetRegistry.specFor(HomeWidgetKind.todo).size,
        equals(HomeWidgetSize.wide),
      );
    });
  });

  group('V3HomeGrid & V3Home page geometry and live profile names', () {
    testWidgets('393dp viewport renders 353dp content, 170.5dp half columns with 12dp gap, live names, Edit Home & foot line', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            overrides: _buildHomeOverrides(
              viewerName: 'Meera',
              partnerName: 'Kabir',
              expenses: <LocalExpense>[
                LocalExpense(
                  id: 'e1',
                  homeId: 'home_v3',
                  title: 'Groceries',
                  amount: 12000,
                  currency: 'INR',
                  paidBy: 'user_priya',
                  splitRatio: 0.5,
                  isTransfer: false,
                  expenseDate: _kNow,
                  createdAt: _kNow,
                ),
                // Transfer expense must be excluded from Spent!
                LocalExpense(
                  id: 'e_transfer',
                  homeId: 'home_v3',
                  title: 'Settlement',
                  amount: 9000,
                  currency: 'INR',
                  paidBy: 'user_priya',
                  splitRatio: 1.0,
                  isTransfer: true,
                  expenseDate: _kNow,
                  createdAt: _kNow,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Live uppercase profile names — never hardcoded Saba/Ancy.
        // Saba ∞ Ancy (V3.12c): the loop sits between the names.
        expect(find.text('MEERA\uFFFCKABIR'), findsOneWidget);
        expect(find.byKey(CovePairNames.loopKey), findsOneWidget);
        expect(find.textContaining('SABA'), findsNothing);
        expect(find.textContaining('ANCY'), findsNothing);

        // Spent excludes transfer: ₹12K, not ₹21K.
        expect(find.text('₹12K', findRichText: true), findsOneWidget);

        // Two half columns (170.5dp each with 12dp gap = 353dp) + wide widgets (353dp).
        final spentRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
        );
        final billsRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
        );
        final nextPlanRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.nextPlan)),
        );
        final habitRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.habit)),
        );
        final photoRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
        );
        final todoRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.todo)),
        );

        expect(spentRect.left, closeTo(20.0, 0.01));
        expect(spentRect.width, closeTo(170.5, 0.01));
        expect(billsRect.width, closeTo(170.5, 0.01));
        expect(billsRect.left - spentRect.right, closeTo(12.0, 0.01));
        expect(nextPlanRect.width, closeTo(353.0, 0.01));
        expect(habitRect.width, closeTo(170.5, 0.01));
        expect(photoRect.width, closeTo(170.5, 0.01));
        expect(photoRect.left - habitRect.right, closeTo(12.0, 0.01));
        expect(todoRect.width, closeTo(353.0, 0.01));
        expect(nextPlanRect.top - spentRect.bottom, closeTo(12.0, 0.01));
        expect(habitRect.top - nextPlanRect.bottom, closeTo(12.0, 0.01));
        expect(todoRect.top - habitRect.bottom, closeTo(12.0, 0.01));

        // Edit Home pill and foot line sit below the taller grid — scroll to reveal.
        await tester.scrollUntilVisible(
          find.byKey(V3Home.footLineKey),
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Edit Home pill (>= 48dp tap target) and foot line.
        final editPillFinder = find.byKey(V3Home.editHomePillKey);
        expect(editPillFinder, findsOneWidget);
        expect(find.text('Edit Home'), findsOneWidget);
        final editSize = tester.getSize(editPillFinder);
        expect(editSize.height, greaterThanOrEqualTo(48.0));
        expect(editSize.width, greaterThanOrEqualTo(48.0));

        expect(find.text('Two lives. One calm home.'), findsOneWidget);
      });
    });

    testWidgets('solo home renders viewer name only without "&"', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            overrides: _buildHomeOverrides(
              viewerName: 'Ananya',
              hasPartner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ANANYA'), findsOneWidget);
        expect(find.textContaining('&'), findsNothing);
        expect(find.byKey(CovePairNames.loopKey), findsNothing);
      });
    });
  });

  group('V3SpentWidget states, over = ink and ahead of pace = burnt (V3.12f), navigation & semantics', () {
    Color extractAmountColor(WidgetTester tester) {
      final richTexts = tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(V3SpentWidget.amountKey),
          matching: find.byType(RichText),
        ),
      );
      return richTexts.first.text.style!.color!;
    }

    testWidgets('ink figure on pace, burnt when ahead of pace, ink again when over budget', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        // 1. Under budget, not ahead of pace -> ink.
        await tester.pumpWidget(
          _wrapMaterial(
            const SizedBox(
              width: 170.5,
              child: V3SpentWidget(
                data: V3SpentWidgetData(spent: 38400, budget: 50000),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(extractAmountColor(tester), equals(V3Colors.ink));
        expect(find.byKey(V3SpentWidget.budgetPillKey), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(V3SpentWidget.cardKey)).label,
          equals('Spent ₹38.4K of ₹50K budget this month.'),
        );

        // 2. Ahead of pace and under budget -> burnt, nothing else changes.
        await tester.pumpWidget(
          _wrapMaterial(
            const SizedBox(
              width: 170.5,
              child: V3SpentWidget(
                data: V3SpentWidgetData(
                  spent: 38400,
                  budget: 50000,
                  isAheadOfPace: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(extractAmountColor(tester), equals(V3Colors.burnt));
        expect(find.byKey(V3SpentWidget.overOutlineKey), findsNothing);

        // 3. Over budget (₹52.3K of ₹50K, also ahead of pace) -> ink (V3.12f).
        await tester.pumpWidget(
          _wrapMaterial(
            const SizedBox(
              width: 170.5,
              child: V3SpentWidget(
                data: V3SpentWidgetData(
                  spent: 52300,
                  budget: 50000,
                  isAheadOfPace: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(extractAmountColor(tester), equals(V3Colors.ink));
        expect(
          tester.getSemantics(find.byKey(V3SpentWidget.cardKey)).label,
          equals('Spent ₹52.3K, ₹2.3K over the budget'),
        );

        // 4. No budget -> budget text hidden, figure is ink.
        await tester.pumpWidget(
          _wrapMaterial(
            const SizedBox(
              width: 170.5,
              child: V3SpentWidget(
                data: V3SpentWidgetData(spent: 4200),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(V3SpentWidget.budgetPillKey), findsNothing);
        expect(extractAmountColor(tester), equals(V3Colors.ink));
        expect(
          tester.getSemantics(find.byKey(V3SpentWidget.cardKey)).label,
          equals('Spent ₹4.2K this month, no budget set.'),
        );
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('tapping Spent opens ExpensesScreen', (tester) async {
      await tester.pumpWidget(
        _wrapMaterial(
          const SizedBox(
            width: 170.5,
            child: V3SpentWidget(
              data: V3SpentWidgetData(spent: 18500, budget: 50000),
            ),
          ),
          overrides: _buildHomeOverrides(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3SpentWidget.cardKey));
      await tester.pumpAndSettle();

      expect(find.byType(ExpensesScreen), findsOneWidget);
    });

    testWidgets('V3.12p: tapping Money left opens the page Spent opens',
        (tester) async {
      await tester.pumpWidget(
        _wrapMaterial(
          const SizedBox(
            width: 353,
            child: V3MoneyLeftWidget(
              data: V3MoneyLeftWidgetData(left: 207363, hasIncome: true),
            ),
          ),
          overrides: _buildHomeOverrides(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3MoneyLeftWidget.cardKey));
      await tester.pumpAndSettle();

      expect(find.byType(ExpensesScreen), findsOneWidget);
    });
  });

  group('V3BillsWidget states, mark-paid + undo flow, navigation & semantics', () {
    testWidgets('marks next commitment paid via SubscriptionController and undoes cleanly via V3Toast', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final carInsurance = _makeBill(
          id: 'bill_car',
          name: 'Car insurance',
          amount: 3600,
          due: DateTime(2026, 10, 22),
        );
        final paidRent = _makeBill(
          id: 'bill_rent',
          name: 'House rent',
          amount: 142400,
          due: DateTime(2026, 11, 2),
        );

        final liveSubs = ValueNotifier<List<LocalSubscription>>(
          <LocalSubscription>[carInsurance, paidRent],
        );
        addTearDown(liveSubs.dispose);
        final subCtrl = _RecordingSubscriptionController(liveSubs: liveSubs);
        final commitCtrl = _RecordingCommitmentsController(liveSubs: liveSubs);

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            ValueListenableBuilder<List<LocalSubscription>>(
              valueListenable: liveSubs,
              builder: (context, subs, _) {
                final billsData = computeV3HomeBillsFromV17(
                  subscriptions: subs,
                  now: _kNow,
                );
                return _wrapMaterial(
                  SizedBox(
                    width: 170.5,
                    child: V3BillsWidget(data: billsData),
                  ),
                  overrides: _buildHomeOverrides(
                    subscriptions: subs,
                    subController: subCtrl,
                    commitmentsController: commitCtrl,
                  ),
                );
              },
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('CAR INSURANCE'), findsOneWidget);
          expect(find.text('₹3.6K left of ₹1.46L', findRichText: true), findsOneWidget);

          final markBtn = find.byKey(V3BillsWidget.markPaidButtonKey);
          expect(markBtn, findsOneWidget);
          final markSize = tester.getSize(markBtn);
          expect(markSize.width, greaterThanOrEqualTo(48.0));
          expect(markSize.height, greaterThanOrEqualTo(48.0));
          final billsSemantics = tester
              .getSemantics(find.byKey(V3BillsWidget.cardKey))
              .getSemanticsData();
          expect(
            billsSemantics.label,
            equals(
              'Bills: ₹3.6K left of ₹1.46L this month, Car insurance due 22 Oct.',
            ),
          );
          final billsCustomActions =
              (billsSemantics.customSemanticsActionIds ?? const <int>[])
                  .map((id) => CustomSemanticsAction.getAction(id)?.label)
                  .whereType<String>()
                  .toList();
          expect(billsCustomActions, contains('Mark Car insurance paid'));

          // Tap check circle -> opens V3DidYouPaySheet -> marks paid, flips card to All paid!, shows V3Toast with Undo.
          await tester.tap(markBtn);
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(commitCtrl.markedIds, equals(<String>['bill_car']));
          expect(find.text('All paid!'), findsOneWidget);
          expect(
            find.text('Nothing due till 2 Nov', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('Saved.'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);

          // Tap Undo -> restores commitment due date and returns card to To pay!
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();

          expect(commitCtrl.undoCount, equals(1));
          expect(find.text('CAR INSURANCE'), findsOneWidget);
        });
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'tapping Bills card body opens V3BillsPage whether the v3 shell flag is on or off (never SubscriptionsScreen)',
        (tester) async {
      final allPaidData = V3BillsWidgetData(
        state: V3BillsState.allPaid,
        totalMonthAmount: 146000,
        monthName: 'October',
        dueDate: DateTime(2026, 11, 2),
      );

      // Flag ON -> V3BillsPage
      await tester.pumpWidget(
        _wrapMaterial(
          SizedBox(
            width: 170.5,
            child: V3BillsWidget(data: allPaidData),
          ),
          overrides: <Override>[
            ..._buildHomeOverrides(),
            v3ShellProvider.overrideWith(_EnabledV3ShellFlag.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3BillsWidget.cardKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3BillsPage), findsOneWidget);

      Navigator.of(tester.element(find.byType(V3BillsPage))).pop();
      await tester.pumpAndSettle();

      // Tear down the first ProviderScope before mounting a second scope with
      // different override list length.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      // Flag OFF -> still the v3 page: v2 screens are reachable only from the v2 shell (V3.4k item 4)
      await tester.pumpWidget(
        _wrapMaterial(
          SizedBox(
            width: 170.5,
            child: V3BillsWidget(data: allPaidData),
          ),
          overrides: _buildHomeOverrides(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3BillsWidget.cardKey));
      await tester.pumpAndSettle();

      expect(find.byType(SubscriptionsScreen), findsNothing);
      expect(find.byType(V3BillsPage), findsOneWidget);
    });
  });

  group('V3NextPlanWidget calendar/routine selection, quiet empty state & navigation', () {
    testWidgets('projects scheduled routine from todayDataProvider when no calendar event precedes it', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final weekdayRoutine = Routine(
          id: 'r1',
          homeId: 'home_v3',
          name: 'Evenings',
          days: const <int>[1, 2, 3, 4, 5], // 21 Oct 2026 is Wednesday (3)
          createdAt: DateTime(2026, 1, 1),
        );
        final walkBlock = RoutineEvent(
          id: 're1',
          routineId: 'r1',
          homeId: 'home_v3',
          title: 'Walk Lyla & Cabo',
          startMinutes: 19 * 60, // 7:00 PM (30 min from 6:30 PM)
          endMinutes: 19 * 60 + 45,
          owner: 'both',
          createdAt: DateTime(2026, 1, 1),
        );

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapMaterial(
              Consumer(
                builder: (context, ref, _) {
                  final homeData = ref.watch(v3HomeDataProvider);
                  return SizedBox(
                    width: 353,
                    child: V3NextPlanWidget(data: homeData.nextPlan),
                  );
                },
              ),
              overrides: _buildHomeOverrides(
                routines: <Routine>[weekdayRoutine],
                routineEvents: <RoutineEvent>[walkBlock],
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Walk Lyla & Cabo'), findsOneWidget);
          expect(find.text('in 30 min', findRichText: true), findsOneWidget);
          expect(find.byType(V3TimeStrip), findsOneWidget);
          expect(
            tester.getSemantics(find.byKey(V3NextPlanWidget.cardKey)).label,
            equals('Next plan: Walk Lyla & Cabo at 7:00 PM, in 30 min.'),
          );
        });
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('renders quiet one-line state when no plan exists today and opens the v3 Day page on tap', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapMaterial(
            SizedBox(
              width: 353,
              child: V3NextPlanWidget(
                data: V3NextPlanWidgetData(now: _kNow),
              ),
            ),
            overrides: _buildHomeOverrides(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nothing planned yet.'), findsOneWidget);
        expect(find.byType(V3TimeStrip), findsNothing);
        expect(
          tester.getSemantics(find.byKey(V3NextPlanWidget.cardKey)).label,
          equals('Next plan: Nothing planned yet.'),
        );

        await tester.tap(find.byKey(V3NextPlanWidget.cardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3CalendarDayPage), findsOneWidget);
        expect(find.byType(CalendarScreen), findsNothing);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('V3TodoWidget checkbox completion + undo, Add inline row & navigation', () {
    testWidgets('caps visible rows at 2, completes item with V3Toast Undo, and opens Add a to-do', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final semanticsHandle = tester.ensureSemantics();
      try {
        final list = LocalList(
          id: 'list_home',
          homeId: 'home_v3',
          name: 'General',
          isArchived: false,
          createdAt: _kNow,
          createdBy: 'user_priya',
        );
        final initialItems = <LocalListItem>[
          LocalListItem(
            id: 't1',
            homeId: 'home_v3',
            listId: 'list_home',
            title: 'Dishwasher tablets',
            isCompleted: false,
            owner: 'user_rohan',
            createdAt: _kNow,
            createdBy: 'user_rohan',
          ),
          LocalListItem(
            id: 't2',
            homeId: 'home_v3',
            listId: 'list_home',
            title: 'Gas cylinder',
            isCompleted: false,
            owner: 'user_priya',
            createdAt: _kNow,
            createdBy: 'user_priya',
          ),
          LocalListItem(
            id: 't3',
            homeId: 'home_v3',
            listId: 'list_home',
            title: 'Call plumber',
            isCompleted: false,
            createdAt: _kNow,
            createdBy: 'user_priya',
          ),
        ];

        final itemsStream = StreamController<List<LocalListItem>>.broadcast();
        addTearDown(itemsStream.close);
        final listCtrl = _RecordingListController(
          itemsStream: itemsStream,
          currentItems: initialItems,
        );

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapMaterial(
              Consumer(
                builder: (context, ref, _) {
                  final homeData = ref.watch(v3HomeDataProvider);
                  return SizedBox(
                    width: 353,
                    child: V3TodoWidget(data: homeData.todo),
                  );
                },
              ),
              overrides: _buildHomeOverrides(
                lists: <LocalList>[list],
                listItemsStream: itemsStream.stream,
                listController: listCtrl,
              ),
            ),
          );
          itemsStream.add(initialItems);
          await tester.pumpAndSettle();

          // Open count reflects all 3 open items while showing only the first 2 rows.
          expect(find.text('3 OPEN', findRichText: true), findsOneWidget);
          expect(find.text('Dishwasher tablets'), findsOneWidget);
          expect(find.text('Gas cylinder'), findsOneWidget);
          expect(find.text('Call plumber'), findsNothing);
          expect(
            tester.getSemantics(find.byKey(V3TodoWidget.headerButtonKey)).label,
            equals('To-do: 3 open, Dishwasher tablets and Gas cylinder.'),
          );

          final checkbox1 = find.byKey(V3TodoWidget.checkboxKey('t1'));
          final cbSize = tester.getSize(checkbox1);
          expect(cbSize.width, greaterThanOrEqualTo(48.0));
          expect(cbSize.height, greaterThanOrEqualTo(48.0));

          // Tap checkbox -> completes item & shows Undo toast.
          await tester.tap(checkbox1);
          await tester.pumpAndSettle();

          expect(listCtrl.toggles, equals(<(String, bool)>[('t1', true)]));
          expect(find.text('Ticked off Dishwasher tablets'), findsOneWidget);
          expect(find.text('2 OPEN', findRichText: true), findsOneWidget);
          expect(find.text('Call plumber'), findsOneWidget);

          // Tap Undo -> uncompletes item!
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();
          expect(
            listCtrl.toggles,
            equals(<(String, bool)>[('t1', true), ('t1', false)]),
          );
          expect(find.text('Dishwasher tablets'), findsOneWidget);

          // Tap "Add to the list" -> opens Add a to-do (V3.8d) on General.
          await tester.tap(find.byKey(V3TodoWidget.addRowKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3AddTodoSheet), findsOneWidget);
          expect(find.byType(AddFlow), findsNothing);
          expect(
            tester
                .widget<V3Chip>(find.byKey(V3AddTodoSheet.chipKey('list_home')))
                .selected,
            isTrue,
          );
        });
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('tapping To-do header opens ListsScreen and 0 open renders ALL DONE', (tester) async {
      await tester.pumpWidget(
        _wrapMaterial(
          const SizedBox(
            width: 353,
            child: V3TodoWidget(
              data: V3TodoWidgetData(
                openCount: 0,
                items: <V3TodoItemEntry>[],
              ),
            ),
          ),
          overrides: _buildHomeOverrides(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ALL DONE'), findsOneWidget);
      await tester.tap(find.byKey(V3TodoWidget.headerButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(ListsScreen), findsOneWidget);
    });
  });

  group('Saba ∞ Ancy header (V3.12c)', () {
    Future<void> pumpHeader(
      WidgetTester tester, {
      required double width,
      required double textScale,
      required bool hasPartner,
      List<Override> extra = const <Override>[],
    }) async {
      final size = Size(width, 852);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            size: size,
            textScale: textScale,
            overrides: [
              ..._buildHomeOverrides(
                viewerName: 'Saba',
                partnerName: 'Ancy',
                hasPartner: hasPartner,
              ),
              ...extra,
            ],
          ),
        );
        await tester.pumpAndSettle();
      });
    }

    // V3.21p: the bell (Ancy's 5 Dec Home) opens Activity; its dot is
    // PROPOSED 3.
    List<Override> bell({required bool hasNew}) => [
          v3ActivityHasNewProvider.overrideWithValue(hasNew),
          v3ActivityItemsProvider.overrideWith(
            (ref) => Stream.value(const <FormattedActivityItem>[]),
          ),
        ];

    group('V3.21p: the bell', () {
      for (final width in const [320.0, 393.0]) {
        for (final hasNew in const [false, true]) {
          testWidgets(
              'header golden ${hasNew ? 'with' : 'without'} the dot at '
              '${width.toInt()}', (tester) async {
            await pumpHeader(tester,
                width: width,
                textScale: 1,
                hasPartner: true,
                extra: bell(hasNew: hasNew));
            expect(find.byKey(V3Home.bellDotKey),
                hasNew ? findsOneWidget : findsNothing);
            await expectLater(
              find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == '_V3HomeHeaderBar',
              ),
              matchesGoldenFile('../golden/goldens/v3_21p_home_bell_'
                  '${hasNew ? 'dot' : 'no_dot'}.${width.toInt()}dp.light.png'),
            );
          });
        }
        for (final scale in const [1.0, 2.0]) {
          testWidgets(
              'bell and gear never clip at ${width.toInt()} wide, ${scale}x',
              (tester) async {
            await pumpHeader(tester,
                width: width,
                textScale: scale,
                hasPartner: true,
                extra: bell(hasNew: true));
            expect(tester.takeException(), isNull);
            final b = tester.getRect(find.byKey(V3Home.bellButtonKey));
            final g = tester.getRect(find.byKey(V3Home.settingsButtonKey));
            expect(b.width, greaterThanOrEqualTo(48));
            expect(b.height, greaterThanOrEqualTo(48));
            expect(g.width, greaterThanOrEqualTo(48));
            expect(b.right, lessThanOrEqualTo(g.left + 0.01));
            expect(g.right, lessThanOrEqualTo(width - 20 + 0.01));
            final dot = tester.getRect(find.byKey(V3Home.bellDotKey));
            expect(dot.size, const Size(9, 9));
            expect(b.contains(dot.center), isTrue);
            expect(find.text('SABA\uFFFCANCY'), findsOneWidget);
          });
        }
      }

      testWidgets('the header height and the headline do not move',
          (tester) async {
        await pumpHeader(tester,
            width: 393, textScale: 1, hasPartner: true,
            extra: bell(hasNew: true));
        final header = find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_V3HomeHeaderBar');
        expect(tester.getSize(header).height, 48);
        final g = tester.getRect(find.byKey(V3Home.settingsButtonKey));
        final b = tester.getRect(find.byKey(V3Home.bellButtonKey));
        expect(b.top, g.top);
        expect(b.height, g.height);
      });

      testWidgets('screen reader: "Activity", with "new" when the dot shows',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pumpHeader(tester,
            width: 393, textScale: 1, hasPartner: true,
            extra: bell(hasNew: true));
        expect(
          tester.getSemantics(find.byKey(V3Home.bellButtonKey)),
          matchesSemantics(
            label: 'Activity',
            value: 'new',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
        await pumpHeader(tester,
            width: 393, textScale: 1, hasPartner: true,
            extra: bell(hasNew: false));
        expect(
          tester.getSemantics(find.byKey(V3Home.bellButtonKey)),
          matchesSemantics(
            label: 'Activity',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
        handle.dispose();
      });

      testWidgets('a tap opens Activity with the back arrow', (tester) async {
        await pumpHeader(tester,
            width: 393, textScale: 1, hasPartner: true,
            extra: bell(hasNew: true));
        await withClock(Clock.fixed(_kNow), () async {
          await tester.tap(find.byKey(V3Home.bellButtonKey));
          await tester.pumpAndSettle();
        });
        expect(find.byKey(V3ActivityPage.pageKey), findsOneWidget);
        expect(find.text('Activity'), findsWidgets);
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        expect(nav.canPop(), isTrue);
      });
    });

    for (final width in const [320.0, 393.0]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('two members at ${width.toInt()} wide, ${scale}x text',
            (tester) async {
          final handle = tester.ensureSemantics();
          await pumpHeader(tester,
              width: width, textScale: scale, hasPartner: true);
          expect(tester.takeException(), isNull);
          expect(find.text('SABA\uFFFCANCY'), findsOneWidget);
          final loop = find.byKey(CovePairNames.loopKey);
          expect(loop, findsOneWidget);
          // Cap height: 0.72 em of the caps, before text scaling.
          final fs = V3Text.widgetCaps.fontSize!;
          final logo = tester.widget<CoveLogo>(loop);
          expect(logo.size.height, closeTo(0.72 * fs, 0.01));
          expect(logo.outline, closeTo(0.017 * fs, 0.001));
          expect(logo.color, V3Colors.burnt); // V3.12s
          // Read as "Saba and Ancy"; the loop is never read.
          expect(find.bySemanticsLabel('Saba and Ancy'), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp('infinity|∞|&', caseSensitive: false)),
              findsNothing);
          expect(find.byKey(V3Home.headerAvatarsKey), findsOneWidget);
          expect(find.byKey(V3Home.settingsButtonKey), findsOneWidget);
          // The loop sits on the names' line, between them.
          final names = tester.getRect(find.byKey(V3Home.headerNamesKey));
          final l = tester.getRect(loop);
          expect(l.left, greaterThan(names.left));
          expect(l.right, lessThan(names.right));
          handle.dispose();
        });

        testWidgets('V3.12q: the avatar ring is not clipped at ${width.toInt()} wide, ${scale}x text',
            (tester) async {
          await pumpHeader(tester,
              width: width, textScale: scale, hasPartner: true);
          final stack = find.byKey(V3Home.headerAvatarsKey);
          final ovals = find.descendant(of: stack, matching: find.byType(ClipOval));
          expect(ovals, findsNWidgets(2));
          final photos = [for (final e in ovals.evaluate()) tester.getRect(find.byWidget(e.widget))];
          for (final r in photos) {
            expect(r.size, const Size(V3Size.avatar, V3Size.avatar));
          }
          // The second photo's ring, 2 dp outside it, must sit inside every
          // ancestor that clips, and on screen.
          final ring = photos[1].inflate(V3Size.avatarRing);
          expect(Offset.zero & Size(width, 852), _contains(ring));
          RenderObject? node = tester.renderObject(ovals.at(1)).parent;
          while (node != null) {
            final clips = switch (node) {
              RenderClipRect() || RenderClipRRect() || RenderClipPath() || RenderClipOval() => true,
              RenderViewportBase(:final clipBehavior) => clipBehavior != Clip.none,
              RenderPhysicalShape(:final clipBehavior) => clipBehavior != Clip.none,
              _ => false,
            };
            if (clips && node is RenderBox && node.hasSize) {
              final box = node.localToGlobal(Offset.zero) & node.size;
              expect(box, _contains(ring), reason: '${node.runtimeType} clips the ring');
            }
            node = node.parent;
          }
        });

        testWidgets('one member (day one) at ${width.toInt()} wide, ${scale}x text',
            (tester) async {
          final handle = tester.ensureSemantics();
          await pumpHeader(tester,
              width: width, textScale: scale, hasPartner: false);
          expect(tester.takeException(), isNull);
          expect(find.text('SABA'), findsOneWidget);
          expect(find.byKey(CovePairNames.loopKey), findsNothing);
          expect(find.bySemanticsLabel('Saba'), findsWidgets);
          handle.dispose();
        });
      }
    }

    // V3.12s: the loop between the names is burnt; the names keep graphite
    // (Figma 692:12689).
    for (final scale in const [1.0, 2.0]) {
      testWidgets('V3.12s: the loop is burnt, the names are not, ${scale}x text',
          (tester) async {
        await loadCoveFonts();
        await pumpHeader(tester, width: 393, textScale: scale, hasPartner: true);
        final dpr = tester.view.devicePixelRatio;
        final (img, w) = (await tester.runAsync(() async {
          final image = await captureImage(find.byType(MaterialApp).evaluate().single);
          final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          final w = image.width;
          image.dispose();
          return (data!.buffer.asUint8List(), w);
        }))!;
        Color px(Offset g) {
          final x = (g.dx * dpr).floor(), y = (g.dy * dpr).floor();
          final i = (y * w + x) * 4;
          return Color.fromARGB(img[i + 3], img[i], img[i + 1], img[i + 2]);
        }
        double off(Color a, Color b) => [
              (a.r - b.r).abs(),
              (a.g - b.g).abs(),
              (a.b - b.b).abs(),
            ].reduce(math.max) * 255;
        final loop = tester.getRect(find.byKey(CovePairNames.loopKey));
        final k = loop.width / CoveLogoGeometry.markSize.width;
        // Stroke centres: the c's left and the o's right, on the centre line.
        const r = CoveLogoGeometry.centreLineRadius;
        for (final c in [
          CoveLogoGeometry.cCentre - const Offset(r, 0),
          CoveLogoGeometry.oCentre + const Offset(r, 0),
        ]) {
          expect(off(px(loop.topLeft + c * k), V3Colors.burnt), lessThan(3),
              reason: 'loop stroke at $c');
        }
        // The names: graphite pixels, none burnt.
        final names = tester.getRect(find.byKey(V3Home.headerNamesKey));
        final skip = loop.inflate(1);
        var graphite = 0, burnt = 0;
        for (var y = names.top; y < names.bottom; y += 1 / dpr) {
          for (var x = names.left; x < names.right; x += 1 / dpr) {
            final g = Offset(x, y);
            if (skip.contains(g)) continue;
            final p = px(g);
            if (off(p, V3Colors.graphite) < 6) graphite++;
            if (off(p, V3Colors.burnt) < 40) burnt++;
          }
        }
        expect(graphite, greaterThan(20));
        expect(burnt, 0);
      });
    }

    testWidgets('V3.12s: the Home tab loop is not burnt (white selected, ink not)',
        (tester) async {
      Future<Color> loopColor(V3NavPlace place) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: V3Nav(selected: place, onSelect: (_) {}, onAdd: () {}),
          ),
        ));
        return tester.widget<CoveLogo>(find.byKey(V3Nav.homeLoopKey)).color;
      }
      expect(await loopColor(V3NavPlace.home), V3Colors.paper);
      expect(await loopColor(V3NavPlace.money), V3Colors.ink);
    });

    for (final width in const [393.0, 320.0]) {
      testWidgets('V3.12s: Home golden at ${width.toInt()}', (tester) async {
        await loadCoveFonts();
        await pumpHeader(tester, width: width, textScale: 1, hasPartner: true);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              '../golden/goldens/v3_home_loop_burnt.${width.toInt()}dp.light.png'),
        );
      });
    }

    testWidgets('Home header golden at 393', (tester) async {
      await loadCoveFonts();
      await pumpHeader(tester, width: 393, textScale: 1, hasPartner: true);
      await expectLater(
        find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_V3HomeHeaderBar',
        ),
        matchesGoldenFile('../golden/goldens/v3_home_header_loop.393dp.light.png'),
      );
    });
  });

  launchToHomeTests();
}

Matcher _contains(Rect inner) => predicate<Rect>(
      (outer) =>
          outer.left <= inner.left + 0.01 &&
          outer.top <= inner.top + 0.01 &&
          outer.right >= inner.right - 0.01 &&
          outer.bottom >= inner.bottom - 0.01,
      'contains $inner',
    );
