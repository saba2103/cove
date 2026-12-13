// V3.21l: 393-wide renders of the Phase 21 NO-FRAME states that no golden
// shows (the Day sheet with nothing from you, Mood on a past day, "your
// partner" with no name, the partner's birthday on the Calendar and Home,
// the web /join page for a code, How private's paper files line). Each state
// is reached as its widget test reaches it, over the same fakes. Never the
// live project.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_21l_unframed_render.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/home/widgets/big_days_widget.dart';
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_invite_link_screens.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../helpers/phase18_two_phones.dart';
import '../v3/joining_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/time_page_harness.dart';

const _out = '../../build/compare/V3.21l/unframed';
const _phone = Size(393, 852);

// ---------------------------------------------------------------------------
// Pumping and capture.

Future<void> _settle(WidgetTester t, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f, warnIfMissed: false);
  await _settle(t);
}

/// [theme] as the state's widget test draws it.
Future<void> _pump(
  WidgetTester t,
  List<Override> overrides,
  Widget page, {
  Size size = _phone,
  ThemeData? theme,
}) async {
  await loadV3GoldenAssets(t);
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _settle(t);
}

Future<void> _shot(WidgetTester t, String name) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.393.png'));
}

void _render(String name, Future<void> Function(WidgetTester t) body, {DateTime? now}) {
  testWidgets(name, (t) async {
    Future<void> run() async {
      await body(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }

    if (now == null) return run();
    await withClock(Clock.fixed(now), run);
  });
}

// ---------------------------------------------------------------------------
// 1. The Day sheet (as `test/v3/v3_21c_spend_sheets_pick_test.dart`).

const _saba = V3SpendFixture.viewerUserId;
const _ancy = V3SpendFixture.partnerUserId;

LocalExpense _spend(
  String id,
  double amount, {
  required String paidBy,
  double split = 0.5,
  int day = 20,
  String title = 'Dinner',
}) {
  final dt = DateTime(2026, 10, day, 20);
  return LocalExpense(
    id: id,
    homeId: V3SpendFixture.homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: paidBy,
    splitRatio: split,
    expenseDate: dt,
    category: 'Eating out',
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: dt,
  );
}

V3SpendFixture _small() {
  final f = V3SpendFixtures.today();
  return V3SpendFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: f.authUser,
    viewerProfile: f.viewerProfile,
    partnerProfile: f.partnerProfile,
    hasPartner: f.hasPartner,
    viewerAvatar: f.viewerAvatar,
    partnerAvatar: f.partnerAvatar,
    budgetRows: f.budgetRows,
    expenses: [
      _spend('mine', 300, paidBy: _saba, split: 0, title: 'Auto'),
      _spend('hers', 700, paidBy: _ancy, split: 0, title: 'Haircut'),
      _spend('both', 1000, paidBy: _ancy, title: 'Dinner'),
      _spend('only_hers', 450, paidBy: _ancy, split: 0, day: 18, title: 'Books'),
    ],
    subscriptions: f.subscriptions,
  );
}

// ---------------------------------------------------------------------------
// 2-3. Mood on a past day (as `test/v3/v3_21e_mood_past_day_test.dart`).

final DateTime _moodNow = DateTime(2026, 12, 10, 20, 30);
final Uint8List _photo = p18Jpeg(3000, 1);

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => p18Home;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncData<CoveUser?>(CoveUser(id: p18Saba, email: 'saba@cove.app'));
}

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: p18Saba,
  partnerUserId: p18Ancy,
);

class _Sink implements LocalNotificationSink {
  @override
  Future<void> show(RenderedNotification notification) async {}
  @override
  Future<void> schedule(RenderedNotification notification, {required DateTime scheduledAt}) async {}
  @override
  Future<void> cancel({required int id, String? tag}) async {}
  @override
  Future<void> cancelAll() async {}
}

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => _photo;
  @override
  Future<bool> startRecording(String path) async => true;
  @override
  Future<void> stopRecording() async {}
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Future<Duration?> lengthOf(String path) async => const Duration(seconds: 3);
  @override
  Stream<void> get playbackDone => const Stream.empty();
}

/// Saba's phone with a private mood on 9 Dec; the home was made 1 Nov.
Future<List<Override>> _moodPhone(WidgetTester t) async {
  late List<Override> overrides;
  await t.runAsync(() async {
    final bucket = P18Bucket();
    final saba = await p18Phone(p18Saba, bucket);
    final scratch = await Directory.systemTemp.createTemp('cove_v321l_');
    addTearDown(() async {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    });
    await saba.db.into(saba.db.localMoodEntries).insert(
          LocalMoodEntry(
            id: moodEntryId(p18Saba, '2026-12-09'),
            homeId: p18Home,
            memberId: p18Saba,
            date: '2026-12-09',
            level: 3,
            fine: 50,
            feelingsJson: '[]',
            isShared: false,
            createdAt: DateTime.utc(2026, 12, 9, 20),
            updatedAt: DateTime.utc(2026, 12, 9, 20),
          ),
        );
    overrides = [
      appDatabaseProvider.overrideWithValue(saba.db),
      activeHomeIdProvider.overrideWith(_FixedHomeId.new),
      authProvider.overrideWith(_FixedAuth.new),
      v3HomeHeaderProvider.overrideWithValue(_header),
      homeClockNowProvider.overrideWithValue(_moodNow),
      v3MoreShowUnshippedProvider.overrideWithValue(true),
      v3MoodWriterProvider.overrideWithValue(saba.writer),
      v3MoodFileUploadsProvider.overrideWithValue(saba.moodUploads),
      v3MoodFileVaultProvider.overrideWithValue(
        MoodFileVault(keyStore: saba.keys, root: () async => saba.root, scratch: () async => scratch),
      ),
      v3MoodFilesRootProvider.overrideWithValue(() async => saba.root),
      v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
      v3MoodMediaProvider.overrideWithValue(_Media()),
      homeKeyStoreProvider.overrideWithValue(saba.keys),
      activeHomeProvider.overrideWith(
        (ref) => Stream.value(
          LocalHome(
            id: p18Home,
            name: 'Home',
            createdBy: p18Saba,
            createdAt: DateTime(2026, 11, 1, 9),
            currency: 'INR',
          ),
        ),
      ),
      notificationServiceProvider.overrideWithValue(
        NotificationService(appDatabase: saba.db, notificationSink: _Sink()),
      ),
    ];
  });
  return overrides;
}

Future<void> _pickMoodDay(WidgetTester t, DateTime day) async {
  await _tap(t, find.byKey(V3MoodPage.pickDayKey));
  await _tap(t, find.byKey(V3IncomeDatePickerSheet.dayCellKey(day)));
  await _tap(t, find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
}

// ---------------------------------------------------------------------------
// 5. Who pays with a partner who has no name (the bill sheet, as
// `test/v3/v3_15c_who_pays_test.dart`, with V3.21g's no-name partner).

V3CommitmentFixture _noNamePartner(V3CommitmentFixture f) => V3CommitmentFixture(
      scenario: f.scenario,
      now: f.now,
      activeMonth: f.activeMonth,
      home: f.home,
      authUser: f.authUser,
      viewerProfile: f.viewerProfile,
      partnerProfile: const PartnerProfileState(userId: V3CommitmentFixture.partnerUserId),
      hasPartner: true,
      viewerAvatar: f.viewerAvatar,
      budgetRows: f.budgetRows,
      expenses: f.expenses,
      subscriptions: f.subscriptions,
      payments: f.payments,
      incomes: f.incomes,
      incomeAmounts: f.incomeAmounts,
      incomeReceipts: f.incomeReceipts,
    );

// ---------------------------------------------------------------------------
// 6-7. The partner's birthday (as `test/v3/v3_21i_birthday_reminder_test.dart`):
// Ancy's birthday on Thu 22 Oct, in the fixture week.

LocalCalendarEvent get _birthday => partnerBirthdayPlan(
      homeId: 'home_21l',
      partnerId: V3TimeFixture.ancyId,
      name: 'Ancy',
      birthday: DateTime(2000, 10, 22),
    );

// ---------------------------------------------------------------------------

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    JoinTryLimit.instance.resetForTest();
  });

  _render('1. Day sheet, nothing from you', (t) async {
    await _pump(
      t,
      [
        ..._small().providerOverrides(),
        v3SpendsWhoPickProvider.overrideWith(() => V3SpendsWhoPickNotifier(initial: V3SpendsWhoPick.viewer)),
      ],
      const V3SpendsPage(initialTab: V3SpendsTab.daily),
    );
    await _tap(t, find.byKey(V3SpendsDailyTab.dayCellKey(18)));
    expect(find.text('Nothing from you this day.'), findsOneWidget);
    await _shot(t, 'day_sheet_nothing_from_you');
  });

  _render('2. Mood add, a past day', (t) async {
    await _pump(t, await _moodPhone(t), const V3MoodPage(hasBottomNav: false), theme: CoveTheme.lightTheme);
    await _pickMoodDay(t, DateTime(2026, 12, 8));
    expect(find.text('How was Tue 8 Dec?'), findsOneWidget);
    await _shot(t, 'mood_add_past_day');
  });

  _render("3. Mood, a past day's edit", (t) async {
    await _pump(t, await _moodPhone(t), const V3MoodPage(hasBottomNav: false), theme: CoveTheme.lightTheme);
    await _pickMoodDay(t, DateTime(2026, 12, 9));
    expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
    await _tap(t, find.byKey(V3MoodDaySheet.editKey));
    final delete = find.text('Delete this day’s mood');
    expect(delete, findsOneWidget);
    await t.ensureVisible(delete);
    await _shot(t, 'mood_day_sheet_past_edit');
  });

  _render('4. Profile, a partner with no name', (t) async {
    await _pump(
      t,
      profileOverrides(partner: null, hasPartner: true),
      const V3ProfilePage(),
      size: const Size(393, 1400),
      theme: CoveTheme.lightTheme,
    );
    expect(find.text('You and your partner'), findsOneWidget);
    await _shot(t, 'profile_partner_no_name');
  });

  _render('5. Who pays, Your partner', (t) async {
    final fixture = _noNamePartner(V3CommitmentFixtures.today());
    await _pump(
      t,
      fixture.providerOverrides(),
      const Scaffold(
        body: V3BillSheet(
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500',
            category: 'Home',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            remindDaysBefore: 2,
          ),
        ),
      ),
    );
    await _tap(t, find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.ancy)));
    expect(find.text('Your partner'), findsWidgets);
    expect(find.text('It’s on your partner. You see it too.'), findsOneWidget);
    await t.ensureVisible(find.byKey(V3WhoPaysKeys.line));
    await t.pumpAndSettle();
    await _shot(t, 'who_pays_your_partner');
  });

  _render('6. Calendar week, the partner birthday', (t) async {
    SharedPreferences.setMockInitialValues(calendarPrefs());
    final s = V3TimeFixture.today().toSources();
    await _pump(
      t,
      calendarDayOverrides(sources: AsyncValue.data(timeSourcesWith(plans: [...s.plans, _birthday]))),
      const V3CalendarWeekPage(hasBottomNav: false),
    );
    final row = find.text("Ancy's birthday");
    expect(row, findsWidgets);
    await Scrollable.ensureVisible(t.element(row.first), alignment: 0.2);
    await t.pumpAndSettle();
    await _shot(t, 'calendar_partner_birthday');
  }, now: V3TimeFixture.now);

  _render("7. Home's Big days, the partner birthday", (t) async {
    final s = V3TimeFixture.today().toSources();
    final data = homeNextBigDay(
      sources: timeSourcesWith(plans: [...s.plans, _birthday]),
      today: V3TimeFixture.now,
      zone: CoveTimeZone.device,
    )!;
    expect(data.title, "Ancy's birthday");
    await _pump(
      t,
      const [],
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 171, height: 168, child: V3BigDaysWidget(data: data, onTap: () {})),
          ),
        ),
      ),
    );
    await _shot(t, 'home_big_day_partner_birthday');
  }, now: V3TimeFixture.now);

  _render('8. Web /join with a code', (t) async {
    await _pump(
      t,
      joiningOverrides(JoinScript()),
      V3InviteLandingPage(code: kJoinCode, onUseHere: () {}),
    );
    expect(find.text('Open in Cove'), findsOneWidget);
    await _shot(t, 'web_join_landing_code');
  });

  _render('9. How private, paper files', (t) async {
    await _pump(t, profileOverrides(), const V3HowPrivatePage(), size: const Size(393, 1400));
    final line = find.text(V3PrivacyCopy.neverPaperFiles);
    expect(line, findsOneWidget);
    await t.ensureVisible(line);
    await t.pumpAndSettle();
    await _shot(t, 'how_private_paper_files');
  });
}
