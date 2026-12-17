import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _SwitchingAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final ValueNotifier<CoveUser> liveUser;
  _SwitchingAuthNotifier(this.liveUser);

  @override
  AsyncValue<CoveUser?> build() {
    void listener() {
      state = AsyncData(liveUser.value);
    }

    liveUser.addListener(listener);
    ref.onDispose(() => liveUser.removeListener(listener));
    return AsyncData(liveUser.value);
  }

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

class _FixedHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  final String homeId;
  _FixedHomeNotifier(this.homeId);

  @override
  String? build() => homeId;

  @override
  void setActiveHome(String next) => state = next;
}

class _FixedHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool hasPartner;
  _FixedHasPartnerNotifier(this.hasPartner);

  @override
  bool build() => hasPartner;
}

class _FixedUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedBudgetNotifier(this.initial);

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

final DateTime _kNow = DateTime(2026, 10, 21, 18, 30);

final LocalHome _kHome = LocalHome(
  id: 'home_edit_v3',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

LocalSubscription _makeEmi() {
  return LocalSubscription(
    id: 'emi_1',
    homeId: 'home_edit_v3',
    name: 'Car loan',
    amount: 23000,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, 11, 10),
    category: 'EMI',
    isActive: true,
    isPrivate: false,
    totalInstallments: 48,
    paidInstallments: 24,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

LocalHabit _makeHabit(String id, String name) {
  return LocalHabit(
    id: id,
    homeId: 'home_edit_v3',
    name: name,
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

List<Override> _buildOverrides({
  required AppDatabase db,
  ValueNotifier<CoveUser>? userNotifier,
  bool hasPartner = true,
  String partnerName = 'Rohan',
  Stream<List<LocalSubscription>>? subscriptionsStream,
  List<LocalSubscription> subscriptions = const <LocalSubscription>[],
  List<LocalHabit> habits = const <LocalHabit>[],
  CoveEventEmitter? emitAction,
}) {
  final activeUser = userNotifier ??
      ValueNotifier<CoveUser>(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      );

  return <Override>[
    // V3.7m: Home now reads the Time rows; these tests keep the v2 lists.
    v3TimeSourcesProvider.overrideWithValue(const AsyncValue.loading()),
    v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
    // V3.21p: the bell's dot reads Activity; these tests keep it quiet.
    v3LatestPartnerActivityProvider.overrideWith((ref) => Stream.value(null)),
    appDatabaseProvider.overrideWithValue(db),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kHome)),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(() => _SwitchingAuthNotifier(activeUser)),
    activeHomeIdProvider.overrideWith(() => _FixedHomeNotifier('home_edit_v3')),
    activeHomeHasPartnerProvider.overrideWith(
      () => _FixedHasPartnerNotifier(hasPartner),
    ),
    userProfileProvider.overrideWith(
      () => _FixedUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _FixedPartnerProfileNotifier(
        hasPartner
            ? PartnerProfileState(displayName: partnerName, userId: 'user_rohan')
            : const PartnerProfileState(),
      ),
    ),
    monthlyBudgetProvider.overrideWith(() => _FixedBudgetNotifier(50000)),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(<LocalExpense>[
        LocalExpense(
          id: 'exp_1',
          homeId: 'home_edit_v3',
          title: 'Groceries',
          amount: 18400,
          currency: 'INR',
          paidBy: 'user_priya',
          splitRatio: 0.5,
          isTransfer: false,
          expenseDate: _kNow,
          createdAt: _kNow,
        ),
      ]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => subscriptionsStream ?? Stream.value(subscriptions),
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
      (ref) => Stream.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(const <LocalList>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
    // V3.12i: the Mood and Documents previews in Add a widget.
    v3MoreMoodEntriesProvider.overrideWith((ref) => Stream.value(const <LocalMoodEntry>[])),
    v3MorePapersProvider.overrideWith((ref) => Stream.value(const <LocalPaper>[])),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
    if (emitAction != null) coveEmitActionProvider.overrideWithValue(emitAction),
  ];
}

Widget _wrapHome({
  required List<Override> overrides,
  Size size = const Size(393, 1800),
  Widget child = const V3Home(),
}) {
  return ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.noScaling,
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
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3.1e — Default layout & availability rules', () {
    testWidgets(
      'default layout skips unavailable kinds, shows Loan-free automatically once EMI data exists even after reorder, and keeps removed widgets off Home',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(() => tester.runAsync(db.close));

        final subsStream = StreamController<List<LocalSubscription>>.broadcast();
        addTearDown(subsStream.close);

        var emittedOutboxActions = 0;
        Future<void> failIfSynced({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          emittedOutboxActions++;
        }

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapHome(
              overrides: _buildOverrides(
                db: db,
                subscriptionsStream: subsStream.stream,
                emitAction: failIfSynced,
              ),
            ),
          );
          subsStream.add(const <LocalSubscription>[]);
          await tester.pumpAndSettle();

          // 1. Default order with 0 EMIs: Spent, Bills, Next plan, Habit, To-do, Photo
          //    (Loan-free + Big days/Goal/Savings/Money left have no data -> skipped).
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.nextPlan)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.habit)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.todo)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
            findsOneWidget,
          );
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.loanFree)),
            findsNothing,
          );

          final initialSpentRect = tester.getRect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
          );
          final initialBillsRect = tester.getRect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
          );
          expect(initialSpentRect.left, lessThan(initialBillsRect.left));

          // 2. Reorder Spent <-> Bills while Loan-free STILL has no data.
          await tester.tap(find.byKey(V3Home.editHomePillKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3EditWidgetActionsSheet.moveEarlierKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3Home.editDoneButtonKey));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          final swappedBillsRect = tester.getRect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
          );
          final swappedSpentRect = tester.getRect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
          );
          expect(swappedBillsRect.left, lessThan(swappedSpentRect.left));

          // 3. Now add an active EMI -> Loan-free was never removed, so it appears automatically!
          subsStream.add(<LocalSubscription>[_makeEmi()]);
          await tester.pumpAndSettle();

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.loanFree)),
            findsOneWidget,
          );

          // 4. Explicitly remove Loan-free -> stays off Home even though EMI data exists!
          await tester.tap(find.byKey(V3Home.editHomePillKey));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.loanFree)),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.loanFree)),
            findsNothing,
          );

          // Re-emitting EMI data still keeps removed Loan-free off Home.
          subsStream.add(<LocalSubscription>[_makeEmi()]);
          await tester.pumpAndSettle();
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.loanFree)),
            findsNothing,
          );

          final outboxRows = await tester.runAsync(
            () => db.select(db.localOutboxEvents).get(),
          );
          expect(outboxRows, isEmpty);
          expect(emittedOutboxActions, equals(0));
        });
      },
    );
  });

  group('V3.1e — Edit Home, drag reorder, remove/add + Undo & haptics', () {
    testWidgets(
      'supports Edit Home header, 48dp − remove + Undo, Add a widget sheet (partner & solo copy) + Undo, drag reorder with drop indicator, and selection-tick-only haptics',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(() => tester.runAsync(db.close));

        final hapticCalls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              hapticCalls.add(call.arguments?.toString() ?? 'vibrate');
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        var emittedOutboxActions = 0;
        Future<void> failIfSynced({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          emittedOutboxActions++;
        }

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapHome(
              overrides: _buildOverrides(
                db: db,
                hasPartner: true,
                partnerName: 'Ancy',
                subscriptions: <LocalSubscription>[_makeEmi()],
                emitAction: failIfSynced,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Enter Edit Home via the Edit Home pill.
          await tester.tap(find.byKey(V3Home.editHomePillKey));
          await tester.pumpAndSettle();

          expect(find.text('Edit Home'), findsOneWidget);
          expect(
            find.text('Hold and drag to move. Tap − to take one off.'),
            findsOneWidget,
          );
          expect(find.byKey(V3Home.editDoneButtonKey), findsOneWidget);
          expect(find.byKey(V3Home.addWidgetTileKey), findsOneWidget);

          // Verify 48x48dp accessible hit target on the − badge.
          final billsRemoveBadge = find.byKey(
            V3HomeGrid.removeBadgeKey(HomeWidgetKind.bills),
          );
          expect(tester.getSize(billsRemoveBadge).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(billsRemoveBadge).height, greaterThanOrEqualTo(48));

          // Drag-and-drop reorder: drag Spent onto Bills and verify the burnt drop indicator!
          final spentCenter = tester.getCenter(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
          );
          final billsCenter = tester.getCenter(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
          );

          final drag = await tester.startGesture(spentCenter);
          await tester.pump(const Duration(milliseconds: 600));
          await drag.moveTo(billsCenter);
          await tester.pump();

          expect(
            find.byKey(V3HomeGrid.dropIndicatorKey(HomeWidgetKind.bills)),
            findsOneWidget,
          );

          await drag.up();
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            tester
                .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)))
                .left,
            lessThan(
              tester
                  .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)))
                  .left,
            ),
          );

          // Remove Bills via − badge -> shows Undo toast.
          await tester.tap(billsRemoveBadge);
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
            findsNothing,
          );
          expect(find.text('Bills taken off Home'), findsOneWidget);

          // Tap Undo -> Bills returns to its exact slot (left of Spent)!
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
            findsOneWidget,
          );
          expect(
            tester
                .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)))
                .left,
            lessThan(
              tester
                  .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)))
                  .left,
            ),
          );

          // Remove Bills again, then open "Add a widget" sheet.
          await tester.tap(billsRemoveBadge);
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          await tester.tap(find.byKey(V3Home.addWidgetTileKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3AddWidgetSheet.sheetKey), findsOneWidget);
          expect(find.text('YOUR HOME'), findsOneWidget);
          expect(
            find.text('Tap one to add it. Ancy’s Home stays as it is.'),
            findsOneWidget,
          );
          // V3.12i: the old foot note is gone.
          expect(
            find.text('More come with Routines, Mood and Documents.'),
            findsNothing,
          );
          expect(
            find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.bills)),
            findsOneWidget,
          );
          // Future-phase unavailable kinds stay hidden from Add a widget too.
          expect(
            find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.savings)),
            findsNothing,
          );

          // Tap Bills preview -> closes sheet, adds Bills at the end, shows Undo toast!
          await tester.tap(
            find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.bills)),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(find.byKey(V3AddWidgetSheet.sheetKey), findsNothing);
          expect(find.text('Bills added to Home'), findsOneWidget);
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
            findsOneWidget,
          );

          // Bills was added at the END of the person's Home layoutJson!
          final savedAfterAdd = await tester.runAsync(
            () => db.getHomeLayout('home_edit_v3', 'user_priya'),
          );
          expect(savedAfterAdd, isNotNull);
          final parsedAfterAdd = HomeLayoutState.fromLayoutJson(
            savedAfterAdd!.layoutJson,
          );
          expect(parsedAfterAdd.orderedKinds.last, equals(HomeWidgetKind.bills));

          // Tap Undo on the "Bills added to Home" toast -> takes Bills back off!
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});
          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
            findsNothing,
          );

          // Exit Edit Home via Done pill.
          await tester.tap(find.byKey(V3Home.editDoneButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('Edit Home'), findsOneWidget); // pill label on normal Home
          expect(
            find.text('Hold and drag to move. Tap − to take one off.'),
            findsNothing,
          );

          // Every haptic call must be HapticFeedbackType.selectionClick only.
          expect(hapticCalls, isNotEmpty);
          for (final call in hapticCalls) {
            expect(call, equals('HapticFeedbackType.selectionClick'));
          }

          // Zero outbox events ever written.
          final outboxRows = await tester.runAsync(
            () => db.select(db.localOutboxEvents).get(),
          );
          expect(outboxRows, isEmpty);
          expect(emittedOutboxActions, equals(0));
        });

        // Also verify solo subtitle copy (no partner pronouns or partner clause).
        expect(
          V3AddWidgetSheet.subtitleForPartner(null),
          equals('Tap one to add it.'),
        );
        expect(
          V3AddWidgetSheet.subtitleForPartner('Rohan'),
          equals('Tap one to add it. Rohan’s Home stays as it is.'),
        );
      },
    );
  });

  group('V3.1e — WCAG 2.5.7 non-drag path (sheet + Semantics custom actions)', () {
    testWidgets(
      'tapping widget body opens Move earlier / Move later / Remove sheet and Semantics exposes matching custom actions',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final semanticsHandle = tester.ensureSemantics();

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(() => tester.runAsync(db.close));

        try {
          await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapHome(
              overrides: _buildOverrides(db: db),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3Home.editHomePillKey));
          await tester.pumpAndSettle();

          // 1. Tap first widget (Spent) -> Move earlier disabled, Move later enabled.
          await tester.tap(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)));
          await tester.pumpAndSettle();

          expect(find.byKey(V3EditWidgetActionsSheet.sheetKey), findsOneWidget);
          final moveEarlierNodeOnFirst = tester.getSemantics(
            find.byKey(V3EditWidgetActionsSheet.moveEarlierKey),
          );
          expect(
            moveEarlierNodeOnFirst.flagsCollection.isEnabled,
            equals(ui.Tristate.isFalse),
          );

          // Tap Move later -> Spent moves after Bills!
          await tester.tap(find.byKey(V3EditWidgetActionsSheet.moveLaterKey));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            tester
                .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)))
                .left,
            lessThan(
              tester
                  .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)))
                  .left,
            ),
          );

          // 2. Verify CustomSemanticsActions on Spent (now at visible index 1):
          //    Move earlier, Move later, and Remove are all exposed!
          final spentSemanticsFinder = find.semantics.byLabel(
            RegExp(r'^Spent, position 2 of '),
          );
          expect(spentSemanticsFinder, findsOne);
          final spentNode = spentSemanticsFinder.evaluate().single;
          final spentData = spentNode.getSemanticsData();
          final actionIds = spentData.customSemanticsActionIds ?? const <int>[];
          final actionLabels = actionIds
              .map((id) => CustomSemanticsAction.getAction(id)?.label)
              .whereType<String>()
              .toList();
          expect(
            actionLabels,
            containsAll(<String>['Move earlier', 'Move later', 'Remove']),
          );

          // Invoke "Move earlier" directly through the Semantics pipeline!
          final moveEarlierId = CustomSemanticsAction.getIdentifier(
            V3HomeGrid.moveEarlierSemanticsAction,
          );
          tester.semantics.performAction(
            spentSemanticsFinder,
            SemanticsAction.customAction,
            args: moveEarlierId,
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            tester
                .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)))
                .left,
            lessThan(
              tester
                  .getRect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)))
                  .left,
            ),
          );

          // Invoke "Remove" directly through the Semantics pipeline!
          final spentFirstFinder = find.semantics.byLabel(
            RegExp(r'^Spent, position 1 of '),
          );
          final removeId = CustomSemanticsAction.getIdentifier(
            V3HomeGrid.removeSemanticsAction,
          );
          tester.semantics.performAction(
            spentFirstFinder,
            SemanticsAction.customAction,
            args: removeId,
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
            findsNothing,
          );
          expect(find.text('Spent taken off Home'), findsOneWidget);
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('V3.1e — Per-person LocalHomeLayouts isolation & Backup/Restore round trip', () {
    testWidgets(
      'persists layout + Habit choice per person in LocalHomeLayouts and round-trips through BackupSnapshotService + BackupCrypto with zero outbox writes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final sourceDb = AppDatabase(NativeDatabase.memory());
        final restoredDb = AppDatabase(NativeDatabase.memory());
        addTearDown(() async {
          await tester.runAsync(sourceDb.close);
          await tester.runAsync(restoredDb.close);
        });

        await tester.runAsync(() async {
          await sourceDb.into(sourceDb.localHomes).insert(_kHome);
        });

        final userNotifier = ValueNotifier<CoveUser>(
          const CoveUser(
            id: 'user_priya',
            email: 'priya@cove.test',
            displayName: 'Priya',
          ),
        );
        addTearDown(userNotifier.dispose);

        final walkHabit = _makeHabit('hab_walk', 'Morning walk');
        final readHabit = _makeHabit('hab_read', 'Read before bed');

        await withClock(Clock.fixed(_kNow), () async {
          await tester.pumpWidget(
            _wrapHome(
              overrides: _buildOverrides(
                db: sourceDb,
                userNotifier: userNotifier,
                habits: <LocalHabit>[walkHabit, readHabit],
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Priya selects "Read before bed" on Habit and removes Photo from her Home.
          await tester.tap(find.byKey(V3HabitWidget.pickerButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3HabitStreakSheet.optionKey('hab_read')));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          await tester.tap(find.byKey(V3Home.editHomePillKey));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.photo)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3Home.editDoneButtonKey));
          await tester.pumpAndSettle();
          await tester.runAsync(() async {});

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
            findsNothing,
          );
          expect(find.text('Read before bed'), findsOneWidget);

          // Switch active member to Rohan on the SAME home -> Rohan still has
          // Photo on his Home and defaults to the first habit ("Morning walk")!
          SelectedHomeHabitIdNotifier.resetTestState();
          userNotifier.value = const CoveUser(
            id: 'user_rohan',
            email: 'rohan@cove.test',
            displayName: 'Rohan',
          );
          await tester.pump();
          await tester.runAsync(() async {});
          await tester.pumpAndSettle();

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
            findsOneWidget,
          );
          expect(find.text('Morning walk'), findsOneWidget);

          // Export + seal backup from sourceDb, then open + restore into restoredDb!
          await tester.runAsync(() async {
            final keyStore = HomeKeyStore();
            await keyStore.saveKey('home_edit_v3', BackupCrypto.randomBytes(32));
            final exported = await BackupSnapshotService(
              db: sourceDb,
              keyStore: keyStore,
            ).export();

            final fastKdf = BackupKdfParams(
              salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
              memoryKiB: 64,
              iterations: 1,
              parallelism: 1,
            );
            final kek = await BackupCrypto.deriveKey('calm-passphrase', fastKdf);
            final sealed = BackupCrypto.seal(
              payload: exported,
              kek: kek,
              kdf: fastKdf,
              schemaVersion: sourceDb.schemaVersion,
              appVersion: '3.0.0-alpha.1+3',
              createdAt: _kNow,
            );
            final opened = await BackupCrypto.open(
              envelopeBytes: sealed,
              passphrase: 'calm-passphrase',
            );

            await BackupSnapshotService(
              db: restoredDb,
              keyStore: HomeKeyStore(),
            ).restore(opened.payload);

            expect(await sourceDb.select(sourceDb.localOutboxEvents).get(), isEmpty);
            expect(
              await restoredDb.select(restoredDb.localOutboxEvents).get(),
              isEmpty,
            );
          });

          // Mount V3Home as Priya against restoredDb -> Photo stays off and
          // "Read before bed" is restored from LocalHomeLayouts!
          V3HomeLayoutNotifier.resetTestState();
          SelectedHomeHabitIdNotifier.resetTestState();
          userNotifier.value = const CoveUser(
            id: 'user_priya',
            email: 'priya@cove.test',
            displayName: 'Priya',
          );

          await tester.pumpWidget(
            _wrapHome(
              overrides: _buildOverrides(
                db: restoredDb,
                userNotifier: userNotifier,
                habits: <LocalHabit>[walkHabit, readHabit],
              ),
            ),
          );
          await tester.runAsync(() async {});
          await tester.pumpAndSettle();

          expect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.photo)),
            findsNothing,
          );
          expect(find.text('Read before bed'), findsOneWidget);
        });
      },
    );
  });

  group('V3.12i — Mood and Documents: add, move and remove', () {
    testWidgets('each is added from Add a widget, moved and removed like the others',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      Future<List<HomeWidgetKind>> saved() async {
        final row = await tester.runAsync(
          () => db.getHomeLayout('home_edit_v3', 'user_priya'),
        );
        return HomeLayoutState.fromLayoutJson(row!.layoutJson).orderedKinds;
      }

      Future<void> openSheet() async {
        await tester.ensureVisible(find.byKey(V3Home.addWidgetTileKey));
        await tester.tap(find.byKey(V3Home.addWidgetTileKey));
        await tester.pumpAndSettle();
      }

      Future<void> addFromSheet(HomeWidgetKind kind) async {
        await openSheet();
        final preview = find.byKey(V3AddWidgetSheet.previewKey(kind));
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        await tester.tap(preview);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        await tester.pumpAndSettle();
      }

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(_wrapHome(overrides: _buildOverrides(db: db)));
        await tester.pumpAndSettle();

        // Not on Home by default.
        expect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.mood)), findsNothing);
        expect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.documents)),
          findsNothing,
        );

        await tester.tap(find.byKey(V3Home.editHomePillKey));
        await tester.pumpAndSettle();

        await openSheet();
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.mood)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.documents)),
          findsOneWidget,
        );
        // Routines and Free together arrived with V3.12j.
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.routines)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.freeTogether)),
          findsOneWidget,
        );
        expect(
          find.text('More come with Routines, Mood and Documents.'),
          findsNothing,
        );
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();

        await addFromSheet(HomeWidgetKind.mood);
        expect(find.text('Mood added to Home'), findsOneWidget);
        expect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.mood)), findsOneWidget);
        expect((await saved()).last, HomeWidgetKind.mood);

        await addFromSheet(HomeWidgetKind.documents);
        expect(find.text('Documents added to Home'), findsOneWidget);
        expect((await saved()).last, HomeWidgetKind.documents);

        // Each has the badge, like the others.
        expect(
          find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.mood)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.documents)),
          findsOneWidget,
        );

        // Move Documents earlier, before Mood.
        final docsSlot = find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.documents));
        await tester.ensureVisible(docsSlot);
        await tester.tap(docsSlot);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditWidgetActionsSheet.moveEarlierKey));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        final order = await saved();
        expect(
          order.indexOf(HomeWidgetKind.documents),
          lessThan(order.indexOf(HomeWidgetKind.mood)),
        );

        // Remove Mood: it goes back into the sheet.
        final moodBadge = find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.mood));
        await tester.ensureVisible(moodBadge);
        await tester.tap(moodBadge);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        expect(find.text('Mood taken off Home'), findsOneWidget);
        expect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.mood)), findsNothing);
        expect(await saved(), isNot(contains(HomeWidgetKind.mood)));

        // Remove Documents too.
        final docsBadge =
            find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.documents));
        await tester.ensureVisible(docsBadge);
        await tester.tap(docsBadge);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        expect(await saved(), isNot(contains(HomeWidgetKind.documents)));

        await openSheet();
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.mood)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.documents)),
          findsOneWidget,
        );
      });
    });
  });

  group('V3.12j — Routines and Free together: add, move and remove', () {
    testWidgets('each is added from Add a widget, moved and removed like the others',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      Future<List<HomeWidgetKind>> saved() async {
        final row = await tester.runAsync(
          () => db.getHomeLayout('home_edit_v3', 'user_priya'),
        );
        return HomeLayoutState.fromLayoutJson(row!.layoutJson).orderedKinds;
      }

      Future<void> openSheet() async {
        await tester.ensureVisible(find.byKey(V3Home.addWidgetTileKey));
        await tester.tap(find.byKey(V3Home.addWidgetTileKey));
        await tester.pumpAndSettle();
      }

      Future<void> addFromSheet(HomeWidgetKind kind) async {
        await openSheet();
        final preview = find.byKey(V3AddWidgetSheet.previewKey(kind));
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        await tester.tap(preview);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        await tester.pumpAndSettle();
      }

      Future<void> removeKind(HomeWidgetKind kind) async {
        final badge = find.byKey(V3HomeGrid.removeBadgeKey(kind));
        await tester.ensureVisible(badge);
        await tester.tap(badge);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
      }

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(_wrapHome(overrides: _buildOverrides(db: db)));
        await tester.pumpAndSettle();

        expect(find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.routines)), findsNothing);
        expect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.freeTogether)),
          findsNothing,
        );

        await tester.tap(find.byKey(V3Home.editHomePillKey));
        await tester.pumpAndSettle();

        await addFromSheet(HomeWidgetKind.routines);
        expect(find.text('Routines added to Home'), findsOneWidget);
        expect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.routines)),
          findsOneWidget,
        );
        expect((await saved()).last, HomeWidgetKind.routines);

        await addFromSheet(HomeWidgetKind.freeTogether);
        expect(find.text('Free together added to Home'), findsOneWidget);
        expect((await saved()).last, HomeWidgetKind.freeTogether);

        expect(
          find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.routines)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.freeTogether)),
          findsOneWidget,
        );

        final freeSlot =
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.freeTogether));
        await tester.ensureVisible(freeSlot);
        await tester.tap(freeSlot);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditWidgetActionsSheet.moveEarlierKey));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {});
        final order = await saved();
        expect(
          order.indexOf(HomeWidgetKind.freeTogether),
          lessThan(order.indexOf(HomeWidgetKind.routines)),
        );

        await removeKind(HomeWidgetKind.routines);
        expect(find.text('Routines taken off Home'), findsOneWidget);
        expect(await saved(), isNot(contains(HomeWidgetKind.routines)));
        await removeKind(HomeWidgetKind.freeTogether);
        expect(await saved(), isNot(contains(HomeWidgetKind.freeTogether)));

        await openSheet();
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.routines)),
          findsOneWidget,
        );
        expect(
          find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.freeTogether)),
          findsOneWidget,
        );
      });
    });
  });
}
