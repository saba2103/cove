// V3.6i items 3 and 5: the report's left-over "Put it in" card and the
// loan-free "Give it a job" card, with and without savings goals.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

// ── Fakes ──────────────────────────────────────────────────────────────────

class _RecordingSavingsRepo extends Fake implements SavingsRepository {
  final List<({num amount, String onDate, String? goalRef, String kindKey})>
      oneTime = [];
  int undos = 0;

  @override
  Future<SavingMutationResult> addOneTimeSaving({
    String? id,
    String? homeId,
    String? actorId,
    required String kindKey,
    String heldWith = '',
    required num amount,
    required String onDate,
    String? accountRef,
    String? goalRef,
    SavingPutInBy putInBy = SavingPutInBy.both,
    String? maturesOn,
    String? note,
    num? worthNow,
    DateTime? nowOverride,
  }) async {
    oneTime.add(
      (amount: amount, onDate: onDate, goalRef: goalRef, kindKey: kindKey),
    );
    return SavingMutationResult(
      id: 'entry_${oneTime.length}',
      onUndo: () async => undos++,
    );
  }
}

class _RecordingSink implements LocalNotificationSink {
  final List<RenderedNotification> scheduled = <RenderedNotification>[];

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add(notification);
  }

  @override
  Future<void> show(RenderedNotification notification) async {}
}

// ── Report helpers ─────────────────────────────────────────────────────────

Future<ProviderContainer> _pumpReport(
  WidgetTester tester, {
  required V3ReportFixture fixture,
  required _RecordingSavingsRepo repo,
  DateTime? now,
}) async {
  await loadV3GoldenAssets(tester);
  const size = Size(393, 2800);
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: <Override>[
      ...fixture.providerOverrides(),
      savingsRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  await withClock(Clock.fixed(now ?? fixture.moneyBase.now), () async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: V3Colors.bg,
            body: V3ToastHost(
              autoDismiss: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Builder(
                  builder: (ctx) => ConstrainedBox(
                    constraints: CoveMaxWidth.constraintsFor(ctx),
                    child: V3MonthReportSheet(
                      month: fixture.reportMonth,
                      onDismiss: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

// ── Loan-free helpers ──────────────────────────────────────────────────────

LoanFreeCelebrationData _freeData({required bool hasGoals}) =>
    LoanFreeCelebrationData(
      milestoneKey: 'v36i_loan_free',
      closedMonth: '2029-08',
      totalLoansPaidOff: 19,
      totalMonthlyFreed: 139310,
      halfMonthlyAmount: 69655,
      fiveYearProjectionAmount: 5118030,
      hasGoals: hasGoals,
      hasPartner: true,
      partnerName: 'Ancy',
    );

Future<void> _pumpLoanFree(
  WidgetTester tester, {
  required Widget home,
  required List<MoneyGoalSummary> goals,
  required _RecordingSavingsRepo repo,
  NotificationService? notifications,
}) async {
  final fixture = V3CommitmentFixtures.today();
  await loadV3GoldenAssets(tester);
  const size = Size(393, 1400);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          ...fixture.providerOverrides(savingsGoals: goals),
          savingsRepositoryProvider.overrideWithValue(repo),
          if (notifications != null)
            notificationServiceProvider.overrideWithValue(notifications),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3Sheet.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3DismissedReportSuggestionNotifier.resetTestState();
    V3ReportLeftOverHandledNotifier.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
  });

  group('V3.6i item 3: report "Put it in" card', () {
    test('model words the body for the chosen goal and gates on goals', () {
      expect(
        ReportLeftOverCardData.bodyForGoal('Goa trip'),
        'Put it into Goa trip before it blends into the next month.',
      );
    });

    testWidgets('no goals: the card stays hidden', (tester) async {
      final repo = _RecordingSavingsRepo();
      await _pumpReport(
        tester,
        fixture: V3ReportFixtures.septemberHeld(),
        repo: repo,
      );
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsNothing);
      expect(find.text('Put it in'), findsNothing);
      expect(find.text('FROM SEPTEMBER'), findsNothing);
    });

    testWidgets(
        'goals: September shows ₹3,820 left over, emergency fund first, chips follow the pick',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      await _pumpReport(
        tester,
        fixture: V3ReportFixtures.septemberHeld(
          includePhase6SavingsAndGoals: true,
        ),
        repo: repo,
      );
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsOneWidget);
      expect(find.text('FROM SEPTEMBER'), findsOneWidget);
      expect(
        find.textContaining('₹3,820 left over.', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Put it into Emergency fund before it blends into the next month.',
        ),
        findsOneWidget,
      );
      for (final id in <String>['g1', 'g2', 'g3']) {
        expect(
          find.byKey(V3MonthReportSheet.leftOverGoalChipKey(id)),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(V3MonthReportSheet.leftOverGoalChipKey('g3')));
      await tester.pumpAndSettle();
      expect(
        find.text('Put it into Goa trip before it blends into the next month.'),
        findsOneWidget,
      );
      // One burnt button on the report while the card is up.
      expect(find.byKey(V3MonthReportSheet.suggestionCardKey), findsNothing);
    });

    testWidgets(
        'Put it in writes one saving of ₹3,820 dated today into the goal, Undo restores the card',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      final fixture = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: true,
      );
      final container = await _pumpReport(
        tester,
        fixture: fixture,
        repo: repo,
      );
      await tester.tap(find.byKey(V3MonthReportSheet.leftOverPutInButtonKey));
      await tester.pumpAndSettle();

      expect(repo.oneTime, hasLength(1));
      expect(repo.oneTime.single.amount, 3820);
      expect(repo.oneTime.single.onDate, '2026-10-01');
      expect(repo.oneTime.single.goalRef, 'g1');
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsNothing);
      expect(
        container.read(v3ReportLeftOverHandledMonthsProvider),
        contains('2026-09'),
      );
      expect(find.text('Saving saved'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.undos, 1);
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsOneWidget);
    });

    testWidgets('Not now writes nothing and the card shows once per report',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      final fixture = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: true,
      );
      await _pumpReport(tester, fixture: fixture, repo: repo);
      await tester.tap(find.byKey(V3MonthReportSheet.leftOverNotNowButtonKey));
      await tester.pumpAndSettle();
      expect(repo.oneTime, isEmpty);
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsNothing);

      // Opening the report again: still gone.
      await _pumpReport(tester, fixture: fixture, repo: repo);
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsNothing);
    });

    testWidgets('the card waits while the report month is still running',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      final fixture = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: true,
        nowOverride: DateTime(2026, 9, 30, 20, 0),
      );
      await _pumpReport(tester, fixture: fixture, repo: repo);
      expect(find.byKey(V3MonthReportSheet.leftOverCardKey), findsNothing);
    });
  });

  group('V3.6i item 5: loan-free "Give it a job"', () {
    testWidgets('no goals: the card stays out', (tester) async {
      final repo = _RecordingSavingsRepo();
      await _pumpLoanFree(
        tester,
        home: V3LoanFreeCelebrationPage(data: _freeData(hasGoals: false)),
        goals: const <MoneyGoalSummary>[],
        repo: repo,
      );
      expect(
        find.byKey(V3LoanFreeCelebrationPage.giveItAJobCardKey),
        findsNothing,
      );
      expect(find.text('Save half'), findsNothing);
    });

    testWidgets(
        'Save half opens the SIP sheet with ₹69,655 prefilled and writes nothing',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      await _pumpLoanFree(
        tester,
        home: V3LoanFreeCelebrationPage(data: _freeData(hasGoals: true)),
        goals: V3IncomeFixtures.sampleGoals,
        repo: repo,
      );
      expect(
        find.textContaining('Put half, ₹69,655, into savings',
            findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3LoanFreeCelebrationPage.saveHalfButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3SavingSheet.sheetKey), findsOneWidget);
      expect(find.text('New SIP'), findsOneWidget);
      final amountField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(V3SavingSheet.amountInputKey),
          matching: find.byType(EditableText),
        ),
      );
      expect(amountField.controller.text.replaceAll(',', ''), '69655');
      expect(repo.oneTime, isEmpty);
    });

    testWidgets('Decide on payday calls the hook when one is given',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      var decided = 0;
      await _pumpLoanFree(
        tester,
        home: V3LoanFreeCelebrationPage(
          data: _freeData(hasGoals: true),
          onDecideOnPayday: () => decided++,
        ),
        goals: V3IncomeFixtures.sampleGoals,
        repo: repo,
      );
      await tester.tap(
        find.byKey(V3LoanFreeCelebrationPage.decideOnPaydayButtonKey),
      );
      await tester.pumpAndSettle();
      expect(decided, 1);
      expect(repo.oneTime, isEmpty);
    });

    testWidgets(
        'Decide on payday sets the payday "Give it a job" reminder through the pipeline',
        (tester) async {
      final repo = _RecordingSavingsRepo();
      final sink = _RecordingSink();
      final service = NotificationService(
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(service.dispose);
      await _pumpLoanFree(
        tester,
        home: V3LoanFreeCelebrationPage(data: _freeData(hasGoals: true)),
        goals: V3IncomeFixtures.sampleGoals,
        repo: repo,
        notifications: service,
      );
      await tester.tap(
        find.byKey(V3LoanFreeCelebrationPage.decideOnPaydayButtonKey),
      );
      await tester.pumpAndSettle();
      expect(sink.scheduled, hasLength(1));
      expect(sink.scheduled.single.body, startsWith('Payday! Give ₹'));
      expect(sink.scheduled.single.body, endsWith(' a job.'));
    });
  });
}
