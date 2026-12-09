import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/theme_provider.dart';
import 'package:cove/core/widgets/cove_floating_bar.dart';
import 'package:cove/features/activity/activity_controller.dart';
import 'package:cove/features/activity/activity_read_status_controller.dart';
import 'package:cove/features/activity/activity_screen.dart';
import 'package:cove/features/add/add_flow.dart';
import 'package:cove/features/app_shell.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/calendar/calendar_screen.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/features/changelog/changelog_models.dart';
import 'package:cove/features/expenses/expenses_screen.dart';
import 'package:cove/features/habits/habits_screen.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/lists/lists_screen.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/routines/routine_screen.dart';
import 'package:cove/features/today/today_screen.dart';
import 'package:cove/features/weather/weather_controller.dart';
import 'package:cove/features/weather/weather_model.dart';
import 'package:cove/features/widgets/cove_widget_service.dart';
import 'package:cove/features/widgets/cove_widget_tick_service.dart';
import 'package:cove/main.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/sync/sync_engine.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/fake_backup_remote.dart';

class _FakeAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData(
    CoveUser(
      id: 'user_alex',
      email: 'alex@cove.test',
      displayName: 'Alex',
    ),
  );

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Alex',
    String email = 'alex@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _FakeActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_123';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _FakeActivePartnerNotifier extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _FakePartnerProfileNotifier extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(displayName: 'Sophia', userId: 'user_sophia');
}

class _FakeUserProfileNotifier extends UserProfileNotifier {
  @override
  UserProfileState build() => const UserProfileState(
    displayName: 'Alex',
    email: 'alex@cove.test',
  );
}

class _FakeWeatherNotifier extends WeatherNotifier {
  @override
  WeatherData? build() => null;

  @override
  Future<void> refreshWeather({bool force = false}) async {}
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService();

  @override
  Future<void> initializeLocalNotifications() async {}

  @override
  Future<void> initializeFcm({String? fallbackToken}) async {}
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

class _StubSyncEngine extends Fake implements SyncEngineImpl {
  @override
  void Function(CoveNotificationPayload payload)? onInboundActivityReceived;

  @override
  SyncConnectionState get currentState => SyncConnectionState.connected;

  @override
  Stream<SyncConnectionState> get connectionState =>
      Stream.value(SyncConnectionState.connected);

  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {}

  @override
  Future<void> stop() async {}
}

class _StubRoutineController extends RoutineController {
  _StubRoutineController(super.ref);

  @override
  Future<void> seedDefaultRoutinesIfEmpty() async {}
}

class _StubListController extends ListController {
  _StubListController(super.ref);

  @override
  Future<void> ensureDefaultLists() async {}
}

class _FakeActivityReadStatusNotifier extends ActivityReadNotifier {
  @override
  ActivityReadState build() => const ActivityReadState();

  @override
  Future<void> markAllAsRead() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _FakeWidgetBridge implements CoveWidgetPlatformBridge {
  final StreamController<Uri?> clickController =
      StreamController<Uri?>.broadcast();
  Uri? initialUri;

  @override
  bool get isSupported => true;

  @override
  Future<String> renderFlutterWidget(
    Widget widget, {
    required String key,
    required Size logicalSize,
    double? pixelRatio,
  }) async => '/tmp/$key.png';

  @override
  Future<bool?> saveWidgetData<T>(String id, T? data) async => true;

  @override
  Future<bool?> updateWidget({
    required String androidName,
    required String qualifiedAndroidName,
  }) async => true;

  @override
  Future<Uri?> initiallyLaunchedFromHomeWidget() async => initialUri;

  @override
  Stream<Uri?> get widgetClicked => clickController.stream;

  void dispose() {
    clickController.close();
  }
}

class _NoopRefreshScheduler implements WidgetRefreshScheduler {
  @override
  bool get isSupported => true;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> schedulePeriodicRefresh() async {}
}

class _NoopTickService extends Fake implements CoveWidgetTickService {
  @override
  void registerMainIsolatePort() {}

  @override
  Future<List<WidgetTickResult>> replayUnappliedIntentsOnAppStart() async =>
      const <WidgetTickResult>[];
}

class _FixedV3FlagNotifier extends V3ShellFlagNotifier {
  final bool initial;
  _FixedV3FlagNotifier(this.initial);

  @override
  bool build() => initial;
}

final _kFixedNow = DateTime(2026, 10, 15, 10, 30);

final _kTestHome = LocalHome(
  id: 'home_123',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_alex',
  currency: 'INR',
);

final _kSampleList = LocalList(
  id: 'list_1',
  homeId: 'home_123',
  name: 'Groceries',
  isArchived: false,
  createdAt: _kFixedNow,
  createdBy: 'user_alex',
);

final _kSampleListItems = <LocalListItem>[
  LocalListItem(
    id: 'item_1',
    homeId: 'home_123',
    listId: 'list_1',
    title: 'Organic Almond Milk',
    isCompleted: false,
    createdAt: _kFixedNow,
    createdBy: 'user_alex',
  ),
];

final _kSampleExpenses = <LocalExpense>[
  LocalExpense(
    id: 'exp_1',
    homeId: 'home_123',
    title: 'Farmer Market Basket',
    amount: 1240,
    currency: 'INR',
    category: 'Groceries',
    paidBy: 'user_alex',
    splitRatio: 0.5,
    isTransfer: false,
    expenseDate: _kFixedNow,
    createdAt: _kFixedNow,
  ),
];

final _kSampleSubscriptions = <LocalSubscription>[
  LocalSubscription(
    id: 'sub_1',
    homeId: 'home_123',
    name: 'Home Broadband',
    amount: 999,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, 10, 16),
    category: 'Utilities',
    isActive: true,
    isPrivate: false,
    createdBy: 'user_alex',
    createdAt: DateTime(2026, 1, 1),
  ),
];

final _kSampleHabits = <LocalHabit>[
  LocalHabit(
    id: 'hab_1',
    homeId: 'home_123',
    name: 'Morning Walk',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'user_alex',
  ),
];

final _kSampleRoutines = <Routine>[
  Routine(
    id: 'routine_1',
    homeId: 'home_123',
    name: 'Weekdays',
    days: const [1, 2, 3, 4, 5],
    createdAt: DateTime(2026, 1, 1),
  ),
];

List<Override> _buildShellOverrides({
  bool? v3Enabled,
  NotificationService? notificationService,
  CoveWidgetPlatformBridge? widgetBridge,
}) {
  final stubDb = _StubAppDatabase();
  final stubSync = _StubSyncEngine();
  final notif = notificationService ?? _FakeNotificationService();
  final bridge = widgetBridge ?? _FakeWidgetBridge();

  return <Override>[
    if (v3Enabled != null)
      v3ShellProvider.overrideWith(() => _FixedV3FlagNotifier(v3Enabled)),
    notificationServiceProvider.overrideWithValue(notif),
    backupRemoteProvider.overrideWithValue(FakeBackupRemote()),
    coveWidgetTickServiceProvider.overrideWithValue(_NoopTickService()),
    coveWidgetServiceProvider.overrideWith(
      (ref) => CoveWidgetService(
        bridge: bridge,
        scheduler: _NoopRefreshScheduler(),
      ),
    ),
    coveWidgetAutoSyncProvider.overrideWithValue(null),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    appDatabaseProvider.overrideWithValue(stubDb),
    syncEngineProvider.overrideWithValue(stubSync),
    authProvider.overrideWith(_FakeAuthNotifier.new),
    activeHomeIdProvider.overrideWith(_FakeActiveHomeNotifier.new),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kTestHome)),
    userHomesProvider.overrideWith(
      (ref) => Stream.value(<LocalHome>[_kTestHome]),
    ),
    activeHomeHasPartnerProvider.overrideWith(_FakeActivePartnerNotifier.new),
    partnerProfileProvider.overrideWith(_FakePartnerProfileNotifier.new),
    userProfileProvider.overrideWith(_FakeUserProfileNotifier.new),
    rawNotificationPreferencesProvider.overrideWith(
      (ref) => Stream.value(null),
    ),
    activityReadStatusProvider.overrideWith(
      _FakeActivityReadStatusNotifier.new,
    ),
    activityFeedProvider.overrideWith((ref) => Stream.value(const [])),
    unreadActivityCountProvider.overrideWith((ref) => 0),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    weatherProvider.overrideWith(_FakeWeatherNotifier.new),
    activeHomeCalendarEventsProvider.overrideWith((ref) => Stream.value([])),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(_kSampleSubscriptions),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(_kSampleHabits),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value([]),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(<LocalList>[_kSampleList]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (ref, listId) => Stream.value(_kSampleListItems),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(_kSampleListItems),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(_kSampleExpenses),
    ),
    homeClockNowProvider.overrideWithValue(DateTime(2026, 11, 15, 10, 30)),
    activeHomeMoneyDateMarksProvider.overrideWithValue(
      AsyncData<List<LocalMoneyDateMark>>(<LocalMoneyDateMark>[
        LocalMoneyDateMark(
          homeId: 'home_123',
          month: '2026-09',
          userId: 'user_alex',
          seenAt: DateTime.utc(2026, 10, 1, 20, 0),
        ),
        LocalMoneyDateMark(
          homeId: 'home_123',
          month: '2026-10',
          userId: 'user_alex',
          seenAt: DateTime.utc(2026, 11, 1, 20, 0),
        ),
      ]),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(_kSampleRoutines),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value([]),
    ),
    routineEventsProvider('routine_1').overrideWith(
      (ref) => Stream.value(const []),
    ),
    routineControllerProvider.overrideWith(
      (ref) => _StubRoutineController(ref),
    ),
    listControllerProvider.overrideWith(
      (ref) => _StubListController(ref),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value([])),
    coveEmitActionProvider.overrideWithValue((
      {required String eventType,
      required Map<String, dynamic> payload,
      String? targetHomeId}) async {}),
  ];
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    V3ShellFlagNotifier.resetTestState();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{
      // Suppress What's Fresh modal during shell navigation tests.
      kCoveLastSeenFreshVersionKey: kCoveCurrentAppVersion,
    });
  });

  tearDown(() {
    V3ShellFlagNotifier.resetTestState();
  });

  group('v3Shell flag defaults & persistence', () {
    test('defaults off in release and on in debug when useRuntimeBuildDefault is active', () {
      expect(V3ShellFlagNotifier.resolveDefault(isDebug: false), isFalse);
      expect(V3ShellFlagNotifier.resolveDefault(isDebug: true), isTrue);

      V3ShellFlagNotifier.useRuntimeBuildDefault = true;
      final debugContainer = ProviderContainer();
      addTearDown(debugContainer.dispose);
      expect(debugContainer.read(v3ShellProvider), isTrue);
    });

    test('persists toggle state in SharedPreferences across container restarts', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      V3ShellFlagNotifier.useRuntimeBuildDefault = true;

      final first = ProviderContainer();
      expect(first.read(v3ShellProvider), isTrue);
      await first.read(v3ShellProvider.notifier).setEnabled(false);
      expect(first.read(v3ShellProvider), isFalse);
      first.dispose();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(V3ShellFlagNotifier.prefKey), isFalse);

      // Simulate cold app restart preloading SharedPreferences in main().
      V3ShellFlagNotifier.resetTestState();
      V3ShellFlagNotifier.useRuntimeBuildDefault = true;
      V3ShellFlagNotifier.cachedInitialValue =
          prefs.getBool(V3ShellFlagNotifier.prefKey);

      final second = ProviderContainer();
      addTearDown(second.dispose);
      expect(second.read(v3ShellProvider), isFalse);
    });

    testWidgets('turning the flag on forces ThemeMode.light and swaps shell; v3 settings have no "Try the new Cove"', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: _buildShellOverrides(),
      );
      addTearDown(container.dispose);

      // Start in dark mode with v3Shell off -> v2 TodayScreen + CoveFloatingBar.
      expect(container.read(themeModeProvider), equals(ThemeMode.dark));
      expect(container.read(v3ShellProvider), isFalse);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CoveApp(homeOverride: AppShell()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(CoveFloatingBar), findsOneWidget);
      expect(find.byType(V3Nav), findsNothing);
      expect(
        Theme.of(tester.element(find.byType(TodayScreen))).brightness,
        equals(Brightness.dark),
      );

      // Flip v3Shell ON -> forces ThemeMode.light and swaps to V3Shell + V3Nav.
      await container.read(v3ShellProvider.notifier).setEnabled(true);
      await tester.pumpAndSettle();

      expect(find.byType(V3Shell), findsOneWidget);
      expect(find.byType(V3Nav), findsOneWidget);
      expect(find.byType(V3Home), findsOneWidget);
      expect(find.byType(CoveFloatingBar), findsNothing);
      expect(
        Theme.of(tester.element(find.byType(V3Home))).brightness,
        equals(Brightness.light),
      );

      // Open More -> Profile and settings (V3.8i): light, and no
      // "Try the new Cove" row any more (v3 is light only; the row is v2's).
      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.more)));
      await tester.pumpAndSettle();
      expect(find.byType(V3MorePage), findsOneWidget);
      await tester.tap(find.byKey(V3MorePage.profileRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3ProfilePage), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(V3ProfilePage))).brightness,
        equals(Brightness.light),
      );
      expect(find.text('Try the new Cove'), findsNothing);

      // The flag still turns v3 off (outside the v3 page).
      await container.read(v3ShellProvider.notifier).setEnabled(false);
      await tester.pumpAndSettle();

      expect(container.read(v3ShellProvider), isFalse);
      // Profile and settings is pushed from More (V3.8b); back shows v2.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CoveFloatingBar), findsOneWidget);
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(TodayScreen))).brightness,
        equals(Brightness.dark),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('Flag ON — V3Shell destinations, settings gear, Add button & Android back', () {
    testWidgets('nav selection switches Home / Money / Time / More and settings gear opens V3ProfilePage', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await withClock(Clock.fixed(_kFixedNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildShellOverrides(v3Enabled: true),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Home -> V3Home with live member names (ALEX ∞ SOPHIA).
        expect(find.byType(V3Home), findsOneWidget);
        expect(find.text('ALEX\uFFFCSOPHIA'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(V3Home.headerAvatarsKey)),
          equals(const Offset(20, 64)),
        );
        final settingsSize = tester.getSize(
          find.byKey(V3Home.settingsButtonKey),
        );
        expect(settingsSize.width, greaterThanOrEqualTo(48));
        expect(settingsSize.height, greaterThanOrEqualTo(48));

        // Settings gear on V3Home pushes V3ProfilePage in light mode.
        await tester.tap(find.byKey(V3Home.settingsButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3ProfilePage), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(V3ProfilePage))).brightness,
          equals(Brightness.light),
        );

        // Back button on pushed V3ProfilePage returns to V3Home.
        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(V3Home), findsOneWidget);

        // 2. Money -> V3MoneyPage (v3 Money overview in light mode).
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
        await tester.pumpAndSettle();
        expect(find.byType(V3MoneyPage), findsOneWidget);
        expect(find.byType(ExpensesScreen), findsNothing);
        expect(
          Theme.of(tester.element(find.byType(V3MoneyPage))).brightness,
          equals(Brightness.light),
        );

        // 3. Time -> the calendar's Day view (V3.17a), no back arrow.
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.time)));
        await tester.pumpAndSettle();
        expect(find.byType(V3CalendarDayPage), findsOneWidget);
        expect(find.byType(CalendarScreen), findsNothing);
        expect(find.bySemanticsLabel('Back'), findsNothing);
        // Week swaps in place inside the tab; the view pick holds there.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(V3CalendarDayPage)),
        );
        container.read(v3ViewProvider.notifier).pick(V3View.viewer);
        await tester.tap(find.byKey(V3CalendarDayPage.viewKey('week')));
        await tester.pumpAndSettle();
        expect(find.byType(V3CalendarWeekPage), findsOneWidget);
        expect(find.byType(V3Nav), findsWidgets);
        expect(container.read(v3ViewProvider), V3View.viewer);
        // Leaving Time and coming back: Day again, on Together.
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
        await tester.pumpAndSettle();
        expect(container.read(v3ViewProvider), V3View.together);
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.time)));
        await tester.pumpAndSettle();
        expect(find.byType(V3CalendarDayPage), findsOneWidget);
        expect(find.byType(V3CalendarWeekPage), findsNothing);

        // 4. More -> V3MorePage (V3.8b).
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.more)));
        await tester.pumpAndSettle();
        expect(find.byType(V3MorePage), findsOneWidget);
        expect(find.byType(V3ProfilePage), findsNothing);

        // 5. Home -> back to V3Home.
        await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.home)));
        await tester.pumpAndSettle();
        expect(find.byType(V3Home), findsOneWidget);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('detached + button opens v3 Add picker when v3Shell is on and v2 AddFlow when off', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() => V3PrimaryIcons.precacheAll());

      await withClock(Clock.fixed(_kFixedNow), () async {
        // 1. Flag ON -> opens v3 Add picker sheet.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('scope_v3_on'),
            overrides: _buildShellOverrides(v3Enabled: true),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3Nav.addKey));
        await tester.pumpAndSettle();

        expect(find.byType(V3AddFlow), findsOneWidget);
        expect(find.byType(V3AddPickerSheet), findsOneWidget);
        expect(find.text('What are you adding?'), findsOneWidget);
        expect(find.byType(AddFlow), findsNothing);

        // Close v3 sheet via grabber.
        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddPickerSheet), findsNothing);

        // 2. Flag OFF -> keeps v2 AddFlow untouched.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('scope_v3_off'),
            overrides: _buildShellOverrides(v3Enabled: false),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('cove_bar_add_orb')));
        await tester.pumpAndSettle();

        expect(find.byType(AddFlow), findsOneWidget);
        expect(find.byType(V3AddFlow), findsNothing);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('Android back pops pushed routes, returns non-Home tabs to Home, and double-press exits on Home', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var popSystemCalled = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'SystemNavigator.pop') {
              popSystemCalled = true;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await withClock(Clock.fixed(_kFixedNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildShellOverrides(v3Enabled: true),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Push V3ProfilePage via Home settings gear -> back pops to V3Home.
        await tester.tap(find.byKey(V3Home.settingsButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3ProfilePage), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(V3Home), findsOneWidget);

        // 2. Non-Home tabs (Money, Time, More) -> back returns to V3Home.
        for (final place in <V3NavPlace>[
          V3NavPlace.money,
          V3NavPlace.time,
          V3NavPlace.more,
        ]) {
          await tester.tap(find.byKey(V3Nav.placeKey(place)));
          await tester.pumpAndSettle();
          expect(find.byType(V3Home), findsNothing);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(V3Home), findsOneWidget);
          expect(popSystemCalled, isFalse);
        }

        // 3. On Home: first back shows 'Press back again to exit', second exits.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Press back again to exit'), findsOneWidget);
        expect(popSystemCalled, isFalse);

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(popSystemCalled, isTrue);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('Flag ON — Deep links, notification taps & home_widget callbacks', () {
    testWidgets('notification taps and widget URIs land on the right v2 screen inside V3Shell', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeNotif = _FakeNotificationService();
      final fakeBridge = _FakeWidgetBridge();
      addTearDown(fakeBridge.dispose);

      await withClock(Clock.fixed(_kFixedNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildShellOverrides(
              v3Enabled: true,
              notificationService: fakeNotif,
              widgetBridge: fakeBridge,
            ),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(V3Home), findsOneWidget);

        // Push V3ProfilePage via settings gear to verify notification taps pop pushed routes.
        await tester.tap(find.byKey(V3Home.settingsButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3ProfilePage), findsOneWidget);

        // Notification -> V3BillsPage (commitments)
        fakeNotif.onNotificationTapped(
          const CoveNotificationPayload(
            homeId: 'home_123',
            module: NotificationModule.subscriptions,
            eventType: 'subscription_created',
            title: 'Bills',
            body: 'Home Broadband due',
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3BillsPage), findsOneWidget);

        // Notification -> the v3 To-do page (V3.8c)
        fakeNotif.onNotificationTapped(
          const CoveNotificationPayload(
            homeId: 'home_123',
            module: NotificationModule.lists,
            eventType: 'list_item_added',
            title: 'Groceries',
            body: 'Organic Almond Milk',
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3TodoPage), findsOneWidget);
        expect(find.byType(ListsScreen), findsNothing);

        // Notification -> the v3 Habits page (V3.7m; no habit id given)
        fakeNotif.onNotificationTapped(
          const CoveNotificationPayload(
            homeId: 'home_123',
            module: NotificationModule.habits,
            eventType: 'habit_checked_in',
            title: 'Habits',
            body: 'Morning Walk',
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3HabitsPage), findsOneWidget);
        expect(find.byType(HabitsScreen), findsNothing);

        // Notification -> ActivityScreen (pushed route), then pop via widget URI.
        fakeNotif.onNotificationTapped(
          const CoveNotificationPayload(
            homeId: 'home_123',
            module: NotificationModule.activity,
            eventType: 'generic',
            title: 'Activity',
            body: 'Recent update',
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(ActivityScreen), findsOneWidget);

        // Widget URI: cove://widget/arc -> the Time tab, the Day view (V3.17a)
        fakeBridge.clickController.add(Uri.parse('cove://widget/arc'));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(ActivityScreen), findsNothing);
        expect(find.byType(V3CalendarDayPage), findsOneWidget);

        // Widget URI: cove://widget/sheet?kind=routine -> V3RoutinesPage
        fakeBridge.clickController.add(
          Uri.parse('cove://widget/sheet?kind=routine'),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3RoutinesPage), findsOneWidget);
        expect(find.byType(RoutineScreen), findsNothing);

        // Widget URI: cove://widget/sheet?kind=event -> the Time tab
        fakeBridge.clickController.add(
          Uri.parse('cove://widget/sheet?kind=event'),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3RoutinesPage), findsNothing);
        expect(find.byType(V3CalendarDayPage), findsOneWidget);
        expect(find.byType(CalendarScreen), findsNothing);

        // Widget URI: cove://widget/slip?listId=list_1 -> the To-do page
        fakeBridge.clickController.add(
          Uri.parse('cove://widget/slip?listId=list_1'),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3TodoPage), findsOneWidget);
        expect(find.byType(ListsScreen), findsNothing);

        // V3.8b/c: back from To-do (a More page) returns to More, then Home.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(V3TodoPage), findsNothing);
        expect(find.byType(V3MorePage), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(V3Home), findsOneWidget);

        // Widget URI: cove://widget/ledger/commitments -> V3BillsPage
        fakeBridge.clickController.add(
          Uri.parse('cove://widget/ledger/commitments'),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3BillsPage), findsOneWidget);

        // Widget URI: cove://widget/ledger -> V3SpendsPage
        fakeBridge.clickController.add(Uri.parse('cove://widget/ledger'));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(V3SpendsPage), findsOneWidget);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('V3.7m: with the flag off, the same taps still open v2', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fakeNotif = _FakeNotificationService();
      final fakeBridge = _FakeWidgetBridge();
      addTearDown(fakeBridge.dispose);

      await withClock(Clock.fixed(_kFixedNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildShellOverrides(
              v3Enabled: false,
              notificationService: fakeNotif,
              widgetBridge: fakeBridge,
            ),
            child: const CoveApp(homeOverride: AppShell()),
          ),
        );
        await tester.pumpAndSettle();

        fakeNotif.onNotificationTapped(
          const CoveNotificationPayload(
            homeId: 'home_123',
            module: NotificationModule.habits,
            eventType: 'habit_checked_in',
            title: 'Habits',
            body: 'Morning Walk',
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(HabitsScreen), findsOneWidget);
        expect(find.byType(V3HabitsPage), findsNothing);

        fakeBridge.clickController.add(
          Uri.parse('cove://widget/sheet?kind=routine'),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(RoutineScreen), findsOneWidget);
        expect(find.byType(V3RoutinesPage), findsNothing);

        fakeBridge.clickController.add(Uri.parse('cove://widget/arc'));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.byType(CalendarScreen), findsOneWidget);
        expect(find.byType(V3CalendarDayPage), findsNothing);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
