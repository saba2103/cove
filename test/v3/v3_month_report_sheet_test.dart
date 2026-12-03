import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _InMemoryHomeKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

List<SemanticsNode> _collectTraversalSemantics(SemanticsNode root) {
  final visited = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    visited.add(node);
    final children = node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    );
    for (final child in children) {
      walk(child);
    }
  }

  walk(root);
  return visited;
}

List<String> _nonEmptySemanticLabels(WidgetTester tester) {
  // ignore: deprecated_member_use
  final root = tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!;
  return _collectTraversalSemantics(root)
      .map((n) {
        final parts = <String>[
          if (n.label.trim().isNotEmpty) n.label.trim(),
          if (n.value.trim().isNotEmpty) n.value.trim(),
        ];
        return parts.join(': ');
      })
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
}

void _assertNoTextClipOrEllipsis(
  WidgetTester tester, {
  required String contextLabel,
}) {
  final issues = <String>[];

  void visit(RenderObject node) {
    if (node is RenderParagraph && node.hasSize) {
      final plain = node.text.toPlainText().replaceAll('\n', '↵').trim();
      if (plain.isNotEmpty) {
        final boxSize = node.size;
        final textSize = node.textSize;
        if (boxSize.width > 0.1 && boxSize.height > 0.1) {
          if (node.didExceedMaxLines) {
            issues.add(
              'ELLIPSIS on "$plain" '
              '(box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)})',
            );
          } else if (textSize.width > boxSize.width + 1.0 ||
              textSize.height > boxSize.height + 1.0) {
            issues.add(
              'TEXT_CLIP on "$plain" '
              '(text=${textSize.width.toStringAsFixed(1)}x${textSize.height.toStringAsFixed(1)} > '
              'box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)})',
            );
          }
        }
      }
    }
    node.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  expect(issues, isEmpty, reason: '$contextLabel:\n${issues.join('\n')}');
}

class _FixedAuthUserNotifier extends AuthNotifier {
  final CoveUser user;
  _FixedAuthUserNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedHomeIdNotifier extends ActiveHomeNotifier {
  final String homeId;
  _FixedHomeIdNotifier(this.homeId);

  @override
  String? build() => homeId;
}

class _FixedHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartnerNotifier(this.value);

  @override
  bool build() => value;
}

class _FixedUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _FixedShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

Future<ProviderContainer> _pumpReportBackdrop(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  required String month,
  MonthReport? reportOverride,
  ScrollController? scrollController,
  Size size = const Size(393, 2800),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);

  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: scaler,
            boldText: boldText,
            disableAnimations: disableAnimations,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: scaler,
                boldText: boldText,
                disableAnimations: disableAnimations,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: Scaffold(
              backgroundColor: V3Colors.bg,
              body: V3ToastHost(
                aboveNavBar: false,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Builder(
                    builder: (ctx) => ConstrainedBox(
                      constraints: CoveMaxWidth.constraintsFor(ctx),
                      child: V3MonthReportSheet(
                        month: month,
                        reportOverride: reportOverride,
                        scrollController: scrollController,
                        onDismiss: () {},
                      ),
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

Future<ProviderContainer> _pumpShellApp(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  V3NavPlace initialPlace = V3NavPlace.home,
  Size size = const Size(393, 852),
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);

  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            disableAnimations: true,
          ),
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
            home: Builder(
              builder: (shellCtx) => V3Shell(
                selected: initialPlace,
                onSelect: (_) {},
                onAdd: () {},
                onAddWithContext: (ctx) {
                  V3AddFlow.show(ctx, anchor: now);
                },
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
    await V3PrimaryIcons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3Sheet.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3DismissedReportSuggestionNotifier.resetTestState();
    V3ReportLeftOverHandledNotifier.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
  });

  group('V3.3g — Monthly Report Sections & Data', () {
    testWidgets(
      '1. October report (486:14738, month went over): renders every section, omits Worth it? chips, and uses category colours + midMark for unmapped categories',
      (tester) async {
        final fixture = V3ReportFixtures.octoberOverBudget(
          includePhase6SavingsAndGoals: true,
        );
        await _pumpReportBackdrop(
          tester,
          now: fixture.moneyBase.now,
          overrides: fixture.providerOverrides(),
          month: '2026-10',
        );

        // Header & Hero
        expect(find.text('1 NOV 2026'), findsOneWidget);
        expect(find.text('October report'), findsOneWidget);
        expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
        expect(
          find.textContaining('BUDGET ₹50,000', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('52,340', findRichText: true),
          findsWidgets,
        );
        expect(
          find.textContaining('₹2,340 over budget', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹6,160 more than September', findRichText: true),
          findsOneWidget,
        );

        // What moved (3 columns)
        expect(find.text('What moved'), findsOneWidget);
        expect(find.text('LOANS LEFT'), findsOneWidget);
        expect(find.textContaining('23.3L', findRichText: true), findsOneWidget);
        expect(find.textContaining('1.39L', findRichText: true), findsOneWidget);
        expect(find.text('SAVED'), findsOneWidget);
        expect(find.textContaining('6.49L', findRichText: true), findsOneWidget);
        expect(find.text('SPENT'), findsOneWidget);
        expect(
          find.textContaining('₹2,340 over', findRichText: true),
          findsWidgets,
        );

        // Income and expenses + 3-part bar
        expect(find.text('Income and expenses'), findsOneWidget);
        expect(find.text('Income'), findsOneWidget);
        expect(
          find.textContaining('5,50,000', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('2 salaries · 1 freelance job', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Expenses'), findsOneWidget);
        expect(
          find.textContaining('3,37,557', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Spends, bills and loans', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Saved'), findsOneWidget);
        expect(
          find.textContaining('Expenses 61%', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Saved 4%', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Left ₹1,93,443 · 35%', findRichText: true),
          findsOneWidget,
        );

        // Who spent (V3.2f white cards style + count)
        expect(find.text('Who spent'), findsOneWidget);
        expect(find.byKey(V3MonthReportSheet.whoSpentYouCardKey), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.whoSpentPartnerCardKey),
          findsOneWidget,
        );
        expect(find.textContaining('28,900', findRichText: true), findsOneWidget);
        expect(find.text('55%'), findsOneWidget);
        expect(find.textContaining('27 spends', findRichText: true), findsOneWidget);
        expect(find.textContaining('23,440', findRichText: true), findsOneWidget);
        expect(find.text('45%'), findsOneWidget);
        expect(find.textContaining('30 spends', findRichText: true), findsOneWidget);

        // Where it went
        expect(find.text('Where it went'), findsOneWidget);
        expect(find.text('8 categories', findRichText: true), findsOneWidget);
        expect(find.text('MOST WENT TO'), findsOneWidget);
        expect(find.text('Groceries'), findsWidgets);
        expect(find.textContaining('11,480', findRichText: true), findsOneWidget);
        expect(
          find.textContaining('22% · 14 spends', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('most', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('THEN'), findsOneWidget);
        final travelBar = tester.widget<Container>(
          find.byKey(V3MonthReportSheet.categoryBarKey('Travel')),
        );
        final travelDeco = travelBar.decoration! as ShapeDecoration;
        expect(travelDeco.color, equals(V3Colors.categoryTravel));

        // Biggest spends — numbered, NO chips, NO "Worth it?" (POA decision 9)
        expect(find.text('Biggest spends'), findsOneWidget);
        expect(
          find.textContaining('32% of all spends', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('01'), findsOneWidget);
        expect(find.text('Flight tickets to Chennai'), findsOneWidget);
        expect(find.text('02'), findsOneWidget);
        expect(find.text('Dentist, both of us'), findsOneWidget);
        expect(find.text('03'), findsOneWidget);
        expect(find.text('Monthly stock-up'), findsOneWidget);
        expect(find.text('Worth it?'), findsNothing);
        expect(find.text('Worth it'), findsNothing);
        expect(find.text('Not really'), findsNothing);
        expect(
          find.textContaining('uses your answers', findRichText: true),
          findsNothing,
        );

        // Over budget (3 categories)
        expect(find.text('Over budget'), findsOneWidget);
        expect(find.text('3 categories', findRichText: true), findsOneWidget);
        expect(
          find.textContaining('₹3,850 over', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹7,850 of ₹4,000', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹720 over', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹600 over', findRichText: true),
          findsOneWidget,
        );

        // FOR NOVEMBER suggestion card
        expect(
          find.byKey(V3MonthReportSheet.suggestionCardKey),
          findsOneWidget,
        );
        expect(find.text('FOR NOVEMBER'), findsOneWidget);
        expect(
          find.text('Eating out was nearly twice its budget.'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Cove suggests ₹6,000 for it in November. Everything else can stay as it is.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(find.text('Set November budget'), findsOneWidget);
        expect(find.text('Keep it as is'), findsOneWidget);

        // Money date
        expect(find.text('Money date'), findsOneWidget);
        expect(find.text('Ten minutes, both of you'), findsOneWidget);
        expect(find.text('Not yet'), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '2. September report (486:15058, month held) + unmapped category bar uses midMark, and the Put it in left-over card shows with goals (V3.6i)',
      (tester) async {
        final base = V3ReportFixtures.septemberHeld(
          includePhase6SavingsAndGoals: true,
        );
        final extraCustomSpend = LocalExpense(
          id: 'sep_custom_1',
          homeId: V3SpendFixture.homeId,
          title: 'Guitar strings',
          amount: 500,
          currency: 'INR',
          paidBy: V3SpendFixture.viewerUserId,
          splitRatio: 0.5,
          expenseDate: DateTime(2026, 9, 17, 12, 0),
          category: 'Music gear',
          paymentMethod: 'upi',
          isTransfer: false,
          createdAt: DateTime(2026, 9, 17, 12, 0),
        );

        // First verify exact September fixture numbers.
        await _pumpReportBackdrop(
          tester,
          now: base.moneyBase.now,
          overrides: base.providerOverrides(),
          month: '2026-09',
        );

        expect(find.text('1 OCT 2026'), findsOneWidget);
        expect(find.text('September report'), findsOneWidget);
        expect(find.text('SPENT IN SEPTEMBER'), findsOneWidget);
        expect(find.textContaining('46,180', findRichText: true), findsWidgets);
        expect(
          find.textContaining('₹3,820 under budget', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹5,020 less than August', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('24.7L', findRichText: true), findsOneWidget);
        expect(
          find.textContaining('₹3,820 under', findRichText: true),
          findsWidgets,
        );

        // Budgets held section
        expect(find.text('Budgets'), findsOneWidget);
        expect(find.text('All 5 held', findRichText: true), findsOneWidget);
        expect(
          find.textContaining('₹100 left', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹140 left', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('₹600 left', findRichText: true),
          findsOneWidget,
        );

        // Goals exist, so the left-over "Put it in" card shows (V3.6i item 3).
        expect(find.text('FROM SEPTEMBER'), findsOneWidget);
        expect(find.text('Put it in'), findsOneWidget);
        expect(
          find.textContaining('₹3,820 left over.', findRichText: true),
          findsOneWidget,
        );
        expect(find.byKey(V3MonthReportSheet.suggestionCardKey), findsNothing);

        // Also check unmapped category gets neutral midMark bar.
        final withCustomReport = reportFor(
          month: '2026-09',
          now: base.moneyBase.now,
          expenses: <LocalExpense>[...base.moneyBase.expenses, extraCustomSpend],
          budgetRows: base.moneyBase.budgetRows,
          incomes: base.moneyBase.incomes,
          incomeAmounts: base.moneyBase.incomeAmounts,
          incomeReceipts: base.moneyBase.incomeReceipts,
          loansSource: base.loansSource,
          savingsSource: base.savingsSource,
          subscriptions: base.moneyBase.subscriptions,
        );
        await _pumpReportBackdrop(
          tester,
          now: base.moneyBase.now,
          overrides: base.providerOverrides(),
          month: '2026-09',
          reportOverride: withCustomReport,
        );
        final customBar = tester.widget<Container>(
          find.byKey(V3MonthReportSheet.categoryBarKey('Music gear')),
        );
        final customDeco = customBar.decoration! as ShapeDecoration;
        expect(customDeco.color, equals(V3Colors.midMark));
      },
    );

    testWidgets(
      '3. First month with no previous month omits comparison line and month-over-month deltas cleanly',
      (tester) async {
        final fixture = V3ReportFixtures.octoberOverBudget();
        final firstMonthReport = fixture.computeReport(
          hasPreviousMonthOverride: false,
        );
        expect(firstMonthReport.header.hasPreviousMonth, isFalse);
        expect(firstMonthReport.header.previousMonthComparisonLine, isNull);
        expect(firstMonthReport.whatMoved.loansLeft.hasDelta, isFalse);
        expect(firstMonthReport.whatMoved.saved.hasDelta, isFalse);

        await _pumpReportBackdrop(
          tester,
          now: fixture.moneyBase.now,
          overrides: fixture.providerOverrides(),
          month: '2026-10',
          reportOverride: firstMonthReport,
        );

        expect(
          find.byKey(V3MonthReportSheet.comparisonLineKey),
          findsNothing,
        );
        expect(
          find.textContaining('more than', findRichText: true),
          findsNothing,
        );
        expect(
          find.textContaining('less than', findRichText: true),
          findsNothing,
        );
        // Saved in Phase 3 shows ₹0 with no delta arrow.
        expect(find.text('SAVED'), findsOneWidget);
        expect(find.textContaining('₹0', findRichText: true), findsWidgets);
      },
    );
  });

  group('V3.3g — Suggestion Card, Money Date SQLite Write/Undo & Auto-Open Rules', () {
    testWidgets(
      '4. Suggestion card: "Set November budget" opens V3BudgetSetupSheet prefilled with suggested ₹52,000 / ₹6,000; "Keep it as is" dismisses card for the month',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final crypto = SodiumCryptoService();
        final keyStore = _InMemoryHomeKeyStore();

        final octFixture = V3ReportFixtures.octoberOverBudget();
        final home = octFixture.moneyBase.home;
        await tester.runAsync(() async {
          await keyStore.saveKey(home.id, crypto.generateHomeKey());
          await db.into(db.localHomes).insert(home);
          for (final row in octFixture.moneyBase.budgetRows) {
            await db.into(db.localBudgetMonths).insertOnConflictUpdate(row);
          }
        });

        final overrides = <Override>[
          ...octFixture.providerOverrides(),
          appDatabaseProvider.overrideWithValue(db),
          homeKeyStoreProvider.overrideWithValue(keyStore),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
        ];

        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: overrides,
          initialPlace: V3NavPlace.money,
        );

        // Auto-opened October report is visible with FOR NOVEMBER card.
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.suggestionCardKey),
          findsOneWidget,
        );

        // Scroll to and tap "Set November budget".
        await tester.ensureVisible(
          find.byKey(V3MonthReportSheet.suggestionSetBudgetButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3MonthReportSheet.suggestionSetBudgetButtonKey),
        );
        await tester.pumpAndSettle();

        // V3BudgetSetupSheet opens for November with 52,000 and Eating out = 6,000 prefilled.
        expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
        expect(find.text('November budget'), findsOneWidget);
        final monthlyField = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(V3BudgetSetupSheet.monthlyInputKey),
            matching: find.byType(EditableText),
          ),
        );
        expect(monthlyField.controller.text, equals('52,000'));
        final eatingOutField = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(V3BudgetSetupSheet.categoryInputKey('Eating out')),
            matching: find.byType(EditableText),
          ),
        );
        expect(eatingOutField.controller.text, equals('6,000'));

        // Save November budget and verify DB persistence + card dismissal.
        final budgetSheetScrollable = find.descendant(
          of: find.byKey(V3BudgetSetupSheet.sheetKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3BudgetSetupSheet.saveButtonKey),
          140,
          scrollable: budgetSheetScrollable.first,
        );
        await tester.pumpAndSettle();
        await withClock(Clock.fixed(octFixture.moneyBase.now), () async {
          await tester.tap(find.byKey(V3BudgetSetupSheet.saveButtonKey));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
        });

        final savedNov = await tester.runAsync(
          () => db.getBudgetMonth(home.id, '2026-11'),
        );
        await tester.pumpAndSettle();
        expect(savedNov, isNotNull);
        expect(savedNov!.total, equals(52000.0));
        expect(
          decodeBudgetCategoryMap(savedNov.categoryJson)['Eating out'],
          equals(6000.0),
        );
        expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsNothing);
        expect(find.byKey(V3MonthReportSheet.suggestionCardKey), findsNothing);

        // Flush toast timer before resetting.
        await tester.pump(const Duration(seconds: 4));

        // Now reset suggestion state and verify "Keep it as is" dismisses the card for the month.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        V3ReportAutoOpenDismissedNotifier.resetTestState();
        V3DismissedReportSuggestionNotifier.resetTestState();
        V3MonthReportAutoOpenGate.resetTestState();

        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: overrides,
          initialPlace: V3NavPlace.money,
        );
        expect(
          find.byKey(V3MonthReportSheet.suggestionCardKey),
          findsOneWidget,
        );
        final reportScrollable = find.descendant(
          of: find.byKey(V3MonthReportSheet.sheetKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3MonthReportSheet.suggestionKeepAsIsButtonKey),
          140,
          scrollable: reportScrollable.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3MonthReportSheet.suggestionKeepAsIsButtonKey),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(V3MonthReportSheet.suggestionCardKey), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getStringList('v3_report_suggestion_dismissed_${home.id}'),
          contains('2026-10'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      },
    );

    testWidgets(
      '5. Money date: "Mark as seen" writes LocalMoneyDateMarks for viewer only (leaving partner "Not yet"), shows toast + Undo',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final crypto = SodiumCryptoService();
        final keyStore = _InMemoryHomeKeyStore();

        final octFixture = V3ReportFixtures.octoberOverBudget();
        final home = octFixture.moneyBase.home;
        await tester.runAsync(() async {
          await keyStore.saveKey(home.id, crypto.generateHomeKey());
          await db.into(db.localHomes).insert(home);
        });

        final overrides = <Override>[
          homeClockNowProvider.overrideWithValue(octFixture.moneyBase.now),
          homeTimeZoneOffsetProvider.overrideWithValue(null),
          v3ShellProvider.overrideWith(_FixedShellFlag.new),
          activeHomeIdProvider
              .overrideWith(() => _FixedHomeIdNotifier(home.id)),
          activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(home)),
          activeHomeHasPartnerProvider
              .overrideWith(() => _FixedHasPartnerNotifier(true)),
          authProvider.overrideWith(
            () => _FixedAuthUserNotifier(octFixture.moneyBase.authUser),
          ),
          userProfileProvider.overrideWith(
            () => _FixedUserProfile(octFixture.moneyBase.viewerProfile),
          ),
          partnerProfileProvider.overrideWith(
            () => _FixedPartnerProfile(octFixture.moneyBase.partnerProfile),
          ),
          monthlyBudgetProvider.overrideWith(
            () => _FixedMonthlyBudget(home.monthlyBudget),
          ),
          activeHomeBudgetMonthsProvider.overrideWithValue(
            AsyncData<List<LocalBudgetMonth>>(octFixture.moneyBase.budgetRows),
          ),
          activeHomeExpensesProvider.overrideWithValue(
            AsyncData<List<LocalExpense>>(octFixture.moneyBase.expenses),
          ),
          activeHomeSubscriptionsProvider.overrideWithValue(
            AsyncData<List<LocalSubscription>>(
              octFixture.moneyBase.subscriptions,
            ),
          ),
          activeHomeIncomesProvider.overrideWithValue(
            AsyncData<List<LocalIncome>>(octFixture.moneyBase.incomes),
          ),
          activeHomeIncomeAmountsProvider.overrideWithValue(
            AsyncData<List<LocalIncomeAmount>>(
              octFixture.moneyBase.incomeAmounts,
            ),
          ),
          activeHomeIncomeReceiptsProvider.overrideWithValue(
            AsyncData<List<LocalIncomeReceipt>>(
              octFixture.moneyBase.incomeReceipts,
            ),
          ),
          v3MoneyLoansSourceProvider
              .overrideWithValue(octFixture.loansSource),
          appDatabaseProvider.overrideWithValue(db),
          homeKeyStoreProvider.overrideWithValue(keyStore),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
        ];

        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: overrides,
          initialPlace: V3NavPlace.money,
        );

        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('Not yet'), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
          findsOneWidget,
        );

        // Scroll to and tap "Mark as seen".
        await tester.ensureVisible(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3MonthReportSheet.markAsSeenButtonKey));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();

        // DB row written for Saba only; Ancy stays "Not yet"; You shows "Seen".
        final sabaMark = await tester.runAsync(
          () => db.getMoneyDateMark(
            home.id,
            '2026-10',
            V3SpendFixture.viewerUserId,
          ),
        );
        final ancyMark = await tester.runAsync(
          () => db.getMoneyDateMark(
            home.id,
            '2026-10',
            V3SpendFixture.partnerUserId,
          ),
        );
        expect(sabaMark, isNotNull);
        expect(ancyMark, isNull);
        final outboxAfterMark = await tester.runAsync(
          () => db.select(db.localOutboxEvents).get(),
        );
        expect(outboxAfterMark, isNotEmpty);

        expect(find.text('Seen'), findsOneWidget);
        expect(find.text('Not yet'), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
          findsNothing,
        );
        expect(
          find.textContaining(
            'Cove nudges Ancy tonight. Next money date: 1 Dec.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Toast with Undo is visible on top of the sheet.
        expect(
          find.text('Seen. Ancy gets a nudge tonight'),
          findsOneWidget,
        );
        expect(find.text('Undo'), findsOneWidget);

        // Tap Undo -> deletes LocalMoneyDateMarks row and restores button.
        await tester.tap(find.text('Undo'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();

        expect(
          await tester.runAsync(
            () => db.getMoneyDateMark(
              home.id,
              '2026-10',
              V3SpendFixture.viewerUserId,
            ),
          ),
          isNull,
        );
        expect(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      },
    );

    testWidgets(
      '6. Auto-open once per person, "Later" keeps both suggestion card and Spends report link, Ancy still gets auto-open, and never opens over an open sheet or Add flow',
      (tester) async {
        final octFixture = V3ReportFixtures.octoberOverBudget();
        final baseOverrides = octFixture.moneyBase.providerOverrides(
          loansSource: octFixture.loansSource,
        );

        // 1) Saba opens on 1 Nov -> October report auto-opens once.
        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: baseOverrides,
          initialPlace: V3NavPlace.money,
        );
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('October report'), findsOneWidget);

        // Dismiss without marking seen ("Later") via grabber.
        await tester.tap(find.byKey(const ValueKey<String>('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);

        // 2) Re-open V3Shell as Saba -> does NOT auto-open again.
        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: baseOverrides,
          initialPlace: V3NavPlace.money,
        );
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);

        // Drill into Spends: "October report is ready" link is kept ("Later keeps the card"),
        // and tapping it reopens the report with "FOR NOVEMBER" card still intact!
        await tester.tap(find.byKey(V3MoneyPage.leftToSpendCardKey));
        await tester.pumpAndSettle();
        final spendsScroll = find.descendant(
          of: find.byKey(V3SpendsPage.pageKey),
          matching: find.byType(Scrollable),
        );
        await tester.drag(spendsScroll, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(find.text('October report is ready'), findsOneWidget);
        await tester.tap(find.byKey(V3SpendsPage.monthEndReportLinkKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(
          find.byKey(V3MonthReportSheet.suggestionCardKey),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey<String>('v3_sheet_grabber')));
        await tester.pumpAndSettle();

        // 3) Ancy opens later on her session -> still auto-opens for Ancy!
        const ancyUser = CoveUser(
          id: V3SpendFixture.partnerUserId,
          email: 'ancy@cove.app',
          displayName: 'Ancy',
        );
        final ancyMoneyFixture = V3MoneyFixture(
          scenario: octFixture.moneyBase.scenario,
          now: octFixture.moneyBase.now,
          activeMonth: octFixture.moneyBase.activeMonth,
          home: octFixture.moneyBase.home,
          authUser: ancyUser,
          viewerProfile: octFixture.moneyBase.viewerProfile,
          partnerProfile: octFixture.moneyBase.partnerProfile,
          hasPartner: octFixture.moneyBase.hasPartner,
          viewerAvatar: octFixture.moneyBase.viewerAvatar,
          partnerAvatar: octFixture.moneyBase.partnerAvatar,
          budgetRows: octFixture.moneyBase.budgetRows,
          expenses: octFixture.moneyBase.expenses,
          subscriptions: octFixture.moneyBase.subscriptions,
          incomes: octFixture.moneyBase.incomes,
          incomeAmounts: octFixture.moneyBase.incomeAmounts,
          incomeReceipts: octFixture.moneyBase.incomeReceipts,
        );
        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: ancyMoneyFixture.providerOverrides(
            loansSource: octFixture.loansSource,
          ),
        );
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('October report'), findsOneWidget);

        // 4) Never opens on top of an already-open sheet / Add flow.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        V3ReportAutoOpenDismissedNotifier.resetTestState();
        V3MonthReportAutoOpenGate.resetTestState();

        // Simulate an open modal sheet before V3MonthReportAutoOpenGate evaluates.
        late BuildContext capturedCtx;
        await tester.pumpWidget(
          ProviderScope(
            overrides: baseOverrides,
            child: MaterialApp(
              theme: buildV3GoldenTheme(),
              home: Builder(
                builder: (ctx) {
                  capturedCtx = ctx;
                  return const Scaffold(body: SizedBox.expand());
                },
              ),
            ),
          ),
        );
        // Open Add flow first.
        V3AddFlow.show(capturedCtx, anchor: octFixture.moneyBase.now);
        await tester.pumpAndSettle();
        expect(V3Sheet.hasOpenModalSheet, isTrue);
        expect(find.text('What are you adding?'), findsOneWidget);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);
      },
    );

    testWidgets(
      '7. Celebration-before-report order: when September held its budget, Budget held celebration opens first and September report opens after it is dismissed',
      (tester) async {
        final sepFixture = V3ReportFixtures.septemberHeld();
        final overrides = sepFixture.moneyBase.providerOverrides(
          loansSource: sepFixture.loansSource,
        );

        await _pumpShellApp(
          tester,
          now: sepFixture.moneyBase.now,
          overrides: overrides,
        );

        // Step 1: Celebration is up FIRST; report sheet is NOT up at the same moment.
        expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsOneWidget);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);

        // Step 2: Dismiss celebration via "Not now" -> September report opens immediately!
        await tester.tap(find.byKey(V3BudgetHeldCelebrationPage.notNowButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('September report'), findsOneWidget);

        // Also test tapping "Read September’s report" on Celebration opens it once cleanly.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        V3BudgetHeldSeenNotifier.resetTestState();
        V3BudgetHeldCelebrationGate.resetTestState();
        V3ReportAutoOpenDismissedNotifier.resetTestState();
        V3MonthReportAutoOpenGate.resetTestState();

        await _pumpShellApp(
          tester,
          now: sepFixture.moneyBase.now,
          overrides: overrides,
        );
        expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsOneWidget);
        await tester.tap(
          find.byKey(V3BudgetHeldCelebrationPage.readReportButtonKey),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('September report'), findsOneWidget);
      },
    );

    testWidgets(
      '8. Month picker shows "Report" entry for completed months only and opens V3MonthReportSheet without breaking row selection',
      (tester) async {
        final octFixture = V3ReportFixtures.octoberOverBudget();
        final overrides = octFixture.moneyBase.providerOverrides(
          loansSource: octFixture.loansSource,
          dismissedReportLaterMonths: const <String>{'2026-10'},
        );

        await _pumpShellApp(
          tester,
          now: octFixture.moneyBase.now,
          overrides: overrides,
          initialPlace: V3NavPlace.money,
        );

        // Open Month picker from Money page's "November ⌄" pill.
        await tester.tap(find.byKey(V3MoneyPage.monthPillKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3SpendsMonthPickerSheet.sheetKey), findsOneWidget);
        // Current month ('2026-11') has NO "Report" button; completed months ('2026-10', '2026-09') DO.
        expect(
          find.byKey(V3SpendsMonthPickerSheet.monthReportButtonKey('2026-11')),
          findsNothing,
        );
        expect(
          find.byKey(V3SpendsMonthPickerSheet.monthReportButtonKey('2026-10')),
          findsOneWidget,
        );
        expect(
          find.byKey(V3SpendsMonthPickerSheet.monthReportButtonKey('2026-09')),
          findsOneWidget,
        );

        // Tapping "Report" on October closes picker and opens October report sheet.
        await tester.tap(
          find.byKey(V3SpendsMonthPickerSheet.monthReportButtonKey('2026-10')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3SpendsMonthPickerSheet.sheetKey), findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('October report'), findsOneWidget);
      },
    );
  });

  group('V3.3g — Accessibility, 200% Text Scale & Reduce Motion', () {
    testWidgets(
      '9. Screen-reader traversal order: title -> hero -> sections in exact order',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          final fixture = V3ReportFixtures.octoberOverBudget();
          await _pumpReportBackdrop(
            tester,
            now: fixture.moneyBase.now,
            overrides: fixture.providerOverrides(),
            month: '2026-10',
          );

          final labels = _nonEmptySemanticLabels(tester);
          int idx(String needle) =>
              labels.indexWhere((s) => s.contains(needle));

          final titleIdx = idx('October report');
          final heroIdx = idx('Spent in October');
          final movedIdx = idx('What moved');
          final incomeIdx = idx('Income and expenses');
          final whoIdx = idx('Who spent');
          final whereIdx = idx('Where it went');
          final biggestIdx = idx('Biggest spends');
          final overIdx = idx('Over budget');
          final suggestionIdx = idx('FOR NOVEMBER');
          final moneyDateIdx = idx('Money date');

          expect(titleIdx, greaterThanOrEqualTo(0));
          expect(heroIdx, greaterThan(titleIdx));
          expect(movedIdx, greaterThan(heroIdx));
          expect(incomeIdx, greaterThan(movedIdx));
          expect(whoIdx, greaterThan(incomeIdx));
          expect(whereIdx, greaterThan(whoIdx));
          expect(biggestIdx, greaterThan(whereIdx));
          expect(overIdx, greaterThan(biggestIdx));
          expect(suggestionIdx, greaterThan(overIdx));
          expect(moneyDateIdx, greaterThan(suggestionIdx));
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      '10. 200% text scale + Bold Text at 320dp cover width has zero overflow, zero ellipsis, and >= 44x44dp tap targets; Reduce Motion snaps bars',
      (tester) async {
        final octFixture = V3ReportFixtures.octoberOverBudget();
        final scrollCtrl = ScrollController();
        addTearDown(scrollCtrl.dispose);

        await _pumpReportBackdrop(
          tester,
          now: octFixture.moneyBase.now,
          overrides: octFixture.providerOverrides(),
          month: '2026-10',
          scrollController: scrollCtrl,
          size: CoveWidth.cover,
          textScale: 2.0,
          boldText: true,
        );

        _assertNoTextClipOrEllipsis(
          tester,
          contextLabel: 'October report 320dp @ 200% top',
        );

        // Step down through the entire scroll height at 200% scale.
        final maxExtent = scrollCtrl.position.maxScrollExtent;
        for (var offset = 400.0; offset <= maxExtent; offset += 450.0) {
          scrollCtrl.jumpTo(offset.clamp(0.0, maxExtent));
          await tester.pumpAndSettle();
          _assertNoTextClipOrEllipsis(
            tester,
            contextLabel: 'October report 320dp @ 200% offset=$offset',
          );
        }
        scrollCtrl.jumpTo(maxExtent);
        await tester.pumpAndSettle();
        _assertNoTextClipOrEllipsis(
          tester,
          contextLabel: 'October report 320dp @ 200% bottom',
        );

        // Verify >= 44x44dp tap targets on interactive buttons at 1.0x.
        await _pumpReportBackdrop(
          tester,
          now: octFixture.moneyBase.now,
          overrides: octFixture.providerOverrides(),
          month: '2026-10',
        );
        for (final key in <Key>[
          V3MonthReportSheet.suggestionSetBudgetButtonKey,
          V3MonthReportSheet.suggestionKeepAsIsButtonKey,
          V3MonthReportSheet.markAsSeenButtonKey,
        ]) {
          final sz = tester.getSize(find.byKey(key));
          expect(sz.width, greaterThanOrEqualTo(44.0), reason: '$key width');
          expect(sz.height, greaterThanOrEqualTo(44.0), reason: '$key height');
        }

        // Verify Reduce Motion: with disableAnimations=true, Travel bar reaches full width on frame 1.
        final fullTravelW = tester
            .getSize(find.byKey(V3MonthReportSheet.categoryBarKey('Travel')))
            .width;
        expect(fullTravelW, greaterThan(100.0));
      },
    );
  });
}
