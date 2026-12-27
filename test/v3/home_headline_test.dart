import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/commitments/commitment_data.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_headline.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:cove/v3/reports/report_data.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

class _TableCase {
  final String name;
  final HomeSignals signals;
  final DateTime now;
  final HomeHeadline expected;

  const _TableCase({
    required this.name,
    required this.signals,
    required this.now,
    required this.expected,
  });
}

class _FixedAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser? user;
  _FixedAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);
  @override
  Future<void> signInWithGoogle() async {}
  @override
  void signInWithDemoUser([String name = 'Saba', String email = '']) {}
  @override
  Future<void> signOut() async {}
}

class _FixedHomeIdNotifier extends ActiveHomeNotifier {
  @override
  String? build() => 'home_1';
}

class _FixedUserProfileNotifier extends UserProfileNotifier {
  final String name;
  _FixedUserProfileNotifier(this.name);

  @override
  UserProfileState build() =>
      UserProfileState(displayName: name, email: 'saba@cove.test');
}

class _FixedBudgetNotifier extends MonthlyBudgetNotifier {
  final double? budget;
  _FixedBudgetNotifier(this.budget);

  @override
  double? build() => budget;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('composeHomeHeadline — table-driven rules, priorities & boundaries', () {
    const busyUntil730Pm = <HomeBusyInterval>[
      HomeBusyInterval(startMinutes: 6 * 60, endMinutes: 19 * 60 + 30),
    ];
    const busyAllDay = <HomeBusyInterval>[
      HomeBusyInterval(startMinutes: 6 * 60, endMinutes: 23 * 60),
    ];

    final cases = <_TableCase>[
      // --- Rule 1: Payment slipped ---
      _TableCase(
        name: '01. single EMI slipped -> "One EMI slipped by." / "Sort it today."',
        signals: const HomeSignals(slippedEmiCount: 1),
        now: DateTime(2026, 10, 26, 9, 40),
        expected: ('One EMI slipped by.', 'Sort it today.'),
      ),
      _TableCase(
        name: '02. single bill slipped -> "One bill slipped by." / "Sort it today." (V3.12k)',
        signals: const HomeSignals(slippedPaymentCount: 1),
        now: DateTime(2026, 10, 26, 9, 40),
        expected: ('One bill slipped by.', 'Sort it today.'),
      ),
      _TableCase(
        name: '03. two EMIs slipped -> "Two payments slipped by." / "Sort them today." (V3.12k)',
        signals: const HomeSignals(slippedEmiCount: 2),
        now: DateTime(2026, 10, 26, 14, 0),
        expected: ('Two payments slipped by.', 'Sort them today.'),
      ),
      _TableCase(
        name: '04. three EMIs slipped -> "Three payments slipped by." / "Sort them today."',
        signals: const HomeSignals(slippedEmiCount: 3),
        now: DateTime(2026, 10, 26, 20, 0),
        expected: ('Three payments slipped by.', 'Sort them today.'),
      ),
      _TableCase(
        name: '05. two bills slipped -> "Two payments slipped by." / "Sort them today."',
        signals: const HomeSignals(slippedPaymentCount: 2),
        now: DateTime(2026, 10, 26, 20, 0),
        expected: ('Two payments slipped by.', 'Sort them today.'),
      ),
      _TableCase(
        name: '06. mixed 1 EMI + 1 bill slipped -> "Two payments slipped by." / "Sort them today."',
        signals: const HomeSignals(slippedEmiCount: 1, slippedPaymentCount: 1),
        now: DateTime(2026, 10, 26, 20, 0),
        expected: ('Two payments slipped by.', 'Sort them today.'),
      ),
      _TableCase(
        name: '07. 14 EMIs slipped uses numeric fallback above twelve',
        signals: const HomeSignals(slippedEmiCount: 14),
        now: DateTime(2026, 10, 26, 10, 0),
        expected: ('14 payments slipped by.', 'Sort them today.'),
      ),

      // --- Rule 2: 1st of the month (and configurable monthStartDay) ---
      _TableCase(
        name: '08. 1st of October morning -> Payday headline',
        signals: const HomeSignals(monthlyBudget: 50000, monthlySpent: 0),
        now: DateTime(2026, 10, 1, 10, 20),
        expected: ('Payday! A fresh month.', 'Plan it together today.'),
      ),
      _TableCase(
        name: '09. 1st of November late night -> Payday still wins over clock',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>['Read before bed'],
        ),
        now: DateTime(2026, 11, 1, 23, 45),
        expected: ('Payday! A fresh month.', 'Plan it together today.'),
      ),
      _TableCase(
        name: '10. custom monthStartDay = 5 triggers Payday on the 5th',
        signals: const HomeSignals(monthStartDay: 5),
        now: DateTime(2026, 10, 5, 15, 0),
        expected: ('Payday! A fresh month.', 'Plan it together today.'),
      ),
      _TableCase(
        name: '11. custom monthStartDay = 5 does NOT trigger Payday on the 1st',
        signals: const HomeSignals(
          monthStartDay: 5,
          monthlyBudget: 50000,
          monthlySpent: 10000,
        ),
        now: DateTime(2026, 10, 1, 14, 0),
        expected: ('Spends are on track.', 'Nice. Keep it going.'),
      ),

      // --- Rule 3: Over budget ---
      _TableCase(
        name: '12. October over budget -> "October ran over budget." / "Go slow till payday."',
        signals: const HomeSignals(monthlyBudget: 50000, monthlySpent: 50001),
        now: DateTime(2026, 10, 30, 8, 5),
        expected: ('October ran over budget.', 'Go slow till payday.'),
      ),
      _TableCase(
        name: '13. February over budget -> uses dynamic month name',
        signals: const HomeSignals(monthlyBudget: 40000, monthlySpent: 42500),
        now: DateTime(2026, 2, 24, 19, 0),
        expected: ('February ran over budget.', 'Go slow till payday.'),
      ),
      _TableCase(
        name: '14. spent == budget exactly is NOT over budget',
        signals: const HomeSignals(monthlyBudget: 50000, monthlySpent: 50000),
        now: DateTime(2026, 10, 31, 14, 0),
        expected: ('Spends are on track.', 'Nice. Keep it going.'),
      ),

      // --- Rule 2: Day one ---
      _TableCase(
        name: '15. Day one with userName "Saba" -> "Welcome home, Saba." / "Let’s set up money first."',
        signals: const HomeSignals(isDayOne: true, userName: 'Saba'),
        now: DateTime(2026, 10, 14, 9, 12),
        expected: ('Welcome home, Saba.', 'Let’s set up money first.'),
      ),
      _TableCase(
        name: '16. Day one at night still beats Night clock rule',
        signals: const HomeSignals(isDayOne: true, userName: 'Ancy'),
        now: DateTime(2026, 10, 14, 23, 30),
        expected: ('Welcome home, Ancy.', 'Let’s set up money first.'),
      ),
      _TableCase(
        name: '17. Day one with placeholder "You" omits awkward vocative',
        signals: const HomeSignals(isDayOne: true, userName: 'You'),
        now: DateTime(2026, 10, 14, 14, 0),
        expected: ('Welcome home.', 'Let’s set up money first.'),
      ),

      // --- Priority order collisions (1 slipped -> 2 day one -> 3 payday -> 4 over budget -> 5 clock) ---
      _TableCase(
        name: '18. Priority: slipped EMI beats day one, 1st of month, and over budget',
        signals: const HomeSignals(
          slippedEmiCount: 1,
          monthlyBudget: 50000,
          monthlySpent: 60000,
          isDayOne: true,
          userName: 'Saba',
        ),
        now: DateTime(2026, 10, 1, 9, 0),
        expected: ('One EMI slipped by.', 'Sort it today.'),
      ),
      _TableCase(
        name: '18b. Priority: slipped non-EMI payment beats day one',
        signals: const HomeSignals(
          slippedPaymentCount: 1,
          isDayOne: true,
          userName: 'Saba',
        ),
        now: DateTime(2026, 6, 1, 9, 12),
        expected: ('One bill slipped by.', 'Sort it today.'),
      ),
      _TableCase(
        name: '19. Priority: 1st of month beats over budget and morning clock',
        signals: const HomeSignals(
          monthlyBudget: 50000,
          monthlySpent: 60000,
          busyIntervalsToday: busyUntil730Pm,
        ),
        now: DateTime(2026, 10, 1, 9, 0),
        expected: ('Payday! A fresh month.', 'Plan it together today.'),
      ),
      _TableCase(
        name: '20. Priority: day one on the 1st of the month gives "Welcome home, Saba." (beats payday)',
        signals: const HomeSignals(isDayOne: true, userName: 'Saba'),
        now: DateTime(2026, 6, 1, 9, 12),
        expected: ('Welcome home, Saba.', 'Let’s set up money first.'),
      ),
      _TableCase(
        name: '20b. Priority: unnamed day one on the 1st of the month gives "Welcome home."',
        signals: const HomeSignals(isDayOne: true),
        now: DateTime(2026, 10, 1, 10, 0),
        expected: ('Welcome home.', 'Let’s set up money first.'),
      ),
      _TableCase(
        name: '21. Priority: day one beats over budget (#2 beats #4)',
        signals: const HomeSignals(
          monthlyBudget: 50000,
          monthlySpent: 52000,
          isDayOne: true,
          userName: 'Saba',
        ),
        now: DateTime(2026, 10, 15, 11, 0),
        expected: ('Welcome home, Saba.', 'Let’s set up money first.'),
      ),

      // --- Clock boundaries (04:59, 05:00, 11:59, 12:00, 16:59, 17:00, 21:59, 22:00) ---
      _TableCase(
        name: '22. Boundary 04:59 -> still Night ("One habit left.")',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>['Read before bed'],
        ),
        now: DateTime(2026, 10, 21, 4, 59),
        expected: ('One habit left.', 'Read before bed?'),
      ),
      _TableCase(
        name: '23. Boundary 05:00 -> Morning starts, free window floors at 06:00',
        signals: const HomeSignals(),
        now: DateTime(2026, 10, 21, 5, 0),
        expected: ('A full day ahead.', 'Free together from 6:00.'),
      ),
      _TableCase(
        name: '24. Morning 09:00 with busy 06:00–19:30 -> "Free together from 7:30."',
        signals: const HomeSignals(busyIntervalsToday: busyUntil730Pm),
        now: DateTime(2026, 10, 21, 9, 0),
        expected: ('A full day ahead.', 'Free together from 7:30.'),
      ),
      _TableCase(
        name: '25. Boundary 11:59 -> still Morning (inside the 6 AM to 11 PM window, V3.21y)',
        signals: const HomeSignals(),
        now: DateTime(2026, 10, 21, 11, 59),
        expected: ('A full day ahead.', 'Free together until 11 PM.'),
      ),
      _TableCase(
        name: '26. Boundary 12:00 -> Afternoon starts (spends on track)',
        signals: const HomeSignals(monthlyBudget: 31000, monthlySpent: 15000),
        now: DateTime(2026, 10, 21, 12, 0),
        expected: ('Spends are on track.', 'Nice. Keep it going.'),
      ),
      _TableCase(
        name: '27. Boundary 16:59 -> still Afternoon (spends running ahead)',
        signals: const HomeSignals(monthlyBudget: 31000, monthlySpent: 25000),
        now: DateTime(2026, 10, 21, 16, 59),
        expected: ('Spends are a bit speedy.', 'One less takeaway?'),
      ),
      _TableCase(
        name: '28. Boundary 17:00 -> Evening starts (inside a window: "Free until 11 PM.", V3.21y)',
        signals: const HomeSignals(),
        now: DateTime(2026, 10, 21, 17, 0),
        expected: ('Free until 11 PM.', 'Movie night?'),
      ),
      _TableCase(
        name: '29. Evening 18:30 with busy until 19:30 -> "Free at 7:30." / "Movie night?"',
        signals: const HomeSignals(busyIntervalsToday: busyUntil730Pm),
        now: DateTime(2026, 10, 21, 18, 30),
        expected: ('Free at 7:30.', 'Movie night?'),
      ),
      _TableCase(
        name: '30. Boundary 21:59 -> still Evening (inside the window that ends at 11 PM, V3.21y)',
        signals: const HomeSignals(),
        now: DateTime(2026, 10, 21, 21, 59),
        expected: ('Free until 11 PM.', 'Movie night?'),
      ),
      _TableCase(
        name: '31. Boundary 22:00 -> Night starts ("One habit left.")',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>['Read before bed'],
        ),
        now: DateTime(2026, 10, 21, 22, 0),
        expected: ('One habit left.', 'Read before bed?'),
      ),

      // --- Free-together rounding, 30-min threshold & fallbacks ---
      _TableCase(
        name: '32. Free-together window start 07:26 rounds up to 7:30',
        signals: const HomeSignals(
          busyIntervalsToday: <HomeBusyInterval>[
            HomeBusyInterval(startMinutes: 6 * 60, endMinutes: 7 * 60 + 26),
          ],
        ),
        now: DateTime(2026, 10, 21, 7, 0),
        expected: ('A full day ahead.', 'Free together from 7:30.'),
      ),
      _TableCase(
        name: '33. 29-minute gap is ignored; next 30-minute gap at 10:00 is chosen',
        signals: const HomeSignals(
          busyIntervalsToday: <HomeBusyInterval>[
            HomeBusyInterval(startMinutes: 6 * 60, endMinutes: 9 * 60),
            HomeBusyInterval(startMinutes: 9 * 60 + 29, endMinutes: 10 * 60),
          ],
        ),
        now: DateTime(2026, 10, 21, 8, 0),
        expected: ('A full day ahead.', 'Free together from 10:00.'),
      ),
      _TableCase(
        name: '34. Exact 30-minute gap (19:30–20:00) qualifies in the evening',
        signals: const HomeSignals(
          busyIntervalsToday: <HomeBusyInterval>[
            HomeBusyInterval(startMinutes: 17 * 60, endMinutes: 19 * 60 + 30),
            HomeBusyInterval(startMinutes: 20 * 60, endMinutes: 23 * 60),
          ],
        ),
        now: DateTime(2026, 10, 21, 18, 0),
        expected: ('Free at 7:30.', 'Movie night?'),
      ),
      _TableCase(
        name: '35. Morning with NO free window falls back to Afternoon (on track)',
        signals: const HomeSignals(
          busyIntervalsToday: busyAllDay,
          monthlyBudget: 50000,
          monthlySpent: 10000,
        ),
        now: DateTime(2026, 10, 21, 9, 30),
        expected: ('Spends are on track.', 'Nice. Keep it going.'),
      ),
      _TableCase(
        name: '36. Morning with NO free window falls back to Afternoon (ahead of pace)',
        signals: const HomeSignals(
          busyIntervalsToday: busyAllDay,
          monthlyBudget: 31000,
          monthlySpent: 28000,
        ),
        now: DateTime(2026, 10, 21, 9, 30),
        expected: ('Spends are a bit speedy.', 'One less takeaway?'),
      ),
      _TableCase(
        name: '37. Evening with NO free window (< 30m left before 23:00) falls back to Night',
        signals: const HomeSignals(
          busyIntervalsToday: <HomeBusyInterval>[
            HomeBusyInterval(startMinutes: 17 * 60, endMinutes: 22 * 60 + 35),
          ],
          remainingDailyHabitNames: <String>['Read before bed'],
        ),
        now: DateTime(2026, 10, 21, 19, 0),
        expected: ('One habit left.', 'Read before bed?'),
      ),

      // --- Night: zero habits, all habits done, multiple habits, trailing '?' ---
      _TableCase(
        name: '38. Night with all habits done -> "All done for today." / "Sleep well, you two."',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>[],
          completedDailyHabitCount: 3,
        ),
        now: DateTime(2026, 10, 21, 22, 30),
        expected: ('All done for today.', 'Sleep well, you two.'),
      ),
      _TableCase(
        name: '39. Night with zero habits -> "All done for today." / "Sleep well, you two."',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>[],
          completedDailyHabitCount: 0,
        ),
        now: DateTime(2026, 10, 21, 23, 15),
        expected: ('All done for today.', 'Sleep well, you two.'),
      ),
      _TableCase(
        name: '40. Night at 00:00 midnight with all habits done',
        signals: const HomeSignals(completedDailyHabitCount: 2),
        now: DateTime(2026, 10, 22, 0, 0),
        expected: ('All done for today.', 'Sleep well, you two.'),
      ),
      _TableCase(
        name: '41. Night with two habits left -> "Two habits left." / "<first habit>?"',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>['Read before bed', 'Stretch'],
        ),
        now: DateTime(2026, 10, 21, 22, 45),
        expected: ('Two habits left.', 'Read before bed?'),
      ),
      _TableCase(
        name: '42. Night habit name already ending with "?" avoids double "??"',
        signals: const HomeSignals(
          remainingDailyHabitNames: <String>['Journal tonight?'],
        ),
        now: DateTime(2026, 10, 21, 22, 10),
        expected: ('One habit left.', 'Journal tonight?'),
      ),
      _TableCase(
        name: '43. Afternoon with no budget set stays calm ("Spends are on track.")',
        signals: const HomeSignals(monthlyBudget: null, monthlySpent: 8400),
        now: DateTime(2026, 10, 21, 14, 30),
        expected: ('Spends are on track.', 'Nice. Keep it going.'),
      ),
    ];

    for (final tc in cases) {
      test(tc.name, () {
        final result = composeHomeHeadline(tc.signals, tc.now);
        expect(result, equals(tc.expected));
        expect(result.line1, equals(tc.expected.$1));
        expect(result.line2, equals(tc.expected.$2));
      });
    }
  });

  group('Time zones & injected clock + HomeSignals.fromRecords', () {
    testWidgets('same UTC instant produces timezone-accurate headlines via injected clock & offset', (tester) async {
      // Instant: 2026-10-31T20:00:00Z
      // - In UTC (+00:00): Sat 31 Oct 20:00 -> Evening ("Free at 8:00." / "Movie night?")
      // - In IST (+05:30): Sun 1 Nov 01:30 -> 1st of month ("Payday! A fresh month.")
      // - In PDT (-07:00): Sat 31 Oct 13:00 -> Afternoon ("Spends are on track.")
      final instantUtc = DateTime.utc(2026, 10, 31, 20, 0);

      final sampleExpense = LocalExpense(
        id: 'exp_1',
        homeId: 'home_1',
        title: 'Groceries',
        amount: 4200,
        currency: 'INR',
        paidBy: 'user_saba',
        splitRatio: 0.5,
        expenseDate: DateTime.utc(2026, 10, 15, 10, 0),
        isTransfer: false,
        createdAt: DateTime.utc(2026, 10, 15, 10, 0),
      );

      Future<HomeHeadline> evaluateInZone(Duration offset) async {
        late HomeHeadline captured;
        await withClock(Clock.fixed(instantUtc), () async {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<int>(offset.inMinutes),
              overrides: [
                activeHomeIdProvider.overrideWith(_FixedHomeIdNotifier.new),
                homeTimeZoneOffsetProvider.overrideWithValue(offset),
                v3TimeSourcesProvider.overrideWithValue(
                  const AsyncValue.loading(),
                ),
                authProvider.overrideWith(
                  () => _FixedAuthNotifier(
                    const CoveUser(
                      id: 'user_saba',
                      email: 'saba@cove.test',
                      displayName: 'Saba',
                    ),
                  ),
                ),
                userProfileProvider.overrideWith(
                  () => _FixedUserProfileNotifier('Saba'),
                ),
                monthlyBudgetProvider.overrideWith(
                  () => _FixedBudgetNotifier(50000),
                ),
                activeHomeProvider.overrideWithValue(
                  const AsyncData<LocalHome?>(null),
                ),
                activeHomeBudgetMonthsProvider.overrideWithValue(
                  const AsyncData<List<LocalBudgetMonth>>(<LocalBudgetMonth>[]),
                ),
                activeHomeSubscriptionsProvider.overrideWith(
                  (ref) => Stream.value(const <LocalSubscription>[]),
                ),
                activeHomeCommitmentPaymentsProvider.overrideWithValue(
                  const AsyncData<List<LocalCommitmentPayment>>(
                    <LocalCommitmentPayment>[],
                  ),
                ),
                activeHomeExpensesProvider.overrideWith(
                  (ref) => Stream.value(<LocalExpense>[sampleExpense]),
                ),
                activeHomeHabitsProvider.overrideWith(
                  (ref) => Stream.value(const <LocalHabit>[]),
                ),
                activeHomeAllHabitCheckinsProvider.overrideWith(
                  (ref) => Stream.value(const <LocalHabitCheckin>[]),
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
                activeHomeAllListItemsProvider.overrideWith(
                  (ref) => Stream.value(const <LocalListItem>[]),
                ),
                activeHomeIncomesProvider.overrideWithValue(
                  const AsyncData<List<LocalIncome>>(<LocalIncome>[]),
                ),
                activeHomeIncomeAmountsProvider.overrideWithValue(
                  const AsyncData<List<LocalIncomeAmount>>(<LocalIncomeAmount>[]),
                ),
                activeHomeIncomeReceiptsProvider.overrideWithValue(
                  const AsyncData<List<LocalIncomeReceipt>>(
                    <LocalIncomeReceipt>[],
                  ),
                ),
                activeHomeMoneyDateMarksProvider.overrideWithValue(
                  const AsyncData<List<LocalMoneyDateMark>>(
                    <LocalMoneyDateMark>[],
                  ),
                ),
                activeHomePayAllocationsProvider.overrideWithValue(
                  const AsyncData<List<LocalPayAllocation>>(
                    <LocalPayAllocation>[],
                  ),
                ),
                activeHomeSavingKindsProvider.overrideWithValue(
                  const AsyncData<List<LocalSavingKind>>(<LocalSavingKind>[]),
                ),
                activeHomeSavingGoalsProvider.overrideWithValue(
                  const AsyncData<List<LocalSavingGoal>>(<LocalSavingGoal>[]),
                ),
                activeHomeSavingPlansProvider.overrideWithValue(
                  const AsyncData<List<LocalSavingPlan>>(<LocalSavingPlan>[]),
                ),
                activeHomeSavingEntriesProvider.overrideWithValue(
                  const AsyncData<List<LocalSavingEntry>>(<LocalSavingEntry>[]),
                ),
                activeHomeSavingValuesProvider.overrideWithValue(
                  const AsyncData<List<LocalSavingValue>>(<LocalSavingValue>[]),
                ),
                v3GoalLocalPhotoPathsProvider.overrideWithValue(
                  const AsyncData<Map<String, String>>(<String, String>{}),
                ),
              ],
              child: Consumer(
                builder: (context, ref, _) {
                  captured = ref.watch(homeHeadlineProvider);
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          await tester.pump();
          await tester.pump();
        });
        return captured;
      }

      const istOffset = Duration(hours: 5, minutes: 30);
      const pdtOffset = Duration(hours: -7);

      expect(
        await evaluateInZone(Duration.zero),
        equals(('Free until 11 PM.', 'Movie night?')),
      );
      expect(
        await evaluateInZone(istOffset),
        equals(('Payday! A fresh month.', 'Plan it together today.')),
      );
      expect(
        await evaluateInZone(pdtOffset),
        equals(('Spends are on track.', 'Nice. Keep it going.')),
      );
    });

    test('HomeSignals.fromRecords merges partner events, routines, habits, transfers & slipped EMIs', () {
      final now = DateTime(2026, 10, 21, 9, 0); // Wed 21 Oct, 9:00 AM

      // Partner calendar event 09:00–12:00 + user routine on Wednesdays 12:00–19:30 -> free at 19:30!
      final partnerEvent = LocalCalendarEvent(
        id: 'ev_1',
        homeId: 'home_1',
        title: 'Ancy clinic block',
        startTime: DateTime(2026, 10, 21, 9, 0),
        endTime: DateTime(2026, 10, 21, 12, 0),
        isAllDay: false,
        createdAt: DateTime(2026, 10, 1),
        createdBy: 'user_ancy',
        owner: 'user_ancy',
      );
      final allDayHoliday = LocalCalendarEvent(
        id: 'ev_all_day',
        homeId: 'home_1',
        title: 'Anniversary week',
        startTime: DateTime(2026, 10, 21),
        endTime: DateTime(2026, 10, 21, 23, 59),
        isAllDay: true,
        createdAt: DateTime(2026, 10, 1),
        createdBy: 'user_saba',
      );
      final wedRoutine = Routine(
        id: 'r_wed',
        homeId: 'home_1',
        name: 'Weekdays',
        days: const <int>[1, 2, 3, 4, 5],
        createdAt: DateTime(2026, 1, 1),
      );
      final routineBlock = RoutineEvent(
        id: 're_1',
        routineId: 'r_wed',
        homeId: 'home_1',
        title: 'Work + evening walk',
        startMinutes: 12 * 60,
        endMinutes: 19 * 60 + 30,
        owner: 'user_saba',
        createdAt: DateTime(2026, 1, 1),
      );

      // Transfer expense (ignored in spend pace) + real spend.
      final transfer = LocalExpense(
        id: 'exp_t',
        homeId: 'home_1',
        title: 'Settlement',
        amount: 99000,
        currency: 'INR',
        paidBy: 'user_saba',
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 20),
        isTransfer: true,
        createdAt: DateTime(2026, 10, 20),
      );
      final spend = LocalExpense(
        id: 'exp_s',
        homeId: 'home_1',
        title: 'Groceries',
        amount: 8000,
        currency: 'INR',
        paidBy: 'user_saba',
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 20),
        isTransfer: false,
        createdAt: DateTime(2026, 10, 20),
      );

      // Daily habit (un-checked, only has an 'ack:' row) + weekly habit (ignored for daily count).
      final dailyHabit = LocalHabit(
        id: 'h_daily',
        homeId: 'home_1',
        name: 'Read before bed',
        cadence: 'daily',
        targetDaysPerWeek: 7,
        isArchived: false,
        createdAt: DateTime(2026, 1, 1),
        createdBy: 'user_saba',
      );
      final weeklyHabit = LocalHabit(
        id: 'h_weekly',
        homeId: 'home_1',
        name: 'Gym',
        cadence: 'weekly:3',
        targetDaysPerWeek: 3,
        isArchived: false,
        createdAt: DateTime(2026, 1, 1),
        createdBy: 'user_saba',
      );
      final ackOnly = LocalHabitCheckin(
        id: 'ack_1',
        homeId: 'home_1',
        habitId: 'h_daily',
        checkinDate: '2026-10-21',
        memberId: 'ack:user_ancy',
        createdAt: now,
      );

      final signals = HomeSignals.fromRecords(
        now: now,
        userName: 'Saba',
        currentUserId: 'user_saba',
        monthlyBudget: 50000,
        expenses: <LocalExpense>[transfer, spend],
        habits: <LocalHabit>[dailyHabit, weeklyHabit],
        habitCheckins: <LocalHabitCheckin>[ackOnly],
        calendarEvents: <LocalCalendarEvent>[partnerEvent, allDayHoliday],
        routines: <Routine>[wedRoutine],
        routineEvents: <RoutineEvent>[routineBlock],
      );

      expect(signals.isDayOne, isFalse);
      expect(signals.monthlySpent, equals(8000));
      expect(signals.isOverBudget, isFalse);
      expect(signals.remainingDailyHabitNames, equals(<String>['Read before bed']));
      expect(
        composeHomeHeadline(signals, now),
        equals(('A full day ahead.', 'Free together from 7:30.')),
      );
      expect(
        composeHomeHeadline(signals, DateTime(2026, 10, 21, 22, 30)),
        equals(('One habit left.', 'Read before bed?')),
      );
    });
  });

  group('V3HomeHeadline widget — Rule 4 inline mono spans & tokens', () {
    testWidgets('renders inline time in SpaceMonoCove and trailing full stop in Urbanist', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            backgroundColor: V3Colors.bg,
            body: V3HomeHeadline(
              headline: ('Free at 7:30.', 'Movie night?'),
            ),
          ),
        ),
      );

      final richTexts = tester.widgetList<RichText>(find.byType(RichText)).toList();
      expect(richTexts, hasLength(2));

      List<TextSpan> unwrapLeafSpans(InlineSpan root) {
        final span = root as TextSpan;
        final inner = span.children != null &&
                span.children!.length == 1 &&
                span.text == null &&
                (span.children!.single as TextSpan).children != null
            ? span.children!.single as TextSpan
            : span;
        return inner.children!.cast<TextSpan>();
      }

      final children = unwrapLeafSpans(richTexts[0].text);
      expect(children.map((s) => s.text).toList(), equals(<String>['Free at ', '7:30', '.']));
      expect(children[0].style!.fontFamily, equals(V3Text.uiFamily));
      expect(children[1].style!.fontFamily, equals(V3Text.monoFamily));
      expect(children[2].style!.fontFamily, equals(V3Text.uiFamily));
      expect(children[0].style!.color, equals(V3Colors.ink));

      final line2Children = unwrapLeafSpans(richTexts[1].text);
      expect(line2Children.single.style!.color, equals(V3Colors.ghostLarge));
    });
  });
}
