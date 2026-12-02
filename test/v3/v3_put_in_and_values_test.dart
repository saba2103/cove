import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

// ── Fakes ──────────────────────────────────────────────────────────────────

class _RecordingRepo extends Fake implements SavingsRepository {
  final List<({String sub, String dueOn, num? amount, SavingPutInBy? by})>
      putIns = [];
  final List<({String sub, String dueOn})> skips = [];
  final List<({String id, bool now, String? reachedOn, num? amount})> closes =
      [];
  final List<({String asOn, List<TypedKindValueInput> items})> typed = [];
  int undos = 0;

  SavingMutationResult _result(String id) =>
      SavingMutationResult(id: id, onUndo: () async => undos++);

  @override
  Future<SavingMutationResult> recordSipInstalmentPutIn({
    required String subscriptionId,
    required String dueOn,
    String? paidOn,
    num? amount,
    SavingPutInBy? putInBy,
    CommitmentPaymentSource paymentSource = CommitmentPaymentSource.exact,
    String? note,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    putIns.add((sub: subscriptionId, dueOn: dueOn, amount: amount, by: putInBy));
    return _result('put_in');
  }

  @override
  Future<SavingMutationResult> recordSipInstalmentSkipped({
    required String subscriptionId,
    required String dueOn,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    skips.add((sub: subscriptionId, dueOn: dueOn));
    return _result('skip');
  }

  @override
  Future<SavingMutationResult> closeGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? reachedOn,
    String? usedOn,
    DateTime? closedAt,
    bool closeGoalNow = true,
    num? reachedPutInAmount,
    DateTime? nowOverride,
  }) async {
    closes.add((
      id: id,
      now: closeGoalNow,
      reachedOn: reachedOn,
      amount: reachedPutInAmount,
    ));
    return _result('reached');
  }

  @override
  Future<SavingTypedValuesResult> recordTypedValues({
    String? homeId,
    String? actorId,
    required String asOn,
    required List<TypedKindValueInput> items,
    DateTime? nowOverride,
  }) async {
    typed.add((asOn: asOn, items: items));
    return SavingTypedValuesResult(
      valueIds: const ['v1'],
      asOn: asOn,
      onUndo: () async => undos++,
    );
  }
}

class _RecordingSink implements LocalNotificationSink {
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = [];
  final List<({int id, String? tag})> cancelled = [];

  @override
  Future<void> show(RenderedNotification notification) async {}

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

// ── Fixtures ───────────────────────────────────────────────────────────────

V3SavingsFixture _copy(
  V3SavingsFixture b, {
  List<LocalSavingPlan>? plans,
  List<LocalSubscription>? subscriptions,
  List<LocalCommitmentPayment>? payments,
  List<LocalSavingEntry>? entries,
  List<LocalSavingGoal>? goals,
}) =>
    V3SavingsFixture(
      scenario: b.scenario,
      accountBase: b.accountBase,
      kindRows: b.kindRows,
      goals: goals ?? b.goals,
      plans: plans ?? b.plans,
      entries: entries ?? b.entries,
      values: b.values,
      subscriptions: subscriptions ?? b.subscriptions,
      payments: payments ?? b.payments,
      localGoalPhotoPaths: b.localGoalPhotoPaths,
    );

/// The missed-payment household with the gift SIP turned to auto-debit.
V3SavingsFixture _giftAutoDebit() {
  final b = V3SavingsFixtures.missedPayment();
  return _copy(
    b,
    plans: [
      for (final p in b.plans)
        p.subscriptionId == V3SavingsFixture.giftSipId
            ? p.copyWith(howItGoesIn: SavingHowItGoesIn.auto.wireValue)
            : p,
    ],
    payments: b.payments
        .where((p) =>
            !(p.subscriptionId == V3SavingsFixture.giftSipId &&
                p.dueOn == '2026-10-25'))
        .toList(),
  );
}

LocalCommitmentPayment _giftPayment(
  String dueOn, {
  bool skipped = false,
  double amount = 4000,
}) =>
    LocalCommitmentPayment(
      id: 'cp_gift_$dueOn',
      subscriptionId: V3SavingsFixture.giftSipId,
      dueOn: dueOn,
      state: (skipped
              ? CommitmentPaymentState.skipped
              : CommitmentPaymentState.paid)
          .wireValue,
      paidOn: skipped ? null : dueOn,
      amount: skipped ? null : amount,
      source: CommitmentPaymentSource.exact.wireValue,
      markedBy: V3SavingsFixture.viewerUserId,
      markedAt: DateTime.utc(2026, 11, 1),
    );

List<V3ComingUpSipItem> _missed(V3SavingsFixture f, DateTime now) =>
    computeMissedSavingItems(
      sips: f.resolvedSips,
      payments: f.payments,
      entries: f.entries,
      goals: f.goals,
      now: now,
    );

V3GoalMaths _giftMaths(V3SavingsFixture f, DateTime now) => computeGoalMaths(
      goal: f.goals.firstWhere((g) => g.id == V3SavingsFixture.giftGoalId),
      entries: f.entries,
      sips: f.resolvedSips,
      payments: f.payments,
      now: now,
    );

/// The gift SIP's October instalment, due today (25 Oct), from the Today
/// household (Figma `486:25433`).
V3ComingUpSipItem _giftDueToday(V3SavingsFixture f, DateTime now) {
  final sip =
      f.resolvedSips.firstWhere((s) => s.subscriptionId == V3SavingsFixture.giftSipId);
  return buildSavingSipItemForMonth(
    sip: sip,
    month: '2026-10',
    todayKey: formatSavingDateKey(now),
    thisMonth: '2026-10',
    nextMonth: '2026-11',
    paymentByKey: {for (final p in f.payments) '${p.subscriptionId}|${p.dueOn}': p},
    sipEntryByKey: {
      for (final e in f.entries)
        if (e.subscriptionRef != null && e.dueOn != null)
          '${e.subscriptionRef}|${e.dueOn}': e,
    },
    goalNameById: {for (final g in f.goals) g.id: g.name},
  )!;
}

final DateTime _oct25 = DateTime(2026, 10, 25, 10);

Widget _sheetHost(Widget sheet) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: sheet,
              ),
            ),
          ),
        ],
      ),
    );

/// Overrides the clock for widgets under the sheet without disturbing the
/// fixture's own providers (which keep the fixture's date).
Widget _at(DateTime now, Widget child) => ProviderScope(
      overrides: [homeClockNowProvider.overrideWithValue(now)],
      child: child,
    );

Future<void> _pumpSheet(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget sheet, {
  List<Override> extra = const [],
  DateTime? now,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 900)
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...f.providerOverrides(), ...extra],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: V3ToastHost(
          child: now == null ? _sheetHost(sheet) : _at(now, _sheetHost(sheet)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('V3.6f maths', () {
    test('the missed card: a by-you SIP past its date with nothing recorded',
        () {
      final f = V3SavingsFixtures.missedPayment();
      final missed = _missed(f, f.now);
      expect(missed, hasLength(1));
      expect(missed.single.sip.subscriptionId, V3SavingsFixture.giftSipId);
      expect(missed.single.dueOn, '2026-10-25');
      expect(savingItemTargetName(missed.single), 'Amma & Appa’s gift');
    });

    test('auto-debit SIPs never produce the card', () {
      final f = _giftAutoDebit();
      expect(_missed(f, f.now), isEmpty);
      expect(_missed(f, DateTime(2026, 12, 2)), isEmpty);
    });

    test('nothing is missed before the due date or once skipped', () {
      final today = V3SavingsFixtures.today();
      expect(_missed(today, today.now), isEmpty);
      final m = V3SavingsFixtures.missedPayment();
      final skipped = _copy(
        m,
        payments: [...m.payments, _giftPayment('2026-10-25', skipped: true)],
      );
      expect(_missed(skipped, skipped.now), isEmpty);
    });

    test('two months missed in a row: oldest first, "2 behind" and the catch-up amount',
        () {
      final f = V3SavingsFixtures.missedPayment();
      final now = DateTime(2026, 11, 26, 10);
      final missed = _missed(f, now);
      expect(missed.map((i) => i.dueOn), ['2026-10-25', '2026-11-25']);
      final maths = _giftMaths(f, now);
      expect(maths.behindLabel, '2 behind');
      expect(maths.catchUp, isNotNull);
      // December's ₹4,000 plus the two missed ₹4,000s.
      expect(maths.catchUp!.amount, 12000);
    });

    test('the catch-up case: October skipped, ₹8,000 put in for November', () {
      final m = V3SavingsFixtures.missedPayment();
      final novEntry = m.entries
          .firstWhere((e) => e.subscriptionRef == V3SavingsFixture.giftSipId)
          .copyWith(
            id: 'se_gift_nov',
            amount: 8000,
            onDate: '2026-11-25',
            dueOn: const Value('2026-11-25'),
          );
      final f = _copy(
        m,
        payments: [
          ...m.payments,
          _giftPayment('2026-10-25', skipped: true),
          _giftPayment('2026-11-25', amount: 8000),
        ],
        entries: [...m.entries, novEntry],
      );
      final now = DateTime(2026, 11, 26, 10);
      expect(_missed(f, now), isEmpty);
      final maths = _giftMaths(f, now);
      expect(maths.behindLabel, isNull);
      expect(maths.putInPaise, savingAmountInPaise(27500 + 8000));
    });

    test('the sheet lines: due today keeps Jan 2027; skipping moves to Feb 2027',
        () {
      final f = V3SavingsFixtures.today();
      final item = _giftDueToday(f, _oct25);
      final data = computeDidYouPutItInData(
        item: item,
        now: _oct25,
        goal: _giftMaths(f, _oct25),
      );
      expect(data.formattedAmount, '₹4,000');
      expect(data.subtitle, 'Amma & Appa’s gift · due today, Sun 25 Oct');
      expect(data.slots, hasLength(6));
      expect(data.slots.last.state, V3PutInMonthState.target);
      expect(data.soFarLine, '5 of 5 so far. Done by Jan 2027 if you keep going.');
      expect(data.soFarAllIn, isTrue);
      expect(
        data.helperLine,
        'Not yet reminds you tomorrow. Skipping moves the goal to Feb 2027.',
      );
      expect(
        formatSkipToastMessage(
          monthKey: item.monthKey,
          skipFinishMonthKey: data.skipFinishMonthKey,
        ),
        'Skipped October. Goal moves to Feb 2027',
      );
      expect(
        formatPutInToastMessage(amount: 4000, targetName: 'Amma & Appa’s gift'),
        '₹4,000 counted toward Amma & Appa’s gift',
      );
    });

    test('a missed instalment: skipping keeps the shown finish, keep going pulls it back',
        () {
      final f = V3SavingsFixtures.missedPayment();
      final item = _missed(f, f.now).single;
      final maths = _giftMaths(f, f.now);
      final data = computeDidYouPutItInData(item: item, now: f.now, goal: maths);
      expect(data.subtitle, startsWith('Amma & Appa’s gift · was due '));
      expect(data.skipFinishMonthKey, maths.doneByMonthKey);
    });

    test('Update values rows: typed kinds with money only; rate kinds flagged',
        () {
      final f = V3SavingsFixtures.today();
      final c = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(c.dispose);
      final r = computeUpdateValuesRows(c.read(v3PortfolioSummaryProvider));
      expect(r.rows.map((x) => x.kindKey), contains('mutual_funds'));
      final mf = r.rows.firstWhere((x) => x.kindKey == 'mutual_funds');
      expect(mf.worthNowPaise, savingAmountInPaise(242500));
      expect(mf.subtitle(typed: true), endsWith('was ₹2,42,500'));
      expect(
        formatUpdateValuesToastMessage(
          deltaPaise: savingAmountInPaise(8500),
          previousAsOnDateKey: '2026-10-01',
        ),
        'Savings up ₹8,500 since 1 Oct',
      );
    });
  });

  group('V3.6f Did you put it in sheet', () {
    testWidgets('copy matches the frame', (tester) async {
      final f = V3SavingsFixtures.today();
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(item: _giftDueToday(f, _oct25)),
        now: _oct25,
      );
      expect(find.text('Did you put in ₹4,000?'), findsOneWidget);
      expect(
        find.text('Amma & Appa’s gift · due today, Sun 25 Oct'),
        findsOneWidget,
      );
      expect(find.text('THIS GOAL SO FAR'), findsOneWidget);
      expect(
        find.text('5 of 5 so far. Done by Jan 2027 if you keep going.'),
        findsOneWidget,
      );
      expect(find.text('Yes, I put it in'), findsOneWidget);
      expect(find.text('Not yet'), findsOneWidget);
      expect(find.text('Skip this month'), findsOneWidget);
      expect(
        find.text(
          'Not yet reminds you tomorrow. Skipping moves the goal to Feb 2027.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Put in a different amount'), findsOneWidget);
    });

    testWidgets('Yes writes the instalment as put in by the viewer, with Undo',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      V3PutInOutcome? outcome;
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(
          item: _giftDueToday(f, _oct25),
          onCompleted: (o) => outcome = o,
        ),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        now: _oct25,
      );
      await tester.tap(find.byKey(V3DidYouPutItInSheet.yesKey));
      await tester.pumpAndSettle();
      expect(outcome, V3PutInOutcome.putIn);
      expect(repo.putIns.single.sub, V3SavingsFixture.giftSipId);
      expect(repo.putIns.single.dueOn, '2026-10-25');
      expect(repo.putIns.single.amount, 4000);
      expect(repo.putIns.single.by, SavingPutInBy.you);
      expect(repo.closes, isEmpty);
      expect(find.text('₹4,000 counted toward Amma & Appa’s gift'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.undos, 1);
    });

    testWidgets('Put in a different amount opens a field and saves that amount',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(
          item: _giftDueToday(f, _oct25),
          onCompleted: (_) {},
        ),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        now: _oct25,
      );
      expect(find.byKey(V3DidYouPutItInSheet.amountFieldKey), findsNothing);
      await tester.tap(find.byKey(V3DidYouPutItInSheet.differentAmountKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DidYouPutItInSheet.amountFieldKey), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byKey(V3DidYouPutItInSheet.amountFieldKey),
          matching: find.byType(EditableText),
        ),
        '6000',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3DidYouPutItInSheet.yesKey));
      await tester.pumpAndSettle();
      expect(repo.putIns.single.amount, 6000);
    });

    testWidgets('Not yet writes nothing and schedules tomorrow’s reminder',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      final sink = _RecordingSink();
      final service = NotificationService(notificationSink: sink);
      addTearDown(service.dispose);
      V3PutInOutcome? outcome;
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(
          item: _giftDueToday(f, _oct25),
          onCompleted: (o) => outcome = o,
        ),
        extra: [
          savingsRepositoryProvider.overrideWithValue(repo),
          notificationServiceProvider.overrideWithValue(service),
        ],
        now: _oct25,
      );
      await tester.tap(find.byKey(V3DidYouPutItInSheet.notYetKey));
      await tester.pumpAndSettle();
      expect(outcome, V3PutInOutcome.notYet);
      expect(repo.putIns, isEmpty);
      expect(repo.skips, isEmpty);
      expect(sink.scheduled, hasLength(1));
      expect(sink.scheduled.single.scheduledAt, DateTime(2026, 10, 26, 9));
      expect(
        sink.scheduled.single.notification.body,
        'Did you put in ₹4,000 for Amma & Appa’s gift?',
      );
    });

    testWidgets('Skip writes a skipped record and says where the goal moves',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      V3PutInOutcome? outcome;
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(
          item: _giftDueToday(f, _oct25),
          onCompleted: (o) => outcome = o,
        ),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        now: _oct25,
      );
      await tester.tap(find.byKey(V3DidYouPutItInSheet.skipKey));
      await tester.pumpAndSettle();
      expect(outcome, V3PutInOutcome.skipped);
      expect(repo.skips.single, (sub: V3SavingsFixture.giftSipId, dueOn: '2026-10-25'));
      expect(repo.putIns, isEmpty);
      expect(find.text('Skipped October. Goal moves to Feb 2027'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.undos, 1);
    });

    testWidgets('a put in that reaches the goal marks it reached; Undo undoes both',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      await _pumpSheet(
        tester,
        f,
        V3DidYouPutItInSheet(
          item: _giftDueToday(f, _oct25),
          initialDifferentAmount: true,
          onCompleted: (_) {},
        ),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        now: _oct25,
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(V3DidYouPutItInSheet.amountFieldKey),
          matching: find.byType(EditableText),
        ),
        '12500',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3DidYouPutItInSheet.yesKey));
      await tester.pumpAndSettle();
      expect(repo.closes.single.id, V3SavingsFixture.giftGoalId);
      expect(repo.closes.single.now, isFalse);
      expect(repo.closes.single.amount, 40000);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.undos, 2);
    });
  });

  group('V3.6f missed card on Savings', () {
    Future<void> pumpSavings(WidgetTester tester, V3SavingsFixture f,
        {List<Override> extra = const []}) async {
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 900)
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [...f.providerOverrides(), ...extra],
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            home: const V3SavingsPage(isDebugBuildOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows for a by-you SIP; Put it in opens the sheet', (tester) async {
      final f = V3SavingsFixtures.missedPayment();
      await withClock(Clock.fixed(f.now), () async {
        await pumpSavings(tester, f);
        expect(find.byKey(V3SavingsPage.missedCardKey), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byKey(V3SavingsPage.missedCardKey),
            matching: find.text('Put it in'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3DidYouPutItInSheet.sheetKey), findsOneWidget);
      });
    });

    testWidgets('Skip this month on the card writes a skip', (tester) async {
      final f = V3SavingsFixtures.missedPayment();
      final repo = _RecordingRepo();
      await withClock(Clock.fixed(f.now), () async {
        await pumpSavings(
          tester,
          f,
          extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(V3SavingsPage.missedCardKey),
            matching: find.text('Skip this month'),
          ),
        );
        await tester.pumpAndSettle();
        expect(repo.skips.single,
            (sub: V3SavingsFixture.giftSipId, dueOn: '2026-10-25'));
      });
    });

    testWidgets('no card for an auto-debit SIP', (tester) async {
      final f = _giftAutoDebit();
      await withClock(Clock.fixed(f.now), () async {
        await pumpSavings(tester, f);
        expect(find.byKey(V3SavingsPage.missedCardKey), findsNothing);
      });
    });
  });

  group('V3.6f Update values sheet', () {
    testWidgets('typing one kind shows the live change; blanks are left alone',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final repo = _RecordingRepo();
      bool? saved;
      await _pumpSheet(
        tester,
        f,
        V3UpdateValuesSheet(onCompleted: (v) => saved = v),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.text('What’s it worth today?'), findsOneWidget);
      expect(
        find.text('Type what your apps show. Skip any you don’t know.'),
        findsOneWidget,
      );
      expect(find.text('Save values'), findsOneWidget);
      await tester.enterText(
        find.byKey(V3UpdateValuesSheet.fieldKey('mutual_funds')),
        '251000',
      );
      await tester.pump();
      expect(find.text('+₹31,000 · +14%'), findsOneWidget);
      await tester.tap(find.byKey(V3UpdateValuesSheet.saveKey));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
      expect(repo.typed.single.asOn, '2026-10-21');
      expect(repo.typed.single.items, hasLength(1));
      expect(repo.typed.single.items.single.kindKey, 'mutual_funds');
      expect(repo.typed.single.items.single.worth, 251000);
      expect(find.text('Savings up ₹8,500 since 1 Oct'), findsOneWidget);
    });
  });

  group('V3.6f reminders', () {
    final f = V3SavingsFixtures.today();

    List<SavingReminderPlan> plans({
      required CommitmentWhoPays role,
      V3SavingsFixture? fixture,
      DateTime? now,
      SavingReminderPreferences preferences = const SavingReminderPreferences(),
      bool remindersEnabled = true,
      bool muted = false,
      bool hasTyped = true,
    }) {
      final x = fixture ?? f;
      return evaluateSavingRemindersForViewer(
        sips: x.resolvedSips,
        payments: x.payments,
        entries: x.entries,
        goals: x.goals,
        goalMaths: computeAllGoalsMaths(
          goals: x.goals,
          entries: x.entries,
          sips: x.resolvedSips,
          payments: x.payments,
          now: now ?? x.now,
        ),
        hasTypedKindsWithMoney: hasTyped,
        now: now ?? x.now,
        viewerRole: role,
        preferences: preferences,
        remindersEnabled: remindersEnabled,
        notificationsMuted: muted,
      );
    }

    test('who and when: the SIP day goes to the person who puts it in, at 9 AM',
        () {
      final ancy = plans(role: CommitmentWhoPays.ancy)
          .where((p) => p.kind == SavingReminderKind.sipDue)
          .toList();
      expect(ancy.first.subscriptionId, V3SavingsFixture.giftSipId);
      expect(ancy.first.scheduledAt, DateTime(2026, 10, 25, kSavingReminderHour));
      expect(ancy.first.copy.body, '₹4,000 for Amma & Appa’s gift today');
      expect(
        plans(role: CommitmentWhoPays.you)
            .where((p) => p.kind == SavingReminderKind.sipDue),
        isEmpty,
      );
    });

    test('update values on the 1st, or the day chosen, only with typed money', () {
      final v = plans(role: CommitmentWhoPays.you)
          .where((p) => p.kind == SavingReminderKind.updateValues)
          .single;
      expect(v.scheduledAt, DateTime(2026, 11, 1, kSavingReminderHour));
      expect(
        v.copy.body,
        'What are your savings worth today? Update values when you have a minute.',
      );
      final chosen = plans(
        role: CommitmentWhoPays.you,
        preferences: const SavingReminderPreferences(valuesDay: 15),
      ).where((p) => p.kind == SavingReminderKind.updateValues).single;
      expect(chosen.scheduledAt, DateTime(2026, 11, 15, kSavingReminderHour));
      expect(
        plans(role: CommitmentWhoPays.you, hasTyped: false)
            .where((p) => p.kind == SavingReminderKind.updateValues),
        isEmpty,
      );
    });

    test('gating: Reminders off or notifications muted sends nothing', () {
      expect(plans(role: CommitmentWhoPays.ancy, remindersEnabled: false), isEmpty);
      expect(plans(role: CommitmentWhoPays.ancy, muted: true), isEmpty);
    });

    test('each Savings switch turns its own reminder off', () {
      final off = plans(
        role: CommitmentWhoPays.ancy,
        preferences: const SavingReminderPreferences(
          sipEnabled: false,
          valuesEnabled: false,
        ),
      );
      expect(off.where((p) => p.kind == SavingReminderKind.sipDue), isEmpty);
      expect(off.where((p) => p.kind == SavingReminderKind.updateValues), isEmpty);
      const prefs = SavingReminderPreferences(goalReachedEnabled: false);
      expect(
        prefs.isEventTypeEnabled(SavingReminderKind.goalReached.eventType),
        isFalse,
      );
      expect(
        prefs.isEventTypeEnabled(SavingReminderKind.sipDue.eventType),
        isTrue,
      );
    });

    test('none when nothing is due', () {
      final none = V3SavingsFixtures.none();
      expect(
        plans(role: CommitmentWhoPays.you, fixture: none, hasTyped: false),
        isEmpty,
      );
    });

    test('auto-debit SIPs get only the optional "1 day before"', () {
      final auto = _giftAutoDebit();
      final now = DateTime(2026, 11, 2, 10);
      final before = plans(role: CommitmentWhoPays.ancy, fixture: auto, now: now);
      expect(
        before.where((p) =>
            p.subscriptionId == V3SavingsFixture.giftSipId &&
            p.kind != SavingReminderKind.sipAdvance),
        isEmpty,
      );
      final withAdvance = _copy(
        auto,
        subscriptions: [
          for (final s in auto.subscriptions)
            s.id == V3SavingsFixture.giftSipId
                ? s.copyWith(remindDaysBefore: const Value(1))
                : s,
        ],
      );
      final adv = plans(
        role: CommitmentWhoPays.ancy,
        fixture: withAdvance,
        now: now,
      ).where((p) =>
          p.subscriptionId == V3SavingsFixture.giftSipId &&
          p.kind == SavingReminderKind.sipAdvance);
      expect(adv.first.scheduledAt, DateTime(2026, 11, 24, kSavingReminderHour));
      expect(adv.first.copy.body, contains('goes in tomorrow'));
    });

    test('goal reached: self copy and the partner copy that says who', () {
      expect(
        composeSavingGoalReachedNotification(
          goalName: 'Amma & Appa’s gift',
          putInAmount: 40000,
          currencySymbol: '₹',
        )?.body,
        'Amma & Appa’s gift is ready. ₹40,000 put in.',
      );
      expect(
        composeSavingGoalReachedNotification(
          goalName: 'Amma & Appa’s gift',
          putInAmount: 40000,
          byName: 'Ancy',
          currencySymbol: '₹',
        )?.body,
        'Amma & Appa’s gift is ready. Ancy put in the last of the ₹40,000.',
      );
    });
  });
}
