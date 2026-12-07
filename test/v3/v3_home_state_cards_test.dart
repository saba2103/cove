import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_tokens.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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
  final bool muteSubscriptions;

  _StubAppDatabase({this.muteSubscriptions = false});

  @override
  Future<LocalNotificationPreference?> getNotificationPreferences({
    String id = 'default',
  }) async {
    if (!muteSubscriptions) return null;
    return LocalNotificationPreference(
      id: id,
      muteSubscriptions: true,
      muteLists: false,
      muteExpenses: false,
      muteHabits: false,
      muteCalendar: false,
      updatedAt: DateTime(2026, 1, 1),
    );
  }

  @override
  Future<void> close() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _RecordingNotificationSink implements LocalNotificationSink {
  final List<RenderedNotification> shown = <RenderedNotification>[];
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = <({RenderedNotification notification, DateTime scheduledAt})>[];
  final List<({int id, String? tag})> cancelled = <({int id, String? tag})>[];

  @override
  Future<void> show(RenderedNotification notification) async {
    shown.add(notification);
  }

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add((notification: notification, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelled.add((id: id, tag: tag));
  }

  @override
  Future<void> cancelAll() async {}
}

class _RecordingSubscriptionController extends Fake
    implements SubscriptionController {
  final List<String> renewedIds = <String>[];
  final List<Map<String, Object?>> updatedCalls = <Map<String, Object?>>[];
  final ValueNotifier<List<LocalSubscription>>? liveSubs;
  final void Function(List<LocalSubscription>)? onChanged;

  _RecordingSubscriptionController({this.liveSubs, this.onChanged});

  void _emitUpdated(List<LocalSubscription> next) {
    if (liveSubs != null) {
      liveSubs!.value = next;
    }
    onChanged?.call(next);
  }

  @override
  Future<String?> renewOrPaySubscription(
    String id, {
    required bool isPrivate,
    bool logExpense = false,
  }) async {
    renewedIds.add(id);
    if (liveSubs != null) {
      final next = liveSubs!.value.map((s) {
        if (s.id != id) return s;
        return s.copyWith(
          nextBillingDate: DateTime(
            s.nextBillingDate.year,
            s.nextBillingDate.month + 1,
            s.nextBillingDate.day,
          ),
          paidInstallments: s.totalInstallments != null
              ? Value<int?>((s.paidInstallments ?? 0) + 1)
              : Value<int?>(s.paidInstallments),
        );
      }).toList();
      _emitUpdated(next);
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
      'paidInstallments': paidInstallments,
    });
    if (liveSubs != null) {
      final next = liveSubs!.value.map((s) {
        if (s.id != id) return s;
        return s.copyWith(
          nextBillingDate: nextBillingDate,
          paidInstallments: Value<int?>(paidInstallments),
        );
      }).toList();
      _emitUpdated(next);
    }
  }
}

class _RecordingCommitmentsController extends Fake
    implements CommitmentsController {
  final List<String> markedIds = <String>[];
  int undoCount = 0;
  final ValueNotifier<List<LocalSubscription>> liveSubs;
  final void Function(List<LocalSubscription>) onChanged;

  _RecordingCommitmentsController({
    required this.liveSubs,
    required this.onChanged,
  });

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
    final snapshotBefore = List<LocalSubscription>.of(liveSubs.value);
    final next = liveSubs.value.map((s) {
      if (s.id != id) return s;
      return s.copyWith(
        nextBillingDate: DateTime(
          s.nextBillingDate.year,
          s.nextBillingDate.month + 1,
          s.nextBillingDate.day,
        ),
        paidInstallments: s.totalInstallments != null
            ? Value<int?>((s.paidInstallments ?? 0) + 1)
            : Value<int?>(s.paidInstallments),
      );
    }).toList();
    liveSubs.value = next;
    onChanged(next);
    return CommitmentMutationResult(
      subscriptionId: id,
      paymentId: 'pay_$id',
      dueOn: dueOn,
      onUndo: () async {
        undoCount++;
        liveSubs.value = snapshotBefore;
        onChanged(snapshotBefore);
      },
    );
  }
}

class _NoopExpenseController extends Fake implements ExpenseController {}

final _kTestHome = LocalHome(
  id: 'home_v3',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

LocalSubscription _makeCommitment({
  required String id,
  required String name,
  required double amount,
  required DateTime due,
  String billingCycle = 'monthly',
  bool isEmi = false,
  int? totalInstallments,
  int? paidInstallments,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_v3',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: billingCycle,
    nextBillingDate: due,
    category: isEmi ? 'EMI' : 'Utilities',
    isActive: true,
    isPrivate: false,
    totalInstallments: isEmi ? (totalInstallments ?? 60) : null,
    paidInstallments: isEmi ? (paidInstallments ?? 26) : null,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

List<Override> _buildHomeOverrides({
  required DateTime now,
  String viewerName = 'Priya',
  String partnerName = 'Rohan',
  bool hasPartner = true,
  double? monthlyBudget,
  List<LocalExpense> expenses = const <LocalExpense>[],
  List<LocalSubscription> subscriptions = const <LocalSubscription>[],
  Stream<List<LocalSubscription>>? subscriptionsStream,
  SubscriptionController? subController,
  CommitmentsController? commitmentsController,
  NotificationService? notificationService,
  bool isEditing = false,
}) {
  final db = _StubAppDatabase();
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kTestHome)),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    homeClockNowProvider.overrideWithValue(now),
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
        hasPartner
            ? PartnerProfileState(displayName: partnerName, userId: 'user_rohan')
            : const PartnerProfileState(),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _TestMonthlyBudgetNotifier(monthlyBudget),
    ),
    activeHomeExpensesProvider.overrideWith((ref) => Stream.value(expenses)),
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
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    if (subController != null)
      subscriptionControllerProvider.overrideWithValue(subController),
    if (commitmentsController != null)
      commitmentsControllerProvider.overrideWithValue(commitmentsController),
    if (notificationService != null)
      notificationServiceProvider.overrideWithValue(notificationService),
    v3HomeEditingProvider.overrideWith(() => _FixedEditingNotifier(isEditing)),
  ];
}

class _FixedEditingNotifier extends V3HomeEditingNotifier {
  final bool initial;
  _FixedEditingNotifier(this.initial);

  @override
  bool build() => initial;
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
    CurrencyNotifier.cachedInitialCurrency = 'INR';
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3.1f — Calm notification copy & 21:00 (9 PM) tonight scheduling', () {
    test('composeMissedPaymentTonightReminder produces calm Indian-grouped copy without overdue or long dashes', () {
      expect(kMissedPaymentTonightReminderHour, equals(21));
      expect(
        composeMissedPaymentTonightToastMessage(),
        equals('Cove reminds you at 9 PM'),
      );

      final single = composeMissedPaymentTonightReminder(
        name: 'Wedding loan',
        amount: 25201,
        currencySymbol: '₹',
        homeId: 'home_v3',
        subscriptionId: 'emi_wedding',
      );

      expect(single.title, equals('Wedding loan'));
      expect(
        single.body,
        equals('Did you pay Wedding loan? ₹25,201 is ready to mark paid.'),
      );
      expect(single.groupKey, equals(NotificationModule.subscriptions));
      expect(single.title.toLowerCase(), isNot(contains('overdue')));
      expect(single.body.toLowerCase(), isNot(contains('overdue')));
      expect(single.body.toLowerCase(), isNot(contains('missed')));
      expect(single.body.toLowerCase(), isNot(contains('late')));
      expect(single.title, isNot(contains('—')));
      expect(single.title, isNot(contains('–')));
      expect(single.body, isNot(contains('—')));
      expect(single.body, isNot(contains('–')));

      final multi = composeMissedPaymentTonightReminder(
        name: 'Car insurance',
        amount: 3600,
        currencySymbol: '₹',
        additionalCount: 2,
        homeId: 'home_v3',
        subscriptionId: 'bill_car',
      );
      expect(multi.title, equals('Car insurance · +2 more'));
      expect(
        multi.body,
        equals('Did you pay Car insurance? ₹3,600 and two more to sort tonight.'),
      );
      expect(multi.body.toLowerCase(), isNot(contains('overdue')));

      // Also verify composeNotification handles missed_payment_tonight_reminder.
      final viaEvent = composeNotification(
        const DecryptedEvent(
          id: 'emi_wedding',
          homeId: 'home_v3',
          eventType: 'missed_payment_tonight_reminder',
          actorId: 'partner_1',
          payload: <String, dynamic>{
            'name': 'Wedding loan',
            'amount': 25201,
          },
        ),
        NotificationContext(
          partnerName: 'Rohan',
          homeName: 'Our Cove',
          currencySymbol: '₹',
          today: DateTime(2026, 10, 26),
          viewerUserId: 'user_priya',
        ),
      );
      expect(viaEvent, isNotNull);
      expect(viaEvent!.title, equals(single.title));
      expect(viaEvent.body, equals(single.body));
    });

    test('scheduleMissedPaymentTonightReminder schedules at 21:00 (9 PM) today with calm non-red colour and respects mute', () async {
      final sink = _RecordingNotificationSink();
      final service = NotificationService(
        appDatabase: _StubAppDatabase(),
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(service.dispose);

      final morningNow = DateTime(2026, 10, 26, 9, 40);
      final rendered = await service.scheduleMissedPaymentTonightReminder(
        subscriptionId: 'emi_wedding',
        name: 'Wedding loan',
        amount: 25201,
        homeId: 'home_v3',
        now: morningNow,
      );

      expect(rendered, isNotNull);
      expect(sink.scheduled, hasLength(1));
      final entry = sink.scheduled.single;
      expect(
        entry.scheduledAt,
        equals(DateTime(2026, 10, 26, kMissedPaymentTonightReminderHour, 0)),
      );
      expect(entry.scheduledAt, equals(DateTime(2026, 10, 26, 21, 0)));
      expect(entry.notification.title, equals('Wedding loan'));
      expect(
        entry.notification.body,
        equals('Did you pay Wedding loan? ₹25,201 is ready to mark paid.'),
      );
      expect(entry.notification.module, equals(NotificationModule.subscriptions));
      // Calm sand accent — never red or burnt.
      expect(entry.notification.color, equals(CoveTokens.light.accentFill));
      expect(entry.notification.color, isNot(equals(V3Colors.burnt)));
      expect(entry.notification.color, isNot(equals(Colors.red)));

      // Muted subscriptions suppress the scheduled reminder.
      final mutedSink = _RecordingNotificationSink();
      final mutedService = NotificationService(
        appDatabase: _StubAppDatabase(muteSubscriptions: true),
        notificationSink: mutedSink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(mutedService.dispose);

      final mutedResult =
          await mutedService.scheduleMissedPaymentTonightReminder(
        subscriptionId: 'emi_wedding',
        name: 'Wedding loan',
        amount: 25201,
        homeId: 'home_v3',
        now: morningNow,
      );
      expect(mutedResult, isNull);
      expect(mutedSink.scheduled, isEmpty);
    });
  });

  group('V3.1f — Missed-payment card on Home (486:11689)', () {
    final missedNow = DateTime(2026, 10, 26, 9, 40); // Mon 26 Oct 2026

    testWidgets('pins above V3HomeGrid when V3.1b rule 1 applies, marks paid with Undo, and schedules 21:00 (9 PM) reminder tonight', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final semanticsHandle = tester.ensureSemantics();
      try {
        final slippedEmi = _makeCommitment(
          id: 'emi_wedding',
          name: 'Wedding loan',
          amount: 25201,
          due: DateTime(2026, 10, 25), // Sun 25 Oct
          isEmi: true,
        );
        final paidOctBill = _makeCommitment(
          id: 'bill_rent',
          name: 'House rent',
          amount: 146000,
          due: DateTime(2026, 11, 2),
        );

        final initialSubs = <LocalSubscription>[slippedEmi, paidOctBill];
        final liveSubs = ValueNotifier<List<LocalSubscription>>(initialSubs);
        addTearDown(liveSubs.dispose);
        final subsStream =
            StreamController<List<LocalSubscription>>.broadcast();
        addTearDown(subsStream.close);

        final subCtrl = _RecordingSubscriptionController(
          liveSubs: liveSubs,
          onChanged: subsStream.add,
        );
        final commitCtrl = _RecordingCommitmentsController(
          liveSubs: liveSubs,
          onChanged: subsStream.add,
        );
        final sink = _RecordingNotificationSink();
        final notifService = NotificationService(
          appDatabase: _StubAppDatabase(),
          notificationSink: sink,
          getCurrencySymbol: () => '₹',
        );
        addTearDown(notifService.dispose);

        await withClock(Clock.fixed(missedNow), () async {
          await tester.pumpWidget(
            _wrapMaterial(
              const V3Home(),
              overrides: _buildHomeOverrides(
                now: missedNow,
                monthlyBudget: 50000,
                subscriptionsStream: subsStream.stream,
                subController: subCtrl,
                commitmentsController: commitCtrl,
                notificationService: notifService,
              ),
            ),
          );
          subsStream.add(initialSubs);
          await tester.pumpAndSettle();

          // Rule 1 headline + pinned missed-payment card above the widget grid.
          expect(find.text('One EMI slipped by.'), findsOneWidget);
          expect(find.text('Sort it today.'), findsOneWidget);
          expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
          expect(find.byKey(V3MissedStack.chevronKey), findsOneWidget);
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              'Due Sun 25 Oct. Pay it today, then mark it paid.',
              findRichText: true,
            ),
            findsOneWidget,
          );

          final cardRect =
              tester.getRect(find.byKey(V3MissedStack.topCardKey));
          final spentRect = tester.getRect(
            find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
          );
          expect(cardRect.bottom, lessThan(spentRect.top));

          // Accessible >= 48x48dp tap targets on both buttons.
          final markBtn = find.byKey(V3MissedStack.primaryButtonKey);
          final remindBtn =
              find.byKey(V3MissedStack.secondaryButtonKey);
          expect(tester.getSize(markBtn).height, greaterThanOrEqualTo(48.0));
          expect(tester.getSize(remindBtn).height, greaterThanOrEqualTo(48.0));

          // 1. Tap "Remind me tonight" -> schedules 21:00 (9 PM) today + shows toast.
          await tester.tap(remindBtn);
          await tester.pumpAndSettle();

          expect(sink.scheduled, hasLength(1));
          expect(
            sink.scheduled.single.scheduledAt,
            equals(DateTime(2026, 10, 26, 21, 0)),
          );
          expect(find.text('Cove reminds you at 9 PM'), findsOneWidget);

          // 2. Tap "Mark it paid" -> opens V3DidYouPaySheet, writes via CommitmentsController + Undo, unpinning card.
          await tester.tap(markBtn);
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(commitCtrl.markedIds, equals(<String>['emi_wedding']));
          expect(subCtrl.renewedIds, isEmpty);
          expect(find.byKey(V3MissedStack.topCardKey), findsNothing);
          expect(find.textContaining('Saved.'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);

          // 3. Tap Undo -> restores commitment and re-pins the missed-payment card!
          await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
          await tester.pumpAndSettle();

          expect(commitCtrl.undoCount, equals(1));
          expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
        });
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('stacks several slipped payments (V3.12k), and hides the card in Edit mode', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final newerEmi = _makeCommitment(
        id: 'emi_wedding',
        name: 'Wedding loan',
        amount: 25201,
        due: DateTime(2026, 10, 25),
        isEmi: true,
      );
      final oldestBill = _makeCommitment(
        id: 'bill_car',
        name: 'Car insurance',
        amount: 3600,
        due: DateTime(2026, 10, 20), // Tue 20 Oct (oldest)
      );
      final middleBill = _makeCommitment(
        id: 'bill_wifi',
        name: 'Fibre broadband',
        amount: 1199,
        due: DateTime(2026, 10, 23),
      );

      await withClock(Clock.fixed(missedNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            overrides: _buildHomeOverrides(
              now: missedNow,
              monthlyBudget: 50000,
              subscriptions: <LocalSubscription>[
                newerEmi,
                oldestBill,
                middleBill,
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // V3.12k: a stack, EMIs first; the others peek out under it.
        expect(find.text('Three payments slipped by.'), findsOneWidget);
        expect(find.text('Sort them today.'), findsOneWidget);
        expect(
          find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
          findsOneWidget,
        );
        expect(find.byKey(V3MissedStack.peek1Key), findsOneWidget);
        expect(find.byKey(V3MissedStack.peek2Key), findsOneWidget);
        await tester.tap(find.byKey(V3MissedStack.peekHitKey));
        await tester.pumpAndSettle();
        expect(
          find.text('Missed ₹3,600 for Car insurance', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Due Tue 20 Oct. Pay it, then mark it paid.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Edit mode hides the state card.
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(isEditingOverride: true),
            overrides: _buildHomeOverrides(
              now: missedNow,
              monthlyBudget: 50000,
              subscriptions: <LocalSubscription>[
                newerEmi,
                oldestBill,
                middleBill,
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3MissedStack.topCardKey), findsNothing);
      });
    });
  });

  group('V3.1f — Bills all-paid & nothing-due, Spent day-one, Reserved slots & Day one Home', () {
    testWidgets('Bills renders all-paid celebration vs nothing-due mist card vs empty Day-one card', (tester) async {
      final octNow = DateTime(2026, 10, 26, 12, 0);

      // 1. Monthly bill already paid for October (due 2 Nov) -> allPaid.
      final allPaidData = computeV3HomeBillsFromV17(
        subscriptions: <LocalSubscription>[
          _makeCommitment(
            id: 'b_rent',
            name: 'House rent',
            amount: 146000,
            due: DateTime(2026, 11, 2),
            billingCycle: 'monthly',
          ),
        ],
        now: octNow,
      );
      expect(allPaidData.state, equals(V3BillsState.allPaid));

      await tester.pumpWidget(
        _wrapMaterial(
          SizedBox(width: 170.5, child: V3BillsWidget(data: allPaidData)),
          overrides: _buildHomeOverrides(now: octNow),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All paid!'), findsOneWidget);
      expect(
        find.text('₹1.46L paid for October', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Nothing due till 2 Nov', findRichText: true),
        findsOneWidget,
      );

      // 2. Annual bill due in March next year (nothing due or paid in October) -> nothingDue.
      final nothingDueData = computeV3HomeBillsFromV17(
        subscriptions: <LocalSubscription>[
          _makeCommitment(
            id: 'b_annual',
            name: 'Term insurance',
            amount: 18000,
            due: DateTime(2027, 3, 15),
            billingCycle: 'yearly',
          ),
        ],
        now: octNow,
      );
      expect(nothingDueData.state, equals(V3BillsState.nothingDue));

      await tester.pumpWidget(
        _wrapMaterial(
          SizedBox(width: 170.5, child: V3BillsWidget(data: nothingDueData)),
          overrides: _buildHomeOverrides(now: octNow),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BILLS'), findsOneWidget);
      expect(find.text('Nothing due in October'), findsOneWidget);
      expect(find.text('₹0', findRichText: true), findsOneWidget);
      expect(
        find.text('Nothing due till 15 Mar', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('All paid!'), findsNothing);
    });

    testWidgets('V3.3h: 1st of the month renders Month-end report card when October had activity and hides payday Give-it-a-job while goals stub is empty', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final paydayNow = DateTime(2026, 11, 1, 10, 20); // Sun 1 Nov 2026
      await withClock(Clock.fixed(paydayNow), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            overrides: _buildHomeOverrides(
              now: paydayNow,
              monthlyBudget: 50000,
              expenses: <LocalExpense>[
                LocalExpense(
                  id: 'oct_exp_1',
                  homeId: 'home_1',
                  title: 'Groceries',
                  amount: 12400,
                  currency: 'INR',
                  paidBy: 'user_saba',
                  splitRatio: 0.5,
                  isTransfer: false,
                  expenseDate: DateTime(2026, 10, 18),
                  createdAt: DateTime(2026, 10, 18),
                ),
              ],
              subscriptions: <LocalSubscription>[
                _makeCommitment(
                  id: 'b_rent',
                  name: 'Rent',
                  amount: 146000,
                  due: DateTime(2026, 11, 2),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Payday headline renders on the 1st.
        expect(find.text('Payday! A fresh month.'), findsOneWidget);
        expect(find.text('Plan it together today.'), findsOneWidget);

        // Phase-3 report card is enabled and visible; payday card stays absent while goals are empty.
        expect(V3HomeStateCardSlot.isMonthReportReadyEnabled, isTrue);
        expect(V3HomeStateCardSlot.isPaydayGiveItAJobEnabled, isTrue);
        expect(
          find.byKey(V3HomeStateCardSlot.monthReportReadySlotKey),
          findsOneWidget,
        );
        expect(find.text('October report is ready'), findsOneWidget);
        expect(find.text('Open the report'), findsOneWidget);
        expect(
          find.byKey(V3HomeStateCardSlot.paydayGiveItAJobSlotKey),
          findsNothing,
        );
        expect(find.textContaining('has no plan yet'), findsNothing);
      });
    });

    testWidgets('Day one Home renders day-one headline, START HERE steps as lines, privacy footnote, and the home illustration', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Even on the 1st of the month, Day one outranks Payday and shows Day-one onboarding.
      final dayOneOnFirst = DateTime(2026, 11, 1, 9, 12);
      await withClock(Clock.fixed(dayOneOnFirst), () async {
        await tester.pumpWidget(
          _wrapMaterial(
            const V3Home(),
            overrides: _buildHomeOverrides(
              now: dayOneOnFirst,
              viewerName: 'Priya',
              hasPartner: false,
              monthlyBudget: null,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PRIYA'), findsOneWidget);
        expect(find.text('Welcome home, Priya.'), findsOneWidget);
        expect(find.text('Let’s set up money first.'), findsOneWidget);
        // V3.12h: no partner yet, so the invite line makes four steps.
        expect(find.text('Four steps, in any order.'), findsOneWidget);
        expect(find.text('START HERE'), findsOneWidget);
        expect(find.text('Add your income'), findsOneWidget);
        expect(find.text('Set a monthly budget'), findsOneWidget);
        expect(find.text('Invite your partner'), findsOneWidget);
        expect(find.text('Add your first plan'), findsOneWidget);
        expect(
          find.text(
            'You add everything yourself. Cove never reads your bank, SMS or email.',
          ),
          findsOneWidget,
        );

        // No widget grid, no state cards.
        expect(find.byKey(V3SpentWidget.cardKey), findsNothing);
        expect(find.byKey(V3MissedStack.topCardKey), findsNothing);
        // V3.9b: the Day one picture is the home illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.home),
          findsOneWidget,
        );
        expect(find.byType(V3PrimaryIcon), findsNothing);
      });
    });
  });
}
