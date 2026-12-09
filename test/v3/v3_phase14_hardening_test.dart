// V3.14j: Phase 14 hardening.
//
// Item 2, the coverage sweep (changes 27 and 34). Every item the app lists
// opens as a sheet over its page (no pushed page), its view is read only,
// the pencil turns the same sheet into the form, Cancel and Save land on the
// view, Delete sits at the end of Edit and not on the view, and Delete asks
// once (with Undo, none for a paper).
// - The walk below drives the kinds a fixture can open (spend, category,
//   bill, subscription, loan, goal, saving, holding, card, account, habit,
//   routine, plan) through one shared check.
// - The kinds whose sheet needs a live database (income, paper, mood day,
//   to-do) and every Save, Delete and Undo that writes are proven by named
//   tests against SQLite; `_proofs` lists them and the sweep fails if one is
//   renamed or removed.
// - Exceptions (decisions, listed in build/reports/V3.14j.md): a holding has
//   no Delete (it is the sum of its SIPs and savings, each with its own); a
//   mood day has no Delete (V3.14c: not built here); a paper's Delete has no
//   Undo; a plan's Delete is "Cancel plan", and its view keeps Cancel plan
//   (Figma 692:35666).
//
// Item 2, the second guard: no confirm, picker or small choice in lib/v3 is
// a bottom sheet any more. Every `V3Sheet.show` left is on an allow list
// with its reason (item views, edit forms, multi-step adds, filters).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';
import 'item_sheet_harness.dart';
import 'saving_sheet_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart' show kTimePageNow;
import 'time/time_sheets_harness.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  required List<Override> overrides,
  DateTime? now,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 852)
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  Future<void> run() async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  if (now == null) {
    await run();
  } else {
    await withClock(Clock.fixed(now), run);
  }
}

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byKey(V3ItemSheet.sheetKey), matching: f);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// One item kind the walk opens from a fixture.
class _Case {
  final String kind;
  final Widget home;
  final List<Override> Function() overrides;
  final Key pencil;
  final String editTitle;

  /// Taps that open the sheet from [home] (a launcher button).
  final Finder? open;

  /// The form's delete when it is not a [V3DeleteLink] (a plan's Cancel plan).
  final Finder? delete;

  /// No Delete in the form (a holding: see the header).
  final bool noDelete;

  /// Save writes through a fake: the walk also saves.
  final bool saves;

  /// Delete first reads the database (an account's links): its pop-up is
  /// proven by the live test in `_proofs`, the walk checks its place.
  final bool confirmNeedsDb;
  final DateTime? now;

  const _Case(
    this.kind, {
    required this.home,
    required this.overrides,
    required this.pencil,
    required this.editTitle,
    this.open,
    this.delete,
    this.noDelete = false,
    this.saves = false,
    this.confirmNeedsDb = false,
    this.now,
  });
}

/// The walk: the same checks for every kind.
Future<void> _walk(WidgetTester tester, _Case c) async {
  await _pump(tester, home: c.home, overrides: c.overrides(), now: c.now);
  if (c.open != null) await _tap(tester, c.open!);

  // A sheet over its page, on a dialog route: no page was pushed.
  expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget, reason: c.kind);
  final sheetCtx = tester.element(find.byType(V3ItemSheet));
  final route = ModalRoute.of(sheetCtx);
  expect(route, isNot(isA<PageRoute<dynamic>>()), reason: c.kind);
  expect(Navigator.of(sheetCtx).canPop(), isTrue, reason: c.kind);
  final state = tester.state<V3ItemSheetState>(find.byType(V3ItemSheet));
  expect(state.editing, isFalse);

  // The view is read only: no field, no Delete.
  expect(_inSheet(find.byType(EditableText)), findsNothing, reason: c.kind);
  expect(_inSheet(find.byType(V3DeleteLink)), findsNothing, reason: c.kind);
  expect(find.byKey(V3ItemSheet.saveKey), findsNothing, reason: c.kind);

  // The pencil turns the same sheet into the form.
  await _tap(tester, find.byKey(c.pencil));
  expect(
    tester.state<V3ItemSheetState>(find.byType(V3ItemSheet)),
    same(state),
    reason: '${c.kind}: the same sheet, no second route',
  );
  expect(state.editing, isTrue);
  expect(find.byType(V3ItemSheet), findsOneWidget);
  expect(
    tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
    c.editTitle,
    reason: c.kind,
  );

  if (!c.noDelete) {
    // Delete is the last thing in the form.
    final del = c.delete ?? _inSheet(find.byType(V3DeleteLink)).last;
    if (del.evaluate().isEmpty) {
      // A tall form builds lazily: scroll to its end.
      await tester.scrollUntilVisible(
        del,
        300,
        scrollable: _inSheet(
          find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        ).first,
      );
    }
    await tester.ensureVisible(del);
    await tester.pumpAndSettle();
    final delTop = tester.getTopLeft(del).dy;
    for (final f in [
      _inSheet(find.byType(EditableText)),
      _inSheet(find.byType(V3Chip)),
      _inSheet(find.byType(V3DeleteLink)),
    ]) {
      for (final e in f.evaluate()) {
        final box = e.renderObject as RenderBox?;
        if (box == null || !box.hasSize || !box.attached) continue;
        final top = box.localToGlobal(Offset.zero).dy;
        expect(
          top,
          lessThanOrEqualTo(delTop + 0.5),
          reason: '${c.kind}: Delete is last',
        );
      }
    }

    // Delete asks once, as a pop-up; back keeps the form. (A category's
    // pop-up also asks where its spends go; an account with links offers
    // Stop tracking instead.)
    if (!c.confirmNeedsDb) {
      await _tap(tester, del);
      expect(find.byKey(V3Popup.cardKey), findsOneWidget, reason: c.kind);
      final popupRoute = ModalRoute.of(
        tester.element(find.byKey(V3Popup.cardKey)),
      );
      expect(popupRoute, isA<PopupRoute<dynamic>>(), reason: c.kind);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3Popup.cardKey), findsNothing);
      expect(state.editing, isTrue, reason: '${c.kind}: No keeps the form');
    }
  }

  // Cancel (nothing changed) lands on the view without a confirm.
  await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
  expect(find.text('DISCARD THIS?'), findsNothing);
  expect(state.editing, isFalse, reason: '${c.kind}: Cancel lands on the view');
  expect(_inSheet(find.byType(V3DeleteLink)), findsNothing);

  if (c.saves) {
    await _tap(tester, find.byKey(c.pencil));
    await _tap(tester, find.byKey(V3ItemSheet.saveKey));
    expect(state.editing, isFalse, reason: '${c.kind}: Save lands on the view');
    expect(find.byType(V3ItemSheet), findsOneWidget);
  }
  expect(tester.takeException(), isNull);
}

/// Save, Delete and Undo that write, and the kinds that need a database,
/// proven by these tests (file, test name fragment).
const Map<String, List<(String, String)>> _proofs = {
  'spend': [
    ('test/v3/v3_spend_detail_edit_delete_test.dart', 'Saved changes'),
    ('test/v3/v3_spend_detail_edit_delete_test.dart', 'Undo'),
  ],
  'category': [
    ('test/v3/v3_category_edit_page_test.dart', 'Undo'),
    ('test/v3/v3_phase14_hardening_test.dart', 'category: Save from the view'),
  ],
  'bill': [('test/v3/v3_bill_sheets_test.dart', 'V3.14d')],
  'subscription': [('test/v3/v3_14d_item_sheets_test.dart', 'subscription')],
  'loan': [('test/v3/v3_loan_sheet_test.dart', 'V3.14d')],
  'income': [('test/v3/v3_income_sheets_test.dart', 'V3.14d')],
  'goal': [('test/v3/v3_14e_saving_sheets_test.dart', 'Undo')],
  'saving': [('test/v3/v3_saving_edit_delete_test.dart', 'Undo')],
  'holding': [('test/v3/v3_14e_saving_sheets_test.dart', 'Mutual funds')],
  'paper': [('test/v3/v3_documents_pages_test.dart', 'no Undo')],
  'habit': [('test/v3/v3_14f_time_item_sheets_test.dart', 'Undo')],
  'routine': [('test/v3/v3_14f_time_item_sheets_test.dart', 'Undo')],
  'plan': [('test/v3/v3_14f_time_item_sheets_test.dart', 'Undo restores')],
  'card': [('test/v3/v3_accounts_pages_test.dart', 'V3.14e')],
  'account': [('test/v3/v3_accounts_pages_test.dart', 'V3.14e')],
  'mood day': [('test/v3/v3_mood_test.dart', 'V3.14c')],
  'to-do': [('test/v3/v3_todo_page_test.dart', 'delete with Undo')],
};

/// Every `V3Sheet.show` left in lib/v3, by `file::class or function`, and
/// why it stays a bottom sheet.
const Map<String, String> _sheetAllow = {
  // Item views.
  'lib/v3/widgets/v3_item_sheet.dart::V3ItemSheet': 'item view and its form',
  'lib/v3/spends/v3_day_spend_sheet.dart::V3DaySpendSheet':
      'item view: a day and its spends',
  'lib/v3/reports/v3_month_report_sheet.dart::V3MonthReportSheet':
      'item view: a month\'s report',
  // Edit forms (several fields, or one field with the keyboard).
  'lib/v3/accounts/v3_account_sheets.dart::V3AccountSheet': 'edit form',
  'lib/v3/bills/v3_bill_sheets.dart::V3BillSheet': 'edit form (add, edit)',
  'lib/v3/income/v3_income_sheets.dart::V3EditOneTimeIncomeSheet': 'edit form',
  'lib/v3/income/v3_income_sheets.dart::V3EditSalarySheet': 'edit form',
  'lib/v3/loans/v3_loan_sheet.dart::V3LoanSheet': 'edit form (add, edit)',
  'lib/v3/savings/v3_saving_sheets.dart::V3GoalSheet': 'edit form (add, edit)',
  'lib/v3/savings/v3_saving_sheets.dart::V3SavingSheet': 'edit form',
  'lib/v3/spends/v3_category_form.dart::V3CategoryEdit': 'edit form',
  'lib/v3/spends/v3_budget_setup_sheet.dart::V3BudgetSetupSheet': 'edit form',
  'lib/v3/time/habits/v3_habit_form.dart::V3HabitForm': 'edit form',
  'lib/v3/time/routines/v3_routine_form.dart::V3RoutineForm': 'edit form',
  'lib/v3/more/profile/v3_profile_sheets.dart::V3EditProfileSheet': 'edit form',
  'lib/v3/documents/v3_documents_page.dart::V3EditFoldersSheet':
      'edit form: rename and order folders',
  'lib/v3/loans/v3_loan_detail_sheets.dart::V3LoanTextFieldSheet':
      'one-field edit form with the keyboard',
  'lib/v3/loans/v3_loan_detail_sheets.dart::V3LoanAmountFieldSheet':
      'one-field edit form with the keypad',
  'lib/v3/loans/v3_loan_detail_sheets.dart::V3LoanInterestSheet':
      'edit form: the rate typed with the keypad',
  'lib/v3/savings/v3_saving_pickers.dart::V3SavingTextInputSheet':
      'one-field edit form with the keyboard',
  'lib/v3/savings/v3_saving_pickers.dart::V3SavingAmountInputSheet':
      'one-field edit form with the keypad',
  'lib/v3/savings/v3_saving_pickers.dart::V3SavingFolioSheet':
      'one-field edit form with the keyboard',
  'lib/v3/income/v3_income_pickers.dart::V3IncomeNoteSheet':
      'one-field edit form with the keyboard',
  'lib/v3/documents/v3_documents_common.dart::V3PaperTextSheet':
      'one-field edit form with the keyboard',
  'lib/v3/add/v3_spend_note_sheet.dart::V3SpendNoteSheet':
      'one-field edit form with the keyboard',
  'lib/v3/add/v3_spend_category_tiles.dart::V3SpendCategoryMoreSheet':
      'list of every category: the frame draws a sheet (692:19155, V3.16d)',
  'lib/v3/spends/v3_edit_spend_sheet.dart::V3EditSpendNoteSheet':
      'one-field edit form with the keyboard',
  // Multi-step adds and flows.
  'lib/v3/add/v3_add_picker_sheet.dart::V3AddFlow': 'multi-step add',
  'lib/v3/accounts/v3_account_sheets.dart::openAddAccount': 'multi-step add',
  'lib/v3/income/v3_income_sheets.dart::V3AddIncomeSheet': 'multi-step add',
  'lib/v3/more/v3_add_todo_sheet.dart::V3AddTodoSheet': 'add form',
  'lib/v3/documents/v3_add_paper_sheet.dart::V3AddPaperSheet': 'multi-step add',
  'lib/v3/time/add_plan/v3_add_plan_flow.dart::V3AddPlanFlow': 'multi-step add',
  'lib/v3/savings/v3_bring_in_sheet.dart::openBringInFlow': 'multi-step add',
  'lib/v3/savings/v3_update_values_sheet.dart::openUpdateValuesSheet':
      'flow: a value per holding',
  'lib/v3/savings/v3_did_you_put_it_in_sheet.dart::openDidYouPutItInSheet':
      'flow: amount, then where it came from',
  'lib/v3/commitments/v3_did_you_pay_sheet.dart::openDidYouPaySheet':
      'flow: amount, then how it was paid',
  'lib/v3/loans/v3_mark_loans_closed_sheet.dart::openMarkLoansClosedSheet':
      'flow: tick several loans',
  'lib/v3/accounts/v3_statement_check_sheet.dart::openStatementCheckSheet':
      'flow: a statement checked against its spends',
  'lib/v3/income/v3_give_it_a_job_sheet.dart::V3GiveItAJobSheet':
      'flow: share pay between goals',
  'lib/v3/time/handover/v3_hand_over_sheet.dart::V3HandOverSheet':
      'flow: hand a routine over',
  'lib/v3/home/v3_home_edit_sheets.dart::V3AddWidgetSheet':
      'Edit Home: a gallery of live widget previews',
  'lib/v3/more/mood/v3_mood_sheets.dart::V3MoodVoiceSheet':
      'a voice note player',
  // Filters.
  'lib/v3/spends/v3_spends_filter_sheet.dart::V3SpendsFilterSheet': 'filter',
  // Debug-only placeholders (never in a release build) and the gallery.
  'lib/v3/savings/v3_savings_page.dart::_V3SavingsPageState':
      'debug-only placeholder',
  'lib/v3/savings/v3_goal_view.dart::_V3GoalViewState':
      'debug-only placeholder',
  'lib/v3/savings/v3_holding_view.dart::_V3HoldingViewState':
      'debug-only placeholder',
  'lib/v3/gallery/v3_gallery_screen.dart::_V3GalleryScreenState':
      'developer gallery',
};

/// `file::enclosing class or top-level function` of every `V3Sheet.show`.
List<String> _sheetCallSites() {
  final out = <String>[];
  final decl = RegExp(
    r'^(?:(?:abstract|final|sealed|base)\s+)*class\s+(\w+)|'
    r'^(?:Future|void)\S*\s+(\w+)\(',
  );
  for (final f in Directory('lib/v3').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    if (f.path.endsWith('widgets/v3_sheet.dart')) continue;
    var owner = '';
    for (final line in f.readAsLinesSync()) {
      final m = decl.firstMatch(line);
      if (m != null) owner = m.group(1) ?? m.group(2)!;
      final t = line.trimLeft();
      if (t.startsWith('//')) continue;
      if (line.contains('V3Sheet.show')) out.add('${f.path}::$owner');
    }
  }
  return out;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('coverage sweep: every item opens as a sheet, view then edit', () {
    final commitments = V3CommitmentFixtures.today();
    final savings = V3SavingsFixtures.today();
    final accounts = V3AccountFixtures.today();
    final cases = <_Case>[
      _Case(
        'spend',
        home: spendSheetHost('s1'),
        overrides: () => V3SpendFixtures.today().providerOverrides(),
        pencil: V3SpendSheet.editButtonKey,
        editTitle: 'Edit spend',
      ),
      _Case(
        'category',
        home: ItemSheetHost(
          page: V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
        ),
        overrides: () => [
          ...V3SpendFixtures.today().providerOverrides(),
          v3CategoryEditorProvider.overrideWith((ref) => _Editor(ref)),
        ],
        pencil: V3ItemSheet.editKey,
        editTitle: 'Edit category',
      ),
      _Case(
        'bill',
        home: billSheetHost(
          commitments.subscriptions.firstWhere((s) => s.id == 'u9'),
        ),
        overrides: commitments.providerOverrides,
        pencil: V3BillItem.editKey,
        editTitle: 'Edit bill',
        now: commitments.now,
      ),
      _Case(
        'subscription',
        home: billSheetHost(
          commitments.subscriptions.firstWhere((s) => s.id == 'u13'),
        ),
        overrides: commitments.providerOverrides,
        pencil: V3BillItem.editKey,
        editTitle: 'Edit subscription',
        now: commitments.now,
      ),
      _Case(
        'loan',
        home: loanSheetHost('e1'),
        overrides: commitments.providerOverrides,
        pencil: V3LoanView.editButtonKey,
        editTitle: 'Edit loan',
        delete: find.byKey(V3LoanSheet.deleteButtonKey),
        now: commitments.now,
      ),
      _Case(
        'goal',
        home: goalSheetHost(V3SavingsFixture.giftGoalId),
        // A goal with put-ins offers Close, not Delete: this one has none.
        overrides: () => V3SavingsFixtures.goalsOnly().providerOverrides(),
        pencil: V3GoalView.editKey,
        editTitle: 'Edit goal',
        delete: find.byKey(V3GoalSheet.deleteButtonKey),
        now: savings.now,
      ),
      _Case(
        'saving',
        home: ItemSheetHost(
          page: V3SavingItem.pageById(
            V3SavingsFixture.emergencySipId,
            name: 'Emergency fund',
          ),
        ),
        overrides: () => V3SavingsFixtures.today().providerOverrides(),
        pencil: V3SavingDetailSheet.editButtonKey,
        editTitle: 'Edit SIP',
        now: savings.now,
      ),
      _Case(
        'holding',
        home: holdingSheetHost('mutual_funds', name: 'Mutual funds'),
        overrides: () => V3SavingsFixtures.today().providerOverrides(),
        pencil: V3HoldingView.editKey,
        editTitle: 'Edit Mutual funds',
        noDelete: true,
        now: savings.now,
      ),
      _Case(
        'card',
        home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        overrides: accounts.providerOverrides,
        pencil: V3CardView.editButtonKey,
        editTitle: 'Edit card',
        confirmNeedsDb: true,
        now: accounts.now,
      ),
      _Case(
        'account',
        home: bankSheetHost(V3AccountFixture.bank7781Id),
        overrides: accounts.providerOverrides,
        pencil: V3BankAccountView.editButtonKey,
        editTitle: 'Edit account',
        confirmNeedsDb: true,
        now: accounts.now,
      ),
      _Case(
        'habit',
        home: habitSheetHost('h_walk', name: 'Morning walk'),
        overrides: () => habitsOverrides(writer: FakeHabitWriter()),
        pencil: V3HabitView.editKey,
        editTitle: 'Edit habit',
        saves: true,
        now: kTimePageNow,
      ),
      _Case(
        'routine',
        home: TimeSheetLauncher(
          open: (c) =>
              V3RoutineSheet.show(c, routineEventId: 're_walk', fromList: true),
        ),
        open: find.byKey(TimeSheetLauncher.openKey),
        overrides: () => routinesOverrides(writer: FakeRoutineWriter()),
        pencil: V3RoutineSheet.editKey,
        editTitle: 'Edit routine',
        saves: true,
        now: kTimePageNow,
      ),
      _Case(
        'plan',
        home: TimeSheetLauncher(
          open: (c) => V3PlanSheet.show(c, planId: 'plan_call_amma'),
        ),
        open: find.byKey(TimeSheetLauncher.openKey),
        overrides: () => timeSheetOverrides(writer: FakeTimeSheetWriter()),
        pencil: V3PlanSheet.editKey,
        editTitle: 'Edit plan',
        delete: find.byKey(V3EditPlanForm.cancelPlanKey),
        saves: true,
        now: kTimePageNow,
      ),
    ];
    for (final c in cases) {
      testWidgets(c.kind, (tester) => _walk(tester, c));
    }

    test('every kind in the item list is walked here or proven by name', () {
      const kinds = [
        'spend',
        'category',
        'bill',
        'subscription',
        'loan',
        'income',
        'goal',
        'saving',
        'holding',
        'paper',
        'habit',
        'routine',
        'plan',
        'card',
        'account',
        'mood day',
        'to-do',
      ];
      final walked = {for (final c in cases) c.kind};
      for (final k in kinds) {
        expect(_proofs.containsKey(k) || walked.contains(k), isTrue, reason: k);
        for (final (file, name) in _proofs[k] ?? const <(String, String)>[]) {
          final src = File(file).readAsStringSync();
          final names = RegExp(
            r"(?:testWidgets|test|_testPage)\(\s*'([^']*)'",
          ).allMatches(src).map((m) => m.group(1)!).join('\n');
          expect(
            names.contains(name) || src.contains(name),
            isTrue,
            reason: '$k: $file has no test "$name"',
          );
        }
      }
    });

    test(
      'every item kind has a V3ItemPage factory, opened with V3ItemSheet',
      () {
        final factories = {
          'spend': 'lib/v3/spends/v3_spend_sheet.dart',
          'category': 'lib/v3/spends/v3_spend_category_sheet.dart',
          'bill, subscription': 'lib/v3/bills/v3_bill_item_sheet.dart',
          'loan': 'lib/v3/loans/v3_loan_view.dart',
          'income': 'lib/v3/income/v3_income_item_sheet.dart',
          'goal': 'lib/v3/savings/v3_goal_view.dart',
          'saving': 'lib/v3/savings/v3_saving_detail_sheet.dart',
          'holding': 'lib/v3/savings/v3_holding_view.dart',
          'paper': 'lib/v3/documents/v3_paper_item_sheet.dart',
          'habit': 'lib/v3/time/habits/v3_habit_view.dart',
          'routine': 'lib/v3/time/sheets/v3_routine_sheet.dart',
          'plan': 'lib/v3/time/sheets/v3_plan_sheet.dart',
          'card, account': 'lib/v3/accounts/v3_account_item_sheet.dart',
          'mood day': 'lib/v3/more/mood/v3_mood_day_sheet.dart',
          'to-do': 'lib/v3/more/v3_todo_sheets.dart',
        };
        for (final e in factories.entries) {
          expect(
            File(e.value).readAsStringSync(),
            contains('V3ItemPage('),
            reason: e.key,
          );
        }
      },
    );

    test('no item page is pushed as a route any more', () {
      final pages = RegExp(
        r'\b(V3SpendDetailPage|V3SpendCategoryDetailPage|V3LoanPage|'
        r'V3GoalPage|V3SavingKindPage|V3PaperPage|V3CardPage|'
        r'V3BankAccountPage|V3HabitPage)\b',
      );
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final line in f.readAsLinesSync()) {
          final t = line.trimLeft();
          if (t.startsWith('//')) continue; // "Was `V3PaperPage`." notes
          if (pages.hasMatch(line)) hits.add(f.path);
        }
      }
      expect(hits, isEmpty);
    });

    test('the to-do opens as an item sheet; its Delete asks first', () {
      final page = File('lib/v3/more/v3_todo_page.dart').readAsStringSync();
      expect(page, contains('V3ItemSheet.show('));
      expect(page, isNot(contains('V3TodoItemSheet.show(')));
      final sheet = File('lib/v3/more/v3_todo_sheets.dart').readAsStringSync();
      expect(sheet, contains('kind: V3DeleteKind.todo'));
    });
  });

  group('category: Save from the view', () {
    testWidgets('category: Save from the view\'s pencil lands on the view', (
      tester,
    ) async {
      await _pump(
        tester,
        home: ItemSheetHost(
          page: V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
        ),
        overrides: [
          ...V3SpendFixtures.today().providerOverrides(),
          v3CategoryEditorProvider.overrideWith((ref) => _Editor(ref)),
        ],
      );
      final state = tester.state<V3ItemSheetState>(find.byType(V3ItemSheet));
      await _tap(tester, find.byKey(V3ItemSheet.editKey));
      await tester.enterText(find.byKey(V3CategoryForm.nameKey), 'Dining out');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(state.editing, isFalse);
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3ItemSheet.cancelKey), findsNothing);
    });
  });

  group('no confirm, picker or small choice is a bottom sheet', () {
    test('lib/v3 never calls showModalBottomSheet or showBottomSheet', () {
      final hits = <String>[];
      for (final f in Directory('lib/v3').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        if (RegExp(r'\bshow(Modal)?BottomSheet\b').hasMatch(src)) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty);
    });

    test('every V3Sheet.show left is on the allow list, with its reason', () {
      final sites = _sheetCallSites();
      expect(sites.length, greaterThan(30));
      final unknown = {
        for (final s in sites)
          if (!_sheetAllow.containsKey(s)) s,
      };
      expect(
        unknown,
        isEmpty,
        reason:
            'a confirm, picker or small choice is a V3Popup; an item '
            'view, edit form, multi-step add or filter goes on _sheetAllow',
      );
      // The list stays honest: every entry still exists.
      final stale = [
        for (final k in _sheetAllow.keys)
          if (!sites.contains(k)) k,
      ];
      expect(stale, isEmpty);
    });

    test('the confirms, pickers and choices moved in Phase 14 are pop-ups', () {
      const popups = {
        'lib/v3/widgets/v3_delete_confirm.dart': 'V3Popup.show',
        'lib/v3/widgets/v3_picker.dart': 'V3Popup.show',
        'lib/v3/documents/v3_documents_common.dart': 'V3Popup.show<int>',
        'lib/v3/add/v3_same_spend_sheet.dart': 'V3Popup.show',
        'lib/v3/add/v3_spend_when_picker_sheet.dart': 'V3Popup.show',
        'lib/v3/home/widgets/habit_streak_sheet.dart': 'V3Popup.show',
        'lib/v3/home/v3_home_edit_sheets.dart': 'V3Popup.show<void>',
        'lib/v3/loans/v3_loan_pickers.dart': 'V3Popup.show<String>',
        'lib/v3/loans/v3_loan_detail_sheets.dart':
            'V3Popup.show<CommitmentMarkedHow>',
        'lib/v3/savings/v3_saving_pickers.dart': 'V3Popup.show<({bool',
        'lib/v3/income/v3_income_pickers.dart': 'V3Popup.show<DateTime>',
        'lib/v3/time/add_plan/v3_pick_a_day_sheet.dart': 'V3Popup.show',
      };
      for (final e in popups.entries) {
        expect(
          File(e.key).readAsStringSync(),
          contains(e.value),
          reason: e.key,
        );
      }
    });
  });
}

/// A category editor whose Save only records it (no database).
class _Editor extends V3CategoryEditor {
  _Editor(super.ref);

  @override
  Future<V3CategoryUndo> edit(
    String label, {
    required String name,
    required V3CategorySwatch swatch,
    required double? budget,
  }) async => V3CategoryUndo(() async {});

  @override
  Future<V3CategoryUsage> usage(String label) async =>
      const V3CategoryUsage(spends: 9);
}
