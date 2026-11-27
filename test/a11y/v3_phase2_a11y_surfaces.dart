// Phase 2 (V3.2l) accessibility & text-scale surface definitions for Cove v3
// Add flows, Spends pages, detail pages, and sheets.
//
// All v3 surfaces run in light mode (`modes: [Brightness.light]`) using
// `buildV3GoldenTheme()` and zero baseline skips.
import 'package:clock/clock.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'a11y_harness.dart';

Widget _wrapV3SheetSurface(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: wrapInAppShellConstraint(sheet),
        ),
      ],
    ),
  );
}

A11ySurface _v3Surface({
  required String id,
  required String title,
  required String category,
  required V3SpendFixture fixture,
  required Widget Function() build,
  Widget Function(Widget)? wrap,
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: fixture.providerOverrides,
    wrap: wrap,
    clock: Clock.fixed(fixture.now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
    afterPump: afterPump,
  );
}

List<A11ySurface> buildV3Phase2ScreenA11ySurfaces() {
  final today = V3SpendFixtures.today();
  final dayOne = V3SpendFixtures.dayOne();
  final missed = V3SpendFixtures.missedPayment();
  final over = V3SpendFixtures.overBudget();
  final monthEnd = V3SpendFixtures.monthEnd();

  final toitSpend = today.expenses.firstWhere((e) => e.id == 's35');
  final sepHeldTotals = monthEnd.snapshotForMonth('2026-09').totals;
  final celebrationData = BudgetHeldCelebrationData.fromTotals(
    totals: sepHeldTotals,
    hasPartner: true,
    partnerLabel: 'Ancy',
  );

  return <A11ySurface>[
    _v3Surface(
      id: 'v3_spends_page',
      title: 'V3SpendsPage (Today · Categories tab)',
      category: 'Screens',
      fixture: today,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_day_one',
      title: 'V3SpendsPage (Day one empty state)',
      category: 'Screens',
      fixture: dayOne,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_missed_payment',
      title: 'V3SpendsPage (Missed a payment)',
      category: 'Screens',
      fixture: missed,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_over_budget',
      title: 'V3SpendsPage (Over budget)',
      category: 'Screens',
      fixture: over,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_month_end',
      title: 'V3SpendsPage (Month end · 1 Nov)',
      category: 'Screens',
      fixture: monthEnd,
      build: () => const Scaffold(
        backgroundColor: V3Colors.bg,
        body: V3SpendsPage(
          enableAutoCelebration: false,
          hasBottomNav: false,
        ),
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_daily_tab',
      title: 'V3SpendsPage (Daily tab)',
      category: 'Screens',
      fixture: today,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.daily,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_all_tab',
      title: 'V3SpendsPage (All tab)',
      category: 'Screens',
      fixture: today,
      build: () => V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.all,
        onSelect: (_) {},
        onAdd: () {},
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spend_category_detail_page',
      title: 'V3SpendCategoryDetailPage (Eating out)',
      category: 'Screens',
      fixture: today,
      build: () => const V3SpendCategoryDetailPage(
        categoryLabel: 'Eating out',
        hasBottomNav: false,
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spend_detail_page',
      title: 'V3SpendDetailPage (Toit)',
      category: 'Screens',
      fixture: today,
      build: () => V3SpendDetailPage(
        expenseId: toitSpend.id,
        fallbackExpense: toitSpend,
        hasBottomNav: false,
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_spends_search_page',
      title: 'V3SpendsSearchPage ("auto")',
      category: 'Screens',
      fixture: today,
      build: () => const V3SpendsSearchPage(
        initialQuery: 'auto',
        autoFocus: false,
        hasBottomNav: false,
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3Surface(
      id: 'v3_budget_held_celebration_page',
      title: 'V3BudgetHeldCelebrationPage (September held)',
      category: 'Screens',
      fixture: monthEnd,
      build: () => V3BudgetHeldCelebrationPage(
        data: celebrationData,
        hasBottomNav: false,
      ),
      wrap: wrapInAppShellConstraint,
    ),
  ];
}

List<A11ySurface> buildV3Phase2SheetA11ySurfaces() {
  final today = V3SpendFixtures.today();
  final toitSpend = today.expenses.firstWhere((e) => e.id == 's35');
  final giftsSpend = today.expenses.firstWhere((e) => e.id == 's37');

  final header = V3HomeHeaderData(
    viewer: today.viewerAvatar,
    partner: today.partnerAvatar,
    currentUserId: V3SpendFixture.viewerUserId,
    partnerUserId: V3SpendFixture.partnerUserId,
  );

  return <A11ySurface>[
    _v3Surface(
      id: 'v3_day_spend_sheet',
      title: 'V3DaySpendSheet (Wed 21 Oct · Today)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3DaySpendSheet(
          date: DateTime(2026, 10, 21),
          onDismiss: () {},
          onAddSpend: () {},
          onTapSpend: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_edit_spend_sheet',
      title: 'V3EditSpendSheet (Toit details)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3EditSpendSheet(
          expense: toitSpend,
          onClose: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_edit_spend_amount_sheet',
      title: 'V3EditSpendSheet (Amount & Category)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3EditSpendSheet(
          expense: toitSpend,
          initialView: V3EditSpendView.amountAndCategory,
          onClose: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_edit_spend_note_sheet',
      title: 'V3EditSpendNoteSheet (Toit)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3EditSpendNoteSheet(
          initialTitle: 'Toit',
          initialNote: 'Friday drinks with Ria',
          category: 'Eating out',
          autofocus: false,
          onSubmit: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_delete_spend_sheet',
      title: 'V3DeleteSpendSheet (Toit)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3DeleteSpendSheet(
          expense: toitSpend,
          onConfirmDelete: () {},
          onKeepIt: () {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_spends_filter_sheet',
      title: 'V3SpendsFilterSheet',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SpendsFilterSheet(
          onDismiss: () {},
          onApply: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_spends_month_picker_sheet',
      title: 'V3SpendsMonthPickerSheet',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SpendsMonthPickerSheet(
          onDismiss: () {},
          onSelectMonth: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_budget_setup_sheet',
      title: 'V3BudgetSetupSheet',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        const V3BudgetSetupSheet(),
      ),
    ),
    _v3Surface(
      id: 'v3_discard_confirm_sheet',
      title: 'V3DiscardConfirmSheet',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3DiscardConfirmSheet(
          onDiscard: () {},
          onKeep: () {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_same_spend_sheet',
      title: 'V3SameSpendSheet (Added already?)',
      category: 'Sheets & Dialogs',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SameSpendSheet(
          existingSpend: giftsSpend,
          header: header,
          onAddAgain: () {},
          onDontAdd: () {},
        ),
      ),
    ),
  ];
}

List<A11ySurface> buildV3Phase2AddFlowA11ySurfaces() {
  final today = V3SpendFixtures.today();
  final namdharis = today.expenses.firstWhere((e) => e.id == 's38');

  return <A11ySurface>[
    _v3Surface(
      id: 'v3_add_picker_sheet',
      title: 'V3AddPickerSheet (+ Picker with Add again)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3AddPickerSheet(
          onSelectType: (_) {},
          onSelectRepeatSpend: (_) {},
          onDismiss: () {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_add_spend_step1_sheet',
      title: 'V3AddSpendStep1Sheet (How much? ₹842)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3AddSpendStep1Sheet(
          initialRawAmount: '842',
          initialCategory: 'Groceries',
          onBack: () {},
          onClose: () {},
          onNext: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_add_spend_step1_over_budget',
      title: 'V3AddSpendStep1Sheet (Takes month & category over budget)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3AddSpendStep1Sheet(
          initialRawAmount: '12420',
          initialCategory: 'Gifts',
          onBack: () {},
          onClose: () {},
          onNext: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_add_spend_step2_sheet',
      title: 'V3AddSpendStep2Sheet (Whose and how · ₹2,491 on Gifts)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3AddSpendStep2Sheet(
          step1Draft: const V3SpendStep1Draft(
            rawAmount: '2491',
            amount: 2491,
            category: 'Gifts',
          ),
          initialStep2Draft: V3SpendStep2Draft(
            whose: V3SpendWhose.both,
            paymentMethod: V3SpendPaymentMethod.upi,
            when: today.now,
            note: 'Diwali gifts for Amma, Appa',
          ),
          onBack: () {},
          onClose: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_spend_when_picker_sheet',
      title: 'V3SpendWhenPickerSheet (Day strip & time wheels)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SpendWhenPickerSheet(
          initialDateTime: today.now,
          now: today.now,
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_spend_when_calendar_sheet',
      title: 'V3SpendWhenPickerSheet (Pick a date calendar)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SpendWhenPickerSheet(
          initialDateTime: today.now,
          now: today.now,
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
      afterPump: (tester) async {
        await tester.tap(find.byKey(V3SpendWhenPickerSheet.pickDateButtonKey));
        await tester.pumpAndSettle();
      },
    ),
    _v3Surface(
      id: 'v3_spend_note_sheet',
      title: 'V3SpendNoteSheet (Add a note + Recent)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3SpendNoteSheet(
          initialNote: 'Namdhari’s',
          category: 'Groceries',
          autofocus: false,
          onSubmit: (_) {},
        ),
      ),
    ),
    _v3Surface(
      id: 'v3_add_again_spend_sheet',
      title: 'V3AddAgainSpendSheet (Namdhari’s)',
      category: 'Add Flow',
      fixture: today,
      build: () => _wrapV3SheetSurface(
        V3AddAgainSpendSheet(
          sourceExpense: namdharis,
          initialRawAmount: '2640',
          onBack: () {},
          onClose: () {},
        ),
      ),
    ),
  ];
}
