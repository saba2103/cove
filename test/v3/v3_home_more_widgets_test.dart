import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/habits/habit_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/emi_tracker_screen.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/charts/v3_candles.dart';
import 'package:cove/v3/charts/v3_day_ring.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

// Valid 1x1 PNG sample bytes for device-local file persistence tests.
final Uint8List _kSamplePng1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

final Uint8List _kSamplePng2 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC',
);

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

class _EnabledV3ShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _NoopCommitmentsController extends Fake implements CommitmentsController {
  @override
  Future<AutoMarkResult> markDueAutoPayments(
    DateTime now, {
    String? homeIdOverride,
    Duration? timeZoneOffset,
    Set<String> pendingDeleteIds = const <String>{},
  }) async =>
      AutoMarkResult.empty();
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

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

/// Records keeps from Home: through the v2 controller (old callers) and,
/// since V3.7m, through the Habits page's [V3HabitWriter].
class _RecordingHabitController extends Fake
    implements HabitController, V3HabitWriter {
  final List<(String habitId, String dateStr, bool checked)> toggles =
      <(String, String, bool)>[];
  final ValueNotifier<List<LocalHabitCheckin>>? liveCheckins;

  _RecordingHabitController({this.liveCheckins});

  @override
  Future<void> toggleCheckin({
    required LocalHabit habit,
    DateTime? date,
    required bool checked,
  }) async {
    final effectiveDate = date ?? DateTime(2026, 10, 21);
    final dateStr = HabitStreakCalculator.formatDate(effectiveDate);
    toggles.add((habit.id, dateStr, checked));
    if (liveCheckins == null) return;
    final current = List<LocalHabitCheckin>.from(liveCheckins!.value);
    if (checked) {
      current.add(
        LocalHabitCheckin(
          id: 'chk_${habit.id}_$dateStr',
          homeId: habit.homeId,
          habitId: habit.id,
          memberId: 'user_priya',
          checkinDate: dateStr,
          createdAt: effectiveDate,
        ),
      );
    } else {
      current.removeWhere(
        (c) => c.habitId == habit.id && c.checkinDate == dateStr,
      );
    }
    liveCheckins!.value = current;
  }

  @override
  Future<void> keep(LocalHabit habit, DateTime date, {required bool kept}) =>
      toggleCheckin(habit: habit, date: date, checked: kept);
}

class _MemoryPhotoKeys extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _keys[homeId] = key;

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];
}

final _kTestHome = LocalHome(
  id: 'home_v3',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

final _kEveningNow = DateTime(2026, 10, 21, 18, 30); // Wed 21 Oct 2026, 6:30 PM

LocalHabit _makeHabit({
  required String id,
  required String name,
  String cadence = 'daily',
  int targetDaysPerWeek = 7,
  String createdBy = 'user_priya',
}) {
  return LocalHabit(
    id: id,
    homeId: 'home_v3',
    name: name,
    cadence: cadence,
    targetDaysPerWeek: targetDaysPerWeek,
    isArchived: false,
    createdBy: createdBy,
    createdAt: DateTime(2026, 1, 1),
  );
}

List<LocalHabitCheckin> _dailyStreakCheckins({
  required String habitId,
  required DateTime lastDate,
  required int count,
  String memberId = 'user_priya',
}) {
  return List<LocalHabitCheckin>.generate(count, (i) {
    final day = DateTime(lastDate.year, lastDate.month, lastDate.day - i);
    final dateStr = HabitStreakCalculator.formatDate(day);
    return LocalHabitCheckin(
      id: '${habitId}_$dateStr',
      homeId: 'home_v3',
      habitId: habitId,
      memberId: memberId,
      checkinDate: dateStr,
      createdAt: day,
    );
  });
}

LocalSubscription _makeEmi({
  required String id,
  required String name,
  required double amount,
  required DateTime nextDue,
  required int totalInstallments,
  required int paidInstallments,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_v3',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: nextDue,
    category: 'EMI',
    isActive: true,
    isPrivate: false,
    totalInstallments: totalInstallments,
    paidInstallments: paidInstallments,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

List<Override> _buildOverrides({
  String userId = 'user_priya',
  String viewerName = 'Priya',
  List<LocalSubscription> subscriptions = const <LocalSubscription>[],
  List<LocalHabit> habits = const <LocalHabit>[],
  List<LocalHabitCheckin> checkins = const <LocalHabitCheckin>[],
  HabitController? habitController,
  V3PhotoPickerFn? photoPicker,
  Directory? docsDirectory,
  CoveEventEmitter? emitAction,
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
          id: userId,
          email: '$userId@cove.test',
          displayName: viewerName,
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_TestActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _TestHasPartnerNotifier(true),
    ),
    userProfileProvider.overrideWith(
      () => _TestUserProfileNotifier(
        UserProfileState(displayName: viewerName, email: '$userId@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _TestPartnerProfileNotifier(
        const PartnerProfileState(displayName: 'Rohan', userId: 'user_rohan'),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _TestMonthlyBudgetNotifier(50000),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(const <LocalExpense>[]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(subscriptions),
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
    activeHomeHabitsProvider.overrideWith((ref) => Stream.value(habits)),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(checkins),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(const <LocalList>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
    if (habitController != null)
      habitControllerProvider.overrideWithValue(habitController),
    if (habitController is V3HabitWriter)
      v3HabitWriterProvider.overrideWithValue(habitController as V3HabitWriter),
    if (photoPicker != null) v3PhotoPickerProvider.overrideWithValue(photoPicker),
    if (docsDirectory != null)
      v3PhotoDocumentsDirProvider.overrideWithValue(() async => docsDirectory),
    if (emitAction != null) coveEmitActionProvider.overrideWithValue(emitAction),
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

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3HabitWidget & Show the streak for sheet', () {
    test('computeV3HabitWidgetData preserves HabitStreakCalculator streak rules and defaults to first due habit', () {
      final walkDoneToday = _makeHabit(id: 'h_walk', name: 'Morning walk');
      final readDueToday = _makeHabit(id: 'h_read', name: 'Read before bed');
      final gymWeekly = _makeHabit(
        id: 'h_gym',
        name: 'Gym',
        cadence: 'weekly',
        targetDaysPerWeek: 3,
      );

      final walkCheckins = _dailyStreakCheckins(
        habitId: 'h_walk',
        lastDate: _kEveningNow, // checked today
        count: 23,
      );
      final readCheckins = _dailyStreakCheckins(
        habitId: 'h_read',
        lastDate: DateTime(2026, 10, 20), // checked through yesterday (Tue)
        count: 17,
      );

      final directReadStreak = HabitStreakCalculator.calculate(
        habit: readDueToday,
        checkins: readCheckins,
        referenceDate: _kEveningNow,
        currentUserId: 'user_priya',
      );
      expect(directReadStreak.currentStreak, equals(17));
      expect(directReadStreak.isCheckedToday, isFalse);

      final data = computeV3HabitWidgetData(
        habits: <LocalHabit>[walkDoneToday, readDueToday, gymWeekly],
        allCheckins: <LocalHabitCheckin>[...walkCheckins, ...readCheckins],
        now: _kEveningNow,
        currentUserId: 'user_priya',
      );

      // Defaults to first due habit not yet done today ('Read before bed'),
      // preserving exact HabitStreakCalculator streak = 17.
      expect(data.selectedHabit?.id, equals('h_read'));
      expect(data.selectedHabit?.streak, equals(directReadStreak.currentStreak));
      expect(data.selectedHabit?.isDoneToday, isFalse);

      // Wed 21 Oct 2026: Mon & Tue ticked, Wed = today, Thu..Sun = empty.
      expect(
        data.weekStates,
        equals(const <V3WeekDotState>[
          V3WeekDotState.ticked,
          V3WeekDotState.ticked,
          V3WeekDotState.today,
          V3WeekDotState.empty,
          V3WeekDotState.empty,
          V3WeekDotState.empty,
          V3WeekDotState.empty,
        ]),
      );
    });

    testWidgets('flame starts grey, ticks today via the Habits page writer with Undo, shows urgent state <3h, and opens the v3 Habits page', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final readHabit = _makeHabit(id: 'h_read', name: 'Read before bed');
        final initialCheckins = _dailyStreakCheckins(
          habitId: 'h_read',
          lastDate: DateTime(2026, 10, 20),
          count: 17,
        );
        final liveCheckins =
            ValueNotifier<List<LocalHabitCheckin>>(initialCheckins);
        addTearDown(liveCheckins.dispose);
        final habitCtrl =
            _RecordingHabitController(liveCheckins: liveCheckins);

        await withClock(Clock.fixed(_kEveningNow), () async {
          await tester.pumpWidget(
            ValueListenableBuilder<List<LocalHabitCheckin>>(
              valueListenable: liveCheckins,
              builder: (context, checkins, _) {
                final habitData = computeV3HabitWidgetData(
                  habits: <LocalHabit>[readHabit],
                  allCheckins: checkins,
                  now: _kEveningNow,
                  currentUserId: 'user_priya',
                );
                return _wrapMaterial(
                  SizedBox(
                    width: 170.5,
                    child: V3HabitWidget(data: habitData),
                  ),
                  overrides: _buildOverrides(
                    habits: <LocalHabit>[readHabit],
                    checkins: checkins,
                    habitController: habitCtrl,
                  ),
                );
              },
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Read before bed'), findsOneWidget);
          expect(find.text('5h 30m left', findRichText: true), findsOneWidget);
          expect(find.text('DAY'), findsOneWidget);
          expect(find.text('17'), findsOneWidget);

          final ringBefore = tester.widget<V3DayRing>(find.byType(V3DayRing));
          expect(ringBefore.isDone, isFalse);
          expect(ringBefore.isUrgent, isFalse);

          // Tap flame (>= 48x48dp target) -> marks done today, DAY 18, Undo toast.
          final flameFinder = find.byKey(V3HabitWidget.flameButtonKey);
          final flameSize = tester.getSize(flameFinder);
          expect(flameSize.width, greaterThanOrEqualTo(48.0));
          expect(flameSize.height, greaterThanOrEqualTo(48.0));

          await tester.tap(flameFinder);
          await tester.pumpAndSettle();

          expect(
            habitCtrl.toggles,
            equals(<(String, String, bool)>[('h_read', '2026-10-21', true)]),
          );
          final ringDone = tester.widget<V3DayRing>(find.byType(V3DayRing));
          expect(ringDone.isDone, isTrue);
          expect(find.text('Done\nfor today'), findsOneWidget);
          expect(find.text('18'), findsOneWidget);
          expect(find.text('Read before bed done'), findsOneWidget);

          // Undo restores streak 17 and grey flame.
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();

          expect(habitCtrl.toggles, hasLength(2));
          expect(habitCtrl.toggles.last, equals(('h_read', '2026-10-21', false)));
          expect(find.text('17'), findsOneWidget);

          // Urgent (< 3h left: 10:30 PM -> 1h 30m left -> "or a rest day goes").
          final urgentNow = DateTime(2026, 10, 21, 22, 30);
          final urgentData = computeV3HabitWidgetData(
            habits: <LocalHabit>[readHabit],
            allCheckins: initialCheckins,
            now: urgentNow,
            currentUserId: 'user_priya',
          );
          await tester.pumpWidget(
            _wrapMaterial(
              SizedBox(
                width: 170.5,
                child: V3HabitWidget(data: urgentData),
              ),
              overrides: _buildOverrides(
                habits: <LocalHabit>[readHabit],
                checkins: initialCheckins,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final ringUrgent = tester.widget<V3DayRing>(find.byType(V3DayRing));
          expect(ringUrgent.isUrgent, isTrue);
          expect(find.text('1h 30m left', findRichText: true), findsOneWidget);
          expect(find.text('or a rest day goes'), findsOneWidget);

          // Tapping card body opens the v3 Habits page (V3.7m).
          await tester.tap(find.text('DAY'));
          await tester.pumpAndSettle();
          expect(find.byType(V3HabitsPage), findsOneWidget);
        });
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('Show the streak for sheet lists real habit names, marks chosen with check, and persists per person', (tester) async {
      final walk = _makeHabit(id: 'h_walk', name: 'Morning walk');
      final read = _makeHabit(id: 'h_read', name: 'Read before bed');
      final gym = _makeHabit(
        id: 'h_gym',
        name: 'Gym',
        cadence: 'weekly',
        targetDaysPerWeek: 3,
      );
      final checkins = <LocalHabitCheckin>[
        ..._dailyStreakCheckins(
          habitId: 'h_walk',
          lastDate: _kEveningNow,
          count: 23,
        ),
        ..._dailyStreakCheckins(
          habitId: 'h_read',
          lastDate: DateTime(2026, 10, 20),
          count: 17,
        ),
      ];

      await withClock(Clock.fixed(_kEveningNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            Consumer(
              builder: (context, ref, _) {
                final homeData = ref.watch(v3HomeDataProvider);
                return SizedBox(
                  width: 170.5,
                  child: V3HabitWidget(data: homeData.habit),
                );
              },
            ),
            overrides: _buildOverrides(
              userId: 'user_priya',
              habits: <LocalHabit>[walk, read, gym],
              checkins: checkins,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Starts on first due undone habit: 'Read before bed'.
        expect(find.text('Read before bed'), findsOneWidget);

        final pickerBtn = find.byKey(V3HabitWidget.pickerButtonKey);
        final pickerSize = tester.getSize(pickerBtn);
        expect(pickerSize.width, greaterThanOrEqualTo(48.0));
        expect(pickerSize.height, greaterThanOrEqualTo(48.0));

        await tester.tap(pickerBtn);
        await tester.pumpAndSettle();

        // V3Sheet opens with real habit names and check on 'Read before bed'.
        expect(find.text('SHOW THE STREAK FOR'), findsOneWidget);
        expect(find.byKey(V3HabitStreakSheet.optionKey('h_walk')), findsOneWidget);
        expect(find.byKey(V3HabitStreakSheet.optionKey('h_read')), findsOneWidget);
        expect(find.byKey(V3HabitStreakSheet.optionKey('h_gym')), findsOneWidget);

        // Pick 'Morning walk' -> sheet closes and card switches to 'Morning walk' (DAY 23, Done).
        await tester.tap(find.byKey(V3HabitStreakSheet.optionKey('h_walk')));
        await tester.pumpAndSettle();

        expect(find.text('SHOW THE STREAK FOR'), findsNothing);
        expect(find.text('Morning walk'), findsOneWidget);
        expect(find.text('23'), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('v3_home_habit_pick_home_v3_user_priya'),
          equals('h_walk'),
        );
        // Partner's preference slot remains untouched (stored per person).
        expect(
          prefs.getString('v3_home_habit_pick_home_v3_user_rohan'),
          isNull,
        );
      });
    });
  });

  group('V3LoanFreeWidget real EMI calculation, hide-when-empty & navigation', () {
    test('returns null (hidden) when household has no active EMIs or only finished EMIs', () {
      final regularSub = LocalSubscription(
        id: 'sub_netflix',
        homeId: 'home_v3',
        name: 'Netflix',
        amount: 649,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 25),
        category: 'Entertainment',
        isActive: true,
        isPrivate: false,
        createdBy: 'user_priya',
        createdAt: DateTime(2026, 1, 1),
      );
      final finishedEmi = _makeEmi(
        id: 'emi_done',
        name: 'Phone EMI',
        amount: 5000,
        nextDue: DateTime(2026, 10, 25),
        totalInstallments: 12,
        paidInstallments: 12,
      );

      expect(
        computeV3HomeLoanFreeFromV17(
          subscriptions: <LocalSubscription>[regularSub, finishedEmi],
          now: _kEveningNow,
        ),
        isNull,
      );
    });

    testWidgets('computes real last-instalment month, remaining/total amounts, renders V3Candles & opens the v3 Loans page (never EmiTrackerScreen)', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        // Nov 2026 next due + 34 remaining monthly instalments -> last instalment in Aug 2029!
        // 34 * 55,000 = 18,70,000 remaining; 60 * 55,000 = 33,00,000 total
        // Plus Car EMI: 20 * 23,000 = 4,60,000 remaining; 48 * 22,708.33... -> let's use exact:
        // Car EMI: 23,000 * 20 = 4,60,000 remaining; totalInstallments 47 -> 47 * 23,191.48...
        // Let's use clean figures: Wedding loan 55,000 x 60 (26 paid, 34 left = 18.7L of 33L, ends Aug 2029)
        // + Car loan 23,000 x 47 (27 paid, 20 left = 4.6L of 10.81L) -> 23.3L left of 43.81L!
        final weddingLoan = _makeEmi(
          id: 'emi_wedding',
          name: 'Wedding loan',
          amount: 55000,
          nextDue: DateTime(2026, 11, 5),
          totalInstallments: 60,
          paidInstallments: 26,
        );
        final carLoan = _makeEmi(
          id: 'emi_car',
          name: 'Car loan',
          amount: 23000,
          nextDue: DateTime(2026, 11, 10),
          totalInstallments: 47,
          paidInstallments: 27,
        );

        final loanData = computeV3HomeLoanFreeFromV17(
          subscriptions: <LocalSubscription>[weddingLoan, carLoan],
          now: _kEveningNow,
        )!;

        expect(loanData.remainingAmount, closeTo(2330000, 0.01));
        expect(loanData.totalAmount, closeTo(4381000, 0.01));
        expect(loanData.lastInstalmentMonth, equals(DateTime(2029, 8, 1)));
        expect(loanData.candleCounts.length, greaterThanOrEqualTo(2));

        await tester.pumpWidget(
          _wrapMaterial(
            SizedBox(
              width: 170.5,
              child: V3LoanFreeWidget(data: loanData),
            ),
            overrides: _buildOverrides(
              subscriptions: <LocalSubscription>[weddingLoan, carLoan],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('LOAN-FREE IN'), findsOneWidget);
        expect(find.byType(V3Candles), findsOneWidget);
        expect(find.text('₹23.3L left', findRichText: true), findsOneWidget);
        expect(find.text('of ₹43.8L', findRichText: true), findsOneWidget);
        expect(find.text('Aug ’29', findRichText: true), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(V3LoanFreeWidget.cardKey)).label,
          equals('Loan-free in August 2029, ₹23.3L left of ₹43.8L.'),
        );

        await tester.tap(find.byKey(V3LoanFreeWidget.cardKey));
        await tester.pumpAndSettle();
        expect(find.byType(EmiTrackerScreen), findsNothing);
        expect(find.byType(V3LoansPage), findsOneWidget);

        Navigator.of(tester.element(find.byType(V3LoansPage))).pop();
        await tester.pumpAndSettle();

        // Tear down the first scope before mounting with v3ShellProvider enabled.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        V3AutoPaymentOpenGate.resetTestState();

        await tester.pumpWidget(
          _wrapMaterial(
            SizedBox(
              width: 170.5,
              child: V3LoanFreeWidget(data: loanData),
            ),
            overrides: <Override>[
              ..._buildOverrides(
                subscriptions: <LocalSubscription>[weddingLoan, carLoan],
              ),
              v3ShellProvider.overrideWith(_EnabledV3ShellFlag.new),
              activeHomeCommitmentPaymentsProvider.overrideWith(
                (ref) => Stream.value(const <LocalCommitmentPayment>[]),
              ),
              activeHomeIncomesProvider.overrideWith(
                (ref) => Stream.value(const <LocalIncome>[]),
              ),
              activeHomeIncomeAmountsProvider.overrideWith(
                (ref) => Stream.value(const <LocalIncomeAmount>[]),
              ),
              activeHomeIncomeReceiptsProvider.overrideWith(
                (ref) => Stream.value(const <LocalIncomeReceipt>[]),
              ),
              commitmentsControllerProvider.overrideWithValue(
                _NoopCommitmentsController(),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3LoanFreeWidget.cardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3LoansPage), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('V3PhotoWidget shared photo (V3.10d), empty tile & Edit mode Replace/Remove', () {
    testWidgets('a picked photo is sealed on this phone and sent as home_photo_set; '
        'Replace and Remove (with Undo) are sent too', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      final tempDocsDir = Directory.systemTemp.createTempSync('cove_v3_photo_test_');
      addTearDown(() {
        if (tempDocsDir.existsSync()) {
          tempDocsDir.deleteSync(recursive: true);
        }
      });
      final keys = _MemoryPhotoKeys();
      await keys.saveKey('home_v3', Uint8List.fromList(List<int>.generate(32, (i) => i)));

      var pickRound = 0;
      Future<XFile?> fakePicker() async {
        pickRound++;
        final bytes = pickRound == 1 ? _kSamplePng1 : _kSamplePng2;
        return XFile.fromData(
          bytes,
          name: 'couple_$pickRound.png',
          mimeType: 'image/png',
        );
      }

      final sent = <(String, Map<String, dynamic>)>[];
      Future<void> record({
        required String eventType,
        required Map<String, dynamic> payload,
        String? targetHomeId,
      }) async {
        sent.add((eventType, payload));
      }

      final isEditingNotifier = ValueNotifier<bool>(false);
      addTearDown(isEditingNotifier.dispose);

      // File IO and the shrink isolate run for real; wait until [done].
      Future<void> settle([bool Function()? done]) async {
        for (var i = 0; i < 100; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
          if (done != null && done()) break;
          if (done == null && i >= 5) break;
        }
        // Let the caller's own awaits after the last send finish too.
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      Future<void> tapAndFlushIo(Finder target, bool Function() done) async {
        await tester.tap(target);
        await tester.pump();
        await settle(done);
      }

      final homeDir = Directory('${tempDocsDir.path}/cove_private/home/home_v3');
      List<File> photos() => homeDir.existsSync()
          ? homeDir
              .listSync()
              .whereType<File>()
              .where((f) => f.uri.pathSegments.last.startsWith('photo_'))
              .toList()
          : <File>[];

      try {
        await tester.pumpWidget(
          _wrapMaterial(
            ValueListenableBuilder<bool>(
              valueListenable: isEditingNotifier,
              builder: (context, editing, _) {
                return Consumer(
                  builder: (context, ref, _) {
                    final photoState = ref.watch(v3HomePhotoProvider);
                    return SizedBox(
                      width: 170.5,
                      child: V3PhotoWidget(
                        state: photoState,
                        isEditing: editing,
                      ),
                    );
                  },
                );
              },
            ),
            overrides: [
              ..._buildOverrides(
                photoPicker: fakePicker,
                docsDirectory: tempDocsDir,
                emitAction: record,
              ),
              homeKeyStoreProvider.overrideWithValue(keys),
            ],
          ),
        );
        await settle();

        // 1. Empty paper card state (486:11275).
        expect(find.byKey(V3PhotoWidget.emptyTileKey), findsOneWidget);
        expect(find.text('Add a photo of you two'), findsOneWidget);
        expect(find.text('Pin a favourite to Home.'), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(V3PhotoWidget.cardKey)).label,
          equals('Photo: Add a photo of you two. Pin a favourite to Home.'),
        );

        // 2. Tap to pick: sealed under cove_private/home/, one set event.
        await tapAndFlushIo(
          find.byKey(V3PhotoWidget.cardKey),
          () => find.text('Photo added to Home').evaluate().isNotEmpty,
        );

        expect(sent.map((e) => e.$1), [HomePhotoEventTypes.set]);
        expect(sent.single.$2['parts'], 1);
        final savedFilesAfterPick = photos();
        expect(savedFilesAfterPick, hasLength(1));
        final sealed = savedFilesAfterPick.first.readAsBytesSync();
        expect(PaperCrypto.isSealed(sealed), isTrue);
        expect(base64Decode(sent.single.$2['data'] as String), sealed);
        expect(Directory('${tempDocsDir.path}/v3_home_photos').existsSync(), isFalse);
        expect(find.text('Photo added to Home'), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(V3PhotoWidget.cardKey)).label,
          equals('Photo of the two of you on Home.'),
        );

        // 3. Enter Edit mode -> Replace & Remove (>= 48x48dp) appear.
        isEditingNotifier.value = true;
        await tester.pump();

        final replaceBtn = find.byKey(V3PhotoWidget.replaceButtonKey);
        final removeBtn = find.byKey(V3PhotoWidget.removeButtonKey);
        expect(replaceBtn, findsOneWidget);
        expect(removeBtn, findsOneWidget);
        expect(tester.getSize(replaceBtn).height, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(removeBtn).width, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(removeBtn).height, greaterThanOrEqualTo(48.0));

        // 4. Replace: a new sealed file replaces the old one and is sent.
        final firstFilePath = savedFilesAfterPick.first.path;
        await tapAndFlushIo(replaceBtn, () => sent.length == 2);

        expect(File(firstFilePath).existsSync(), isFalse);
        expect(photos(), hasLength(1));
        expect(sent.map((e) => e.$1), [HomePhotoEventTypes.set, HomePhotoEventTypes.set]);

        // 5. Remove: the file goes, the removal is sent, the empty card shows.
        await tapAndFlushIo(
          removeBtn,
          () => find.text('Photos taken off Home').evaluate().isNotEmpty,
        );

        expect(photos(), isEmpty);
        expect(sent.last.$1, HomePhotoEventTypes.removed);
        expect(sent.last.$2.containsKey('data'), isFalse);
        expect(find.byKey(V3PhotoWidget.emptyTileKey), findsOneWidget);
        expect(find.text('Photos taken off Home'), findsOneWidget);

        // 6. Undo sets the same picture again, as a new change.
        await tapAndFlushIo(
          find.byKey(const ValueKey<String>('v3_toast_undo')),
          // V3.11d: the state follows the sealed file read back, after the send.
          () => sent.length == 4 && find.byKey(V3PhotoWidget.emptyTileKey).evaluate().isEmpty,
        );

        expect(photos(), hasLength(1));
        expect(sent.last.$1, HomePhotoEventTypes.set);
        expect(find.byKey(V3PhotoWidget.emptyTileKey), findsNothing);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('V3HomeGrid tall 2-row packing with Habit + Photo + Loan-free', () {
    testWidgets('packs 340dp Habit left alongside stacked Photo + Loan-free right with 12dp gaps', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final emi = _makeEmi(
        id: 'emi_1',
        name: 'Home loan',
        amount: 45000,
        nextDue: DateTime(2026, 11, 5),
        totalInstallments: 48,
        paidInstallments: 14,
      );
      final habit = _makeHabit(id: 'h_1', name: 'Read before bed');

      await withClock(Clock.fixed(_kEveningNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            size: const Size(393, 1600),
            overrides: _buildOverrides(
              subscriptions: <LocalSubscription>[emi],
              habits: <LocalHabit>[habit],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final habitRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.habit)),
        );
        final photoRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
        );
        final loanFreeRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.loanFree)),
        );

        expect(habitRect.left, closeTo(20.0, 0.01));
        expect(habitRect.width, closeTo(170.5, 0.01));
        expect(loanFreeRect.left, closeTo(202.5, 0.01));
        expect(photoRect.left, closeTo(202.5, 0.01));
        expect(loanFreeRect.top, closeTo(habitRect.top, 0.01));
        expect(photoRect.top - loanFreeRect.bottom, closeTo(12.0, 0.01));
        expect(photoRect.bottom, closeTo(habitRect.bottom, 0.01));
      });
    });
  });
}
