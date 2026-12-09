import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/add/add_flow.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/spend_fixtures.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

class _RecordingExpenseController extends Fake implements ExpenseController {
  final List<LocalExpense> stored;
  final void Function(List<LocalExpense>) onMutated;
  int _counter = 0;

  _RecordingExpenseController({
    required List<LocalExpense> initial,
    required this.onMutated,
  }) : stored = List<LocalExpense>.from(initial);

  @override
  Future<String> logExpense({
    required String title,
    required double amount,
    String? currency,
    DateTime? expenseDate,
    required String paidBy,
    String? category,
    String? notes,
    String? paymentMethod,
    String? accountRef,
    bool isTransfer = false,
    ExpenseVisibility visibility = ExpenseVisibility.shared,
  }) async {
    _counter += 1;
    final id = 'logged_$_counter';
    final splitRatio = switch (visibility) {
      ExpenseVisibility.shared => 0.5,
      ExpenseVisibility.partnerCanSee => 0.0,
      ExpenseVisibility.privateToMe => -1.0,
    };
    final combinedCategory = (notes != null && notes.trim().isNotEmpty)
        ? '${category ?? 'Uncategorized'} • ${notes.trim()}'
        : category;
    final created = LocalExpense(
      id: id,
      homeId: V3SpendFixture.homeId,
      title: title,
      amount: amount,
      currency: currency ?? 'INR',
      paidBy: paidBy,
      splitRatio: splitRatio,
      expenseDate: expenseDate ?? clock.now(),
      category: combinedCategory,
      paymentMethod: paymentMethod,
      accountRef: accountRef,
      isTransfer: isTransfer,
      createdAt: clock.now(),
    );
    stored.insert(0, created);
    onMutated(List<LocalExpense>.unmodifiable(stored));
    return id;
  }

  @override
  Future<void> deleteExpense(
    String id, {
    ExpenseVisibility visibility = ExpenseVisibility.shared,
  }) async {
    stored.removeWhere((e) => e.id == id);
    onMutated(List<LocalExpense>.unmodifiable(stored));
  }
}

class _LiveExpensesHarness extends ConsumerStatefulWidget {
  final V3SpendFixture fixture;
  final void Function(_RecordingExpenseController controller)? onReady;

  const _LiveExpensesHarness({
    super.key,
    required this.fixture,
    this.onReady,
  });

  @override
  ConsumerState<_LiveExpensesHarness> createState() =>
      _LiveExpensesHarnessState();
}

class _LiveExpensesHarnessState extends ConsumerState<_LiveExpensesHarness> {
  late List<LocalExpense> _expenses;
  late _RecordingExpenseController _controller;

  @override
  void initState() {
    super.initState();
    _expenses = List<LocalExpense>.from(widget.fixture.expenses);
    _controller = _RecordingExpenseController(
      initial: _expenses,
      onMutated: (next) {
        if (mounted) {
          setState(() => _expenses = next);
        }
      },
    );
    widget.onReady?.call(_controller);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fixture;
    final liveFixture = V3SpendFixture(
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
      expenses: _expenses,
      subscriptions: f.subscriptions,
    );
    return ProviderScope(
      overrides: <Override>[
        ...liveFixture.providerOverrides(),
        expenseControllerProvider.overrideWithValue(_controller),
        activeHomeListsProvider.overrideWithValue(
          const AsyncData<List<LocalList>>(<LocalList>[]),
        ),
        activeHomeAllListItemsProvider.overrideWithValue(
          const AsyncData<List<LocalListItem>>(<LocalListItem>[]),
        ),
        activeHomeCalendarEventsProvider.overrideWithValue(
          const AsyncData<List<LocalCalendarEvent>>(<LocalCalendarEvent>[]),
        ),
        activeHomeHabitsProvider.overrideWithValue(
          const AsyncData<List<LocalHabit>>(<LocalHabit>[]),
        ),
        activeHomeRoutinesProvider.overrideWithValue(
          const AsyncData<List<Routine>>(<Routine>[]),
        ),
        activeHomeAllRoutineEventsProvider.overrideWithValue(
          const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme.copyWith(
          scaffoldBackgroundColor: V3Colors.bg,
        ),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: V3ToastHost(
            aboveNavBar: true,
            child: Builder(
              builder: (innerContext) => Center(
                child: V3Button.primary(
                  key: const ValueKey('test_open_v3_add'),
                  label: 'Open add',
                  onPressed: () {
                    V3AddFlow.show(innerContext, anchor: widget.fixture.now);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('V3Keypad pure input & widget contract', () {
    test('enforces leading-zero ignore, single decimal, 2 paise places, Indian grouping, and ₹1 crore cap', () {
      // Leading zero on empty buffer is ignored.
      expect(applyV3KeypadDigit('', 0).raw, '');

      // Normal integer typing and Indian grouping.
      var buf = '';
      for (final d in <int>[1, 2, 5, 0, 0, 0]) {
        buf = applyV3KeypadDigit(buf, d).raw;
      }
      expect(buf, '125000');
      expect(formatV3KeypadBuffer(buf), '1,25,000');
      expect(parseV3KeypadAmount(buf), 125000.0);

      // Decimal point + at most 2 paise digits; second decimal ignored.
      buf = applyV3KeypadDecimalPoint(buf);
      expect(buf, '125000.');
      expect(formatV3KeypadBuffer(buf), '1,25,000.');
      expect(applyV3KeypadDecimalPoint(buf), '125000.');

      buf = applyV3KeypadDigit(buf, 5).raw;
      expect(formatV3KeypadBuffer(buf), '1,25,000.5');
      buf = applyV3KeypadDigit(buf, 0).raw;
      expect(formatV3KeypadBuffer(buf), '1,25,000.50');
      expect(parseV3KeypadAmount(buf), 125000.50);

      // Third decimal digit is ignored.
      expect(applyV3KeypadDigit(buf, 9).raw, '125000.50');

      // Decimal on empty buffer starts as '0.' and backspace clears cleanly.
      final zeroDot = applyV3KeypadDecimalPoint('');
      expect(zeroDot, '0.');
      expect(applyV3KeypadBackspace(zeroDot), '');

      // ₹1,00,00,000 (₹1 crore) allowed; anything strictly above ₹1 crore refused.
      expect(applyV3KeypadDigit('1000000', 0).raw, '10000000');
      final overCrore = applyV3KeypadDigit('10000000', 1);
      expect(overCrore.raw, '10000000');
      expect(overCrore.exceededMax, isTrue);
    });

    testWidgets('renders digits, decimal point, and backspace with >= 44x44 targets at 320dp and 2.0x text scale', (tester) async {
      await loadV3GoldenAssets(tester);

      final pressed = <String>[];

      for (final textScale in <double>[1.0, 2.0]) {
        await tester.binding.setSurfaceSize(const Size(320, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 780),
              textScaler: TextScaler.linear(textScale),
            ),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Padding(
                  padding: const EdgeInsets.all(V3Space.pageMargin),
                  child: V3Keypad(
                    onDigit: (d) => pressed.add('$d'),
                    onDecimalPoint: () => pressed.add('.'),
                    onBackspace: () => pressed.add('back'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (var d = 0; d <= 9; d++) {
          final size = tester.getSize(find.byKey(V3Keypad.digitKey(d)));
          expect(size.width, greaterThanOrEqualTo(44.0), reason: 'digit $d width');
          expect(size.height, greaterThanOrEqualTo(44.0), reason: 'digit $d height');
        }
        final dotSize = tester.getSize(find.byKey(V3Keypad.decimalKey));
        expect(dotSize.width, greaterThanOrEqualTo(44.0));
        expect(dotSize.height, greaterThanOrEqualTo(44.0));

        final backSize = tester.getSize(find.byKey(V3Keypad.backspaceKey));
        expect(backSize.width, greaterThanOrEqualTo(44.0));
        expect(backSize.height, greaterThanOrEqualTo(44.0));
      }

      pressed.clear();
      await tester.tap(find.byKey(V3Keypad.digitKey(8)));
      await tester.tap(find.byKey(V3Keypad.digitKey(4)));
      await tester.tap(find.byKey(V3Keypad.decimalKey));
      await tester.tap(find.byKey(V3Keypad.digitKey(5)));
      await tester.tap(find.byKey(V3Keypad.backspaceKey));
      await tester.pump();

      expect(pressed, <String>['8', '4', '.', '5', 'back']);
      expect(find.bySemanticsLabel('Decimal point'), findsOneWidget);
      expect(find.bySemanticsLabel('Backspace'), findsOneWidget);
    });
  });

  group('V3AddFlow picker, Add sheet frame, discard guard, and legacy v2 hosting', () {
    testWidgets('opens picker with 4 types + Add again, hides Add again on Day one, and drag-closes cleanly', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final todayFixture = V3SpendFixtures.today();
      await withClock(Clock.fixed(todayFixture.now), () async {
        await tester.pumpWidget(_LiveExpensesHarness(fixture: todayFixture));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        expect(find.text('What are you adding?'), findsOneWidget);
        expect(find.text('Spend'), findsOneWidget);
        expect(find.text('Saving'), findsOneWidget);
        expect(find.text('Plan'), findsOneWidget);
        expect(find.text('To-do'), findsOneWidget);
        expect(find.text('Add again'), findsOneWidget);

        // Drag down to close picker without any discard prompt.
        await tester.drag(
          find.byKey(V3AddPickerSheet.sheetKey),
          const Offset(0, 140),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddPickerSheet.sheetKey), findsNothing);
        expect(find.text('DISCARD THIS?'), findsNothing);
      });

      // Day one (no spends) -> Add again section is hidden.
      final dayOneFixture = V3SpendFixtures.dayOne();
      await withClock(Clock.fixed(dayOneFixture.now), () async {
        await tester.pumpWidget(
          _LiveExpensesHarness(
            key: const ValueKey('day_one'),
            fixture: dayOneFixture,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        expect(find.text('What are you adding?'), findsOneWidget);
        expect(find.text('Add again'), findsNothing);
      });
    });

    testWidgets('Spend frame shows type icon + New spend · 1/2, back returns to picker, and Discard this? guards typed input', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = V3SpendFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(_LiveExpensesHarness(fixture: fixture));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        // Open Spend -> shared Add sheet frame with primary icon + New spend · 1/2.
        await tester.tap(find.byKey(V3AddType.spend.tileKey));
        await tester.pumpAndSettle();

        expect(find.text('New spend · 1/2'), findsOneWidget);
        expect(find.byType(V3PrimaryIcon), findsOneWidget);
        expect(find.text('How much?'), findsOneWidget);

        // Back chevron returns to the + picker.
        await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('What are you adding?'), findsOneWidget);

        // Re-open Spend; dragging down with nothing typed closes immediately (no Discard prompt).
        await tester.tap(find.byKey(V3AddType.spend.tileKey));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(V3AddSheetFrame.frameKey),
          const Offset(0, 140),
        );
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsNothing);
        expect(find.byKey(V3AddSheetFrame.frameKey), findsNothing);

        // Re-open Spend, type ₹84, and drag down -> asks "Discard this?".
        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddType.spend.tileKey));
        await tester.pumpAndSettle();

        // V3.16d: step 1 is taller, so the keys can sit below the fold.
        await tester.ensureVisible(find.byKey(V3Keypad.digitKey(8)));
        await tester.tap(find.byKey(V3Keypad.digitKey(8)));
        await tester.tap(find.byKey(V3Keypad.digitKey(4)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('How much?'));
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(V3AddSheetFrame.frameKey),
          const Offset(0, 140),
        );
        await tester.pumpAndSettle();

        expect(find.text('DISCARD THIS?'), findsOneWidget);

        // "Keep it" keeps the sheet open with ₹84 intact.
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsNothing);
        expect(find.text('New spend · 1/2'), findsOneWidget);
        expect(find.text('₹84'), findsOneWidget);

        // Grabber / close again -> "Discard" closes the sheet completely.
        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);

        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddSheetFrame.frameKey), findsNothing);
      });
    });

    testWidgets('Saving opens V3SavingSheet, Plan opens V3AddPlanFlow (V3.7g), To-do opens the v3 Add a to-do sheet with the discard guard', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = V3SpendFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(_LiveExpensesHarness(fixture: fixture));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        // 1. Saving -> v3 V3SavingSheet (V3.6c) with back-to-picker.
        await tester.tap(find.byKey(V3AddType.saving.tileKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3SavingSheet), findsOneWidget);
        expect(find.text('New SIP'), findsOneWidget);

        await tester.tap(find.byKey(V3SavingSheetShell.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('What are you adding?'), findsOneWidget);

        // 2. Plan -> v3 Add plan (V3.7g); back on its step 1 closes the sheet.
        await tester.tap(find.byKey(V3AddType.plan.tileKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddPlanFlow), findsOneWidget);
        expect(find.byType(AddFlow), findsNothing);
        expect(find.text('New plan'), findsOneWidget);

        await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddPlanFlow), findsNothing);

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();
        expect(find.text('What are you adding?'), findsOneWidget);

        // 3. To-do -> v3 Add a to-do (V3.8d) + Discard guard when text is typed.
        await tester.tap(find.byKey(V3AddType.todo.tileKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddTodoSheet), findsOneWidget);
        expect(find.byType(AddFlow), findsNothing);

        await tester.enterText(
          find.byKey(V3AddTodoSheet.fieldKey),
          'Buy coffee beans',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);

        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddTodoSheet), findsNothing);
      });
    });

    testWidgets('Add again opens prefilled with empty amount, omits Money left, saves spend with Undo toast, and guards duplicate same-day spend', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = V3SpendFixtures.today();
      late _RecordingExpenseController recorded;

      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          _LiveExpensesHarness(
            fixture: fixture,
            onReady: (c) => recorded = c,
          ),
        );
        await tester.pumpAndSettle();

        final initialCount = recorded.stored.length;

        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        // Tap the first repeatable spend row in "Add again".
        final firstRepeat = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('v3_add_again_row_'),
        );
        expect(firstRepeat, findsWidgets);
        await tester.tap(firstRepeat.first);
        await tester.pumpAndSettle();

        expect(find.byType(V3AddAgainSpendSheet), findsOneWidget);
        expect(find.text('Add again'), findsOneWidget);
        expect(find.text('Money left'), findsNothing);

        // Amount starts empty (₹0) and Save spend is disabled.
        expect(find.text('₹0'), findsOneWidget);
        final saveBtnDisabled = tester.widget<V3Button>(
          find.byKey(V3AddAgainSpendSheet.saveButtonKey),
        );
        expect(saveBtnDisabled.onPressed, isNull);
        expect(
          find.byKey(V3AddAgainSpendSheet.hintLineKey),
          findsOneWidget,
        );
        final hintWidget = tester.widget<Widget>(
          find.byKey(V3AddAgainSpendSheet.hintLineKey),
        );
        expect(hintWidget, isNotNull);
        expect(find.textContaining('Last time ₹'), findsOneWidget);

        // Type ₹910 via V3Keypad and save.
        await tester.tap(find.byKey(V3Keypad.digitKey(9)));
        await tester.tap(find.byKey(V3Keypad.digitKey(1)));
        await tester.tap(find.byKey(V3Keypad.digitKey(0)));
        await tester.pumpAndSettle();

        expect(find.text('₹910'), findsOneWidget);
        expect(find.text('Money left'), findsNothing);

        await tester.tap(find.byKey(V3AddAgainSpendSheet.saveButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(recorded.stored.length, initialCount + 1);
        expect(recorded.stored.first.amount, 910.0);
        expect(find.byType(V3AddAgainSpendSheet), findsNothing);
        expect(find.textContaining('Saved'), findsOneWidget);

        // Re-open Add again on the newly saved ₹910 spend and type 910 again today
        // -> triggers "ADDED ALREADY?" duplicate guard!
        await tester.tap(find.byKey(const ValueKey('test_open_v3_add')));
        await tester.pumpAndSettle();

        expect(find.text('Last ₹910'), findsOneWidget);
        await tester.tap(firstRepeat.first);
        await tester.pumpAndSettle();
        expect(find.text('Last time ₹910'), findsOneWidget);

        await tester.tap(find.byKey(V3Keypad.digitKey(9)));
        await tester.tap(find.byKey(V3Keypad.digitKey(1)));
        await tester.tap(find.byKey(V3Keypad.digitKey(0)));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3AddAgainSpendSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('ADDED ALREADY?'), findsOneWidget);
        expect(
          find.text('Same name, same amount. Add it again only if you paid twice.'),
          findsOneWidget,
        );

        // Tap "Don’t add" -> does not duplicate, shows "Not added. The first one stays."
        await tester.tap(find.byKey(V3SameSpendSheet.dontAddButtonKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(recorded.stored.length, initialCount + 1);
        expect(find.text('Not added. The first one stays.'), findsOneWidget);

        // Advance past 3.2s toast timer cleanly.
        await tester.pump(const Duration(milliseconds: 3500));
      });
    });
  });
}
