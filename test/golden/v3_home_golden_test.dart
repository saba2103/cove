import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

class _GoldenAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser user;
  _GoldenAuthNotifier(this.user);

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

class _GoldenActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_golden';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _GoldenHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool hasPartner;
  _GoldenHasPartnerNotifier(this.hasPartner);

  @override
  bool build() => hasPartner;
}

class _GoldenUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _GoldenUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _GoldenPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _GoldenPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _GoldenMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _GoldenMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _GoldenStubDb extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

final LocalHome _kGoldenHome = LocalHome(
  id: 'home_golden',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

final DateTime _kEveningNow = DateTime(2026, 10, 21, 18, 30);
final Clock _kEveningClock = Clock.fixed(_kEveningNow);

const V3AvatarPerson _kPriya = V3AvatarPerson(name: 'Priya');
const V3AvatarPerson _kRohan = V3AvatarPerson(name: 'Rohan');

LocalSubscription _bill({
  required String id,
  required String name,
  required double amount,
  required DateTime due,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_golden',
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

Widget _halfColumnSlot(Widget child) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 353.0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: V3HomeGrid.halfColumnWidthFor(width),
            child: child,
          ),
        ],
      );
    },
  );
}

List<Override> _buildPopulatedHomeOverrides() {
  final list = LocalList(
    id: 'list_1',
    homeId: 'home_golden',
    name: 'General',
    isArchived: false,
    createdAt: _kEveningNow,
    createdBy: 'user_priya',
  );
  final items = <LocalListItem>[
    LocalListItem(
      id: 'item_1',
      homeId: 'home_golden',
      listId: 'list_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: 'user_rohan',
      createdAt: _kEveningNow,
      createdBy: 'user_rohan',
    ),
    LocalListItem(
      id: 'item_2',
      homeId: 'home_golden',
      listId: 'list_1',
      title: 'Gas cylinder',
      isCompleted: false,
      owner: 'user_priya',
      createdAt: _kEveningNow,
      createdBy: 'user_priya',
    ),
  ];

  return <Override>[
    appDatabaseProvider.overrideWithValue(_GoldenStubDb()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kGoldenHome)),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _GoldenAuthNotifier(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_GoldenActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _GoldenHasPartnerNotifier(true),
    ),
    userProfileProvider.overrideWith(
      () => _GoldenUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _GoldenPartnerProfileNotifier(
        const PartnerProfileState(displayName: 'Rohan', userId: 'user_rohan'),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _GoldenMonthlyBudgetNotifier(50000),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(<LocalExpense>[
        LocalExpense(
          id: 'exp_1',
          homeId: 'home_golden',
          title: 'Monthly groceries & dining',
          amount: 38400,
          currency: 'INR',
          paidBy: 'user_priya',
          splitRatio: 0.5,
          isTransfer: false,
          expenseDate: _kEveningNow,
          createdAt: _kEveningNow,
        ),
      ]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(<LocalSubscription>[
        _bill(
          id: 'sub_1',
          name: 'Car insurance',
          amount: 3600,
          due: DateTime(2026, 10, 22),
        ),
        _bill(
          id: 'sub_2',
          name: 'House rent & utilities',
          amount: 142400,
          due: DateTime(2026, 11, 2),
        ),
      ]),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(<LocalCalendarEvent>[
        LocalCalendarEvent(
          id: 'ev_1',
          homeId: 'home_golden',
          title: 'Call with Amma',
          startTime: DateTime(2026, 10, 21, 19, 0),
          endTime: DateTime(2026, 10, 21, 19, 30),
          isAllDay: false,
          owner: 'both',
          createdBy: 'user_priya',
          createdAt: _kEveningNow,
        ),
      ]),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(<LocalList>[list]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(items),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
  ];
}

List<Override> _buildEmptyHomeOverrides() {
  return <Override>[
    appDatabaseProvider.overrideWithValue(_GoldenStubDb()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kGoldenHome)),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _GoldenAuthNotifier(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_GoldenActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _GoldenHasPartnerNotifier(false),
    ),
    userProfileProvider.overrideWith(
      () => _GoldenUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _GoldenPartnerProfileNotifier(const PartnerProfileState()),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _GoldenMonthlyBudgetNotifier(null),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(const <LocalExpense>[]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(const <LocalSubscription>[]),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(const <LocalCalendarEvent>[]),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(const <LocalList>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
  ];
}

void main() {
  group('V3.1c — Spent widget goldens (320 / 411 / 840)', () {
    testWidgets('on track / ink state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_on_track',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 38400, budget: 50000),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('over budget / burnt state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_over_budget',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 52300, budget: 50000),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('no budget set state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_no_budget',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 4200),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });
  });

  group('V3.1c — Bills widget goldens (320 / 411 / 840)', () {
    final carBill = _bill(
      id: 'b1',
      name: 'Car insurance',
      amount: 3600,
      due: DateTime(2026, 10, 22),
    );

    testWidgets('to pay state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_to_pay',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.toPay,
              leftAmount: 3600,
              totalMonthAmount: 146000,
              monthName: 'October',
              nextCommitment: carBill,
              dueDate: DateTime(2026, 10, 22),
            ),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('paid state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_paid',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.paid,
              totalMonthAmount: 146000,
              monthName: 'October',
              nextCommitment: carBill,
              dueDate: DateTime(2026, 10, 22),
            ),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('all paid state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_all_paid',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.allPaid,
              totalMonthAmount: 146000,
              monthName: 'October',
              dueDate: DateTime(2026, 11, 2),
            ),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('upcoming state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_upcoming',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.upcoming,
              totalMonthAmount: 146000,
              monthName: 'November',
              dueDate: DateTime(2026, 11, 2),
              upcomingBillCount: 22,
              firstUpcomingBillName: 'Rent',
            ),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('empty state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_empty',
        () => _halfColumnSlot(
          const V3BillsWidget(
            data: V3BillsWidgetData.empty(monthName: 'October'),
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });
  });

  group('V3.1c — Next plan widget goldens (320 / 411 / 840)', () {
    testWidgets('scheduled plan today', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_next_plan_scheduled',
        () => V3NextPlanWidget(
          data: V3NextPlanWidgetData(
            now: _kEveningNow,
            nextPlan: V3PlanItem(
              id: 'p1',
              title: 'Call with Amma',
              startTime: DateTime(2026, 10, 21, 19, 0),
              endTime: DateTime(2026, 10, 21, 19, 30),
              people: const <V3AvatarPerson>[_kPriya, _kRohan],
            ),
          ),
        ),
        height: 210,
        clock: _kEveningClock,
      );
    });

    testWidgets('quiet no-plan-today state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_next_plan_empty',
        () => V3NextPlanWidget(
          data: V3NextPlanWidgetData(now: _kEveningNow),
        ),
        height: 120,
        clock: _kEveningClock,
      );
    });
  });

  group('V3.1c — To-do widget goldens (320 / 411 / 840)', () {
    testWidgets('open items state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_todo_open',
        () => const V3TodoWidget(
          data: V3TodoWidgetData(
            openCount: 2,
            items: <V3TodoItemEntry>[
              V3TodoItemEntry(
                id: 't1',
                title: 'Dishwasher tablets',
                listId: 'l1',
                listName: 'General',
                people: <V3AvatarPerson>[_kRohan],
              ),
              V3TodoItemEntry(
                id: 't2',
                title: 'Gas cylinder',
                listId: 'l1',
                listName: 'General',
                people: <V3AvatarPerson>[_kPriya],
              ),
            ],
          ),
        ),
        height: 260,
        clock: _kEveningClock,
      );
    });

    testWidgets('all done state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_todo_all_done',
        () => const V3TodoWidget(
          data: V3TodoWidgetData(
            openCount: 0,
            items: <V3TodoItemEntry>[],
          ),
        ),
        height: 150,
        clock: _kEveningClock,
      );
    });
  });

  group('V3.1c — Full Home page goldens (320 / 411 / 840, 1x + 2x)', () {
    testWidgets('populated household fixture', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_populated',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
        ),
        overrides: _buildPopulatedHomeOverrides(),
        clock: _kEveningClock,
      );
    });

    testWidgets('empty Day-one home fixture', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_empty',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
        ),
        overrides: _buildEmptyHomeOverrides(),
        clock: _kEveningClock,
      );
    });
  });
}
