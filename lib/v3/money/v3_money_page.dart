import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/add/add_draft.dart';
import '../../features/add/add_flow.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../bills/v3_bill_sheets.dart';
import '../bills/v3_bills_page.dart';
import '../charts/v3_split_bars.dart';
import '../commitments/commitment_backfill.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../income/v3_income_page.dart';
import '../income/v3_income_sheets.dart';
import '../loans/v3_loan_sheet.dart';
import '../loans/v3_loans_page.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_spends_month_picker_sheet.dart';
import '../spends/v3_spends_page.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'money_maths.dart';
import 'money_providers.dart';
import 'money_sources.dart';

/// Cove v3 Money overview and Day-one Money page (`V3.3e`; Figma `486:12083`
/// `Cove · Money`, `486:35677` `Cove · Money · Day one (Mon 1 Jun)`, and
/// `docs/cove-v2-handoff/03-prototype/src/{wave1.js,wave4.js}`).
///
/// - **Header (`486:12084`)**: `"Money"` (`V3Text.pageTitle`) with the `V3.2j`
///   month pill (`"October ⌄"`, omitted on Day one `486:35678`), driving every
///   month-scoped figure on the page.
/// - **Income block (`486:12092`)**: `"INCOME >"` caps label (opens
///   [V3IncomePage] from `V3.3d`), `"PAYDAY IN"` + `"11 days"` on the right,
///   the hero amount in full Indian grouping ([CoveAmount]), the count line,
///   and [V3SplitBars] (`Left`, `Saved`, `Others`, `Loans`, `Bills` from
///   `V3.3b`). `Saved` is omitted while [v3MoneySavingsSourceProvider] returns
///   `"no data"` (until Phase 6), closing up the staircase to four bars.
/// - **Expenses block (`486:12207`)**: `"EXPENSES"` caps label, full
///   Indian-grouped hero amount, and three cumulative share rows on the right
///   (`BILLS`, `LOANS`, `OTHER`) with `2dp` bars and largest-remainder percents.
///   Tapping opens [V3SpendsPage].
/// - **Status cards (`486:12274`)**: `2×2` white `r14` grid powered by the Home
///   widgets' providers ([v3SpentWidgetDataProvider], [v3BillsWidgetDataProvider],
///   [v3LoanFreeWidgetDataProvider]) on the current month so every number
///   equals Home:
///   1. `"LEFT TO SPEND"` (`"runs out 27 Oct"` / `"ran out 27 Oct"` in `burnt`,
///      tap opens [V3SpendsPage]).
///   2. `"BILLS LEFT"` (amount left + next bill with day, tap opens
///      [V3BillsPage]).
///   3. `"LOAN-FREE IN"` (month & year + `"34 EMIs to go"`, tap opens
///      [V3LoansPage]).
///   4. `"SAVED SO FAR"` (`+₹19K this month` with green `up` arrow — omitted
///      until Phase 6 supplies savings data, letting the grid reflow cleanly to
///      three cards).
/// - **Day one (`486:35677`)**: `"One look at your month"`, `"Add your pay and
///   what goes out. Cove shows where it all goes."`, `"START HERE"` with
///   `"Add your income"` (opens New income), `"Add your bills"` (opens v2 add
///   bill flow until Phase 4), and `"Add your loans"` (opens v2 add EMI flow
///   until Phase 4), plus `"Skip any step. Nothing locks."` Rows hide one by
///   one as their data appears; when all three have data the page shows the
///   normal overview. No illustration artwork is used anywhere on this page.
class V3MoneyPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_money_page');
  static const ValueKey<String> monthPillKey =
      ValueKey<String>('v3_money_month_pill');
  static const ValueKey<String> incomeBlockKey =
      ValueKey<String>('v3_money_income_block');
  static const ValueKey<String> incomeHeroAmountKey =
      ValueKey<String>('v3_money_income_hero_amount');
  static const ValueKey<String> paydayBlockKey =
      ValueKey<String>('v3_money_payday_block');
  static const ValueKey<String> incomeSplitBarsKey =
      ValueKey<String>('v3_money_income_split_bars');
  static const ValueKey<String> expensesBlockKey =
      ValueKey<String>('v3_money_expenses_block');
  static const ValueKey<String> expensesHeroAmountKey =
      ValueKey<String>('v3_money_expenses_hero_amount');
  static const ValueKey<String> statusCardsGridKey =
      ValueKey<String>('v3_money_status_cards_grid');
  static const ValueKey<String> leftToSpendCardKey =
      ValueKey<String>('v3_money_card_left_to_spend');
  static const ValueKey<String> billsLeftCardKey =
      ValueKey<String>('v3_money_card_bills_left');
  static const ValueKey<String> loanFreeCardKey =
      ValueKey<String>('v3_money_card_loan_free');
  static const ValueKey<String> savedSoFarCardKey =
      ValueKey<String>('v3_money_card_saved_so_far');
  static const ValueKey<String> dayOneBodyKey =
      ValueKey<String>('v3_money_day_one_body');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_money_day_one_step_$stepNumber');

  static ValueKey<String> expenseShareRowKey(String label) =>
      ValueKey<String>('v3_money_expense_share_${label.toLowerCase()}');

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final VoidCallback? onOpenIncome;
  final VoidCallback? onOpenSpends;
  final VoidCallback? onOpenBills;
  final VoidCallback? onOpenLoans;
  final VoidCallback? onOpenSavings;
  final VoidCallback? onOpenAddIncome;
  final VoidCallback? onOpenAddBill;
  final VoidCallback? onOpenAddLoan;

  const V3MoneyPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
    this.onOpenIncome,
    this.onOpenSpends,
    this.onOpenBills,
    this.onOpenLoans,
    this.onOpenSavings,
    this.onOpenAddIncome,
    this.onOpenAddBill,
    this.onOpenAddLoan,
  });

  @override
  ConsumerState<V3MoneyPage> createState() => _V3MoneyPageState();
}

class _V3MoneyPageState extends ConsumerState<V3MoneyPage> {
  final ScrollController _fallbackScrollController = ScrollController();
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  @override
  void dispose() {
    _fallbackScrollController.dispose();
    super.dispose();
  }

  void _scrollToTopNow() {
    final controller = _effectiveScrollController;
    if (controller.hasClients && controller.offset > 0.0) {
      controller.jumpTo(0.0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final postController = _effectiveScrollController;
      if (postController.hasClients && postController.offset > 0.0) {
        postController.jumpTo(0.0);
      }
    });
  }

  void _scrollToTop(BuildContext context) {
    final controller = _effectiveScrollController;
    if (!controller.hasClients || controller.offset <= 0.0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0.0);
    } else {
      controller.animateTo(
        0.0,
        duration: V3Motion.quick,
        curve: V3Motion.easing,
      );
    }
  }

  Future<void> _openMonthPicker(BuildContext context) async {
    final picked = await V3SpendsMonthPickerSheet.show(context: context);
    if (picked == null || !mounted) return;
    if (picked.isCurrentMonth) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    } else {
      ref.read(v3SelectedSpendMonthProvider.notifier).selectMonth(picked.month);
    }
    _scrollToTopNow();
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      _scrollToTop(context);
      return;
    }
    if (widget.onSelectNavPlace != null) {
      widget.onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Future<void> _handleNavAdd(BuildContext context) async {
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  Future<void> _openIncomePage(BuildContext context) async {
    if (widget.onOpenIncome != null) {
      widget.onOpenIncome!();
      return;
    }
    await V3IncomePage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openSpendsPage(BuildContext context) async {
    if (widget.onOpenSpends != null) {
      widget.onOpenSpends!();
      return;
    }
    await V3SpendsPage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openBillsScreen(BuildContext context) async {
    if (widget.onOpenBills != null) {
      widget.onOpenBills!();
      return;
    }
    await V3BillsPage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openLoansScreen(BuildContext context) async {
    if (widget.onOpenLoans != null) {
      widget.onOpenLoans!();
      return;
    }
    if (!ref.read(v3ShellProvider)) {
      openV3Loans(context);
      return;
    }
    await V3LoansPage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openDayOneAddIncome(BuildContext context) async {
    if (widget.onOpenAddIncome != null) {
      widget.onOpenAddIncome!();
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddIncome(
      context,
      kind: IncomeKind.monthly,
      toastHost: toastHost,
    );
  }

  Future<void> _openDayOneAddBill(BuildContext context) async {
    if (widget.onOpenAddBill != null) {
      widget.onOpenAddBill!();
      return;
    }
    if (!ref.read(v3ShellProvider)) {
      final now = ref.read(homeClockNowProvider);
      await AddFlow.show(
        context,
        kind: AddKind.commitment,
        presetMonthly: true,
        anchor: now,
      );
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddBill(
      context,
      kind: CommitmentKind.bill,
      toastHost: toastHost,
    );
  }

  Future<void> _openDayOneAddLoan(BuildContext context) async {
    if (widget.onOpenAddLoan != null) {
      widget.onOpenAddLoan!();
      return;
    }
    if (!ref.read(v3ShellProvider)) {
      final now = ref.read(homeClockNowProvider);
      await AddFlow.show(
        context,
        kind: AddKind.commitment,
        presetEmi: true,
        anchor: now,
      );
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddLoan(
      context,
      toastHost: toastHost,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(v3EffectiveSpendMonthProvider, (previous, next) {
      if (previous != null && previous != next) {
        _scrollToTopNow();
      }
    });

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final currentMonthKey = formatIncomeMonthKey(zonedNow);
    final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final isCurrentMonth = viewedMonth == currentMonthKey;

    final allIncomes = ref.watch(v3FilteredIncomesProvider);
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final currentBills = ref.watch(v3CurrentMonthBillsProvider);
    final currentLoans = ref.watch(v3CurrentMonthLoansProvider);

    final hasIncomeData = allIncomes.isNotEmpty;
    final hasBillsData = currentBills.hasData;
    final hasLoansData = currentLoans.hasData;
    final allThreeHaveData = hasIncomeData && hasBillsData && hasLoansData;
    final isDayOne = !allThreeHaveData && allSpends.isEmpty;

    final topInset = MediaQuery.paddingOf(context).top;
    final topPad = math.max(V3Space.headerTop, topInset + V3Space.md);

    final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final Widget? bottomBar = showStandaloneBottomNav
        ? Semantics(
            sortKey: const OrdinalSortKey(20.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              ),
            ),
          )
        : null;

    final Widget scaffold;
    if (isDayOne) {
      scaffold = V3Scaffold(
        key: V3MoneyPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.pickerSectionTop,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: const V3PageHeader(title: 'Money'),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (bodyContext) => _V3MoneyDayOneBody(
              key: V3MoneyPage.dayOneBodyKey,
              showIncomeStep: !hasIncomeData,
              showBillsStep: !hasBillsData,
              showLoansStep: !hasLoansData,
              onTapAddIncome: () => _openDayOneAddIncome(bodyContext),
              onTapAddBills: () => _openDayOneAddBill(bodyContext),
              onTapAddLoans: () => _openDayOneAddLoan(bodyContext),
            ),
          ),
        ),
      );
    } else {
      final incomeFigures =
          ref.watch(v3IncomeFiguresForMonthProvider(viewedMonth));
      final payday = ref.watch(v3PaydayProvider);
      final split = ref.watch(v3MoneyOverviewSplitForMonthProvider(viewedMonth));
      final spendTotals = ref.watch(v3MonthSpendTotalsProvider(viewedMonth));
      final billsSnapshot = ref.watch(v3MoneyBillsForMonthProvider(viewedMonth));
      final loansSnapshot = ref.watch(v3MoneyLoansForMonthProvider(viewedMonth));
      final savingsSnapshot =
          ref.watch(v3MoneySavingsForMonthProvider(viewedMonth));

      // Home widget providers read directly on the current month (`V3.3e` item 4)
      // so every card figure on Money overview matches Home by construction.
      final homeSpent =
          isCurrentMonth ? ref.watch(v3SpentWidgetDataProvider) : null;
      final homeBills =
          isCurrentMonth ? ref.watch(v3BillsWidgetDataProvider) : null;
      final homeLoanFree =
          isCurrentMonth ? ref.watch(v3LoanFreeWidgetDataProvider) : null;

      scaffold = V3Scaffold(
        key: V3MoneyPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.lg,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (headerContext) => V3PageHeader(
              title: 'Money',
              trailing: V3HeaderMonthPill(
                key: V3MoneyPage.monthPillKey,
                label: spendTotals.monthName,
                onTap: () => _openMonthPicker(headerContext),
              ),
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(2.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3MoneyIncomeSection(
                    key: V3MoneyPage.incomeBlockKey,
                    figures: incomeFigures,
                    payday: payday,
                    split: split,
                    onTap: () => _openIncomePage(bodyContext),
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xl),
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(3.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3MoneyExpensesSection(
                    key: V3MoneyPage.expensesBlockKey,
                    split: split,
                    onTap: () => _openSpendsPage(bodyContext),
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xl),
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(4.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3MoneyStatusCardsGrid(
                    key: V3MoneyPage.statusCardsGridKey,
                    zonedNow: zonedNow,
                    isCurrentMonth: isCurrentMonth,
                    spendTotals: spendTotals,
                    homeSpent: homeSpent,
                    billsSnapshot: billsSnapshot,
                    homeBills: homeBills,
                    loansSnapshot: loansSnapshot,
                    homeLoanFree: homeLoanFree,
                    savingsSnapshot: savingsSnapshot,
                    onTapLeftToSpend: () => _openSpendsPage(bodyContext),
                    onTapBillsLeft: () => _openBillsScreen(bodyContext),
                    onTapLoanFree: () => _openLoansScreen(bodyContext),
                    onTapSavedSoFar: widget.onOpenSavings,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isolatedScaffold = RepaintBoundary(child: scaffold);
    if (V3ToastHost.maybeOf(context) != null) {
      return isolatedScaffold;
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: isolatedScaffold,
    );
  }
}

// =============================================================================
// 1. INCOME BLOCK (`Figma 486:12092`)
// =============================================================================

class _V3MoneyIncomeSection extends StatelessWidget {
  final MonthIncomeFigures figures;
  final PaydaySummary payday;
  final MoneyOverviewSplit split;
  final VoidCallback onTap;

  const _V3MoneyIncomeSection({
    super.key,
    required this.figures,
    required this.payday,
    required this.split,
    required this.onTap,
  });

  String _heroSemanticLabel() {
    final heroStr =
        formatCoveCurrency(figures.incomeThisMonth, '₹', compact: false);
    return 'Income: $heroStr, ${figures.countLine}. ${payday.fullLabel}.';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackColumns = textScale > 1.25;
    final splashShape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    const ghostRule = ColoredBox(
      color: V3Colors.ghost,
      child: SizedBox(height: V3Size.hairline, width: double.infinity),
    );

    final eyebrowRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Icons.of(
          V3IconKey.money,
          size: V3Size.linkArrow,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: V3Space.navPadding),
        Flexible(
          child: Text(
            'INCOME',
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(width: V3Space.xs),
        V3Icons.of(
          V3IconKey.chevronRight,
          size: V3Space.gridGap,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      ],
    );

    final heroFigure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: V3MonoFloorBox.figureOnly(
        child: CoveAmount(
          key: V3MoneyPage.incomeHeroAmountKey,
          amount: figures.incomeThisMonth,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
      ),
    );

    final countLineText = V3InlineMonoText(
      text: figures.countLine,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    Widget paydayColumn({required CrossAxisAlignment alignment}) {
      final textAlign = alignment == CrossAxisAlignment.end
          ? TextAlign.right
          : TextAlign.left;
      return Column(
        key: V3MoneyPage.paydayBlockKey,
        crossAxisAlignment: alignment,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            payday.label.toUpperCase(),
            textAlign: textAlign,
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            text: payday.valueLabel,
            textAlign: textAlign,
            proseStyle: V3Text.small.copyWith(
              color: payday.hasDate ? V3Colors.ink : V3Colors.graphite,
            ),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ],
      );
    }

    final Widget headerAndHeroContent;
    if (stackColumns) {
      headerAndHeroContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ghostRule,
          const SizedBox(height: V3Space.gridGap),
          eyebrowRow,
          const SizedBox(height: V3Space.sheetTopPadding),
          heroFigure,
          const SizedBox(height: V3Space.sm),
          countLineText,
          const SizedBox(height: V3Space.gridGap),
          paydayColumn(alignment: CrossAxisAlignment.start),
        ],
      );
    } else {
      headerAndHeroContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Expanded(flex: 213, child: ghostRule),
              SizedBox(width: V3Space.pageMargin),
              Expanded(flex: 120, child: ghostRule),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 213,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: V3Space.gridGap),
                    eyebrowRow,
                    const SizedBox(height: V3Space.sheetTopPadding),
                    heroFigure,
                    const SizedBox(height: V3Space.sm),
                    countLineText,
                  ],
                ),
              ),
              const SizedBox(width: V3Space.pageMargin),
              Expanded(
                flex: 120,
                child: Padding(
                  padding: const EdgeInsets.only(top: V3Space.sheetTopPadding),
                  child: paydayColumn(alignment: CrossAxisAlignment.end),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          enabled: true,
          onTap: onTap,
          label: _heroSemanticLabel(),
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: splashShape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: headerAndHeroContent,
              ),
            ),
          ),
        ),
        const SizedBox(height: V3Space.pageMargin),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onTap,
          child: V3SplitBars(
            key: V3MoneyPage.incomeSplitBarsKey,
            items: split.toVisibleSplitBarItems(),
            semanticTitle: 'Where the income went',
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 2. EXPENSES BLOCK (`Figma 486:12207`)
// =============================================================================

class _V3MoneyExpensesSection extends StatelessWidget {
  final MoneyOverviewSplit split;
  final VoidCallback onTap;

  const _V3MoneyExpensesSection({
    super.key,
    required this.split,
    required this.onTap,
  });

  String _semanticSummary() {
    final totalStr = split.formattedExpensesFull();
    return 'Expenses: $totalStr. '
        'Bills ${split.billsSharePercent}%, '
        'Loans ${split.loansSharePercent}%, '
        'Other ${split.otherSharePercent}%.';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackColumns = textScale > 1.25;
    final splashShape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    const ghostRule = ColoredBox(
      color: V3Colors.ghost,
      child: SizedBox(height: V3Size.hairline, width: double.infinity),
    );

    final eyebrowRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Icons.of(
          V3IconKey.wallet,
          size: V3Size.linkArrow,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: V3Space.navPadding),
        Flexible(
          child: Text(
            'EXPENSES',
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
      ],
    );

    final heroFigure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: V3MonoFloorBox.figureOnly(
        child: CoveAmount(
          key: V3MoneyPage.expensesHeroAmountKey,
          amount: split.expenses,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
      ),
    );

    final billsStart = 0.0;
    final billsSpan = split.billsSharePercent / 100.0;
    final loansStart = billsSpan;
    final loansSpan = split.loansSharePercent / 100.0;
    final otherStart = billsSpan + loansSpan;
    final otherSpan = split.otherSharePercent / 100.0;

    final shareRows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _V3ExpenseShareRow(
          key: V3MoneyPage.expenseShareRowKey('bills'),
          percent: split.billsSharePercent,
          label: 'BILLS',
          startFraction: billsStart,
          widthFraction: billsSpan,
          barColor: V3Colors.billsText,
        ),
        const SizedBox(height: V3Space.cardPadding),
        _V3ExpenseShareRow(
          key: V3MoneyPage.expenseShareRowKey('loans'),
          percent: split.loansSharePercent,
          label: 'LOANS',
          startFraction: loansStart,
          widthFraction: loansSpan,
          barColor: V3Colors.graphite,
        ),
        const SizedBox(height: V3Space.cardPadding),
        _V3ExpenseShareRow(
          key: V3MoneyPage.expenseShareRowKey('other'),
          percent: split.otherSharePercent,
          label: 'OTHER',
          startFraction: otherStart,
          widthFraction: otherSpan,
          barColor: V3Colors.ink,
        ),
      ],
    );

    final Widget content;
    if (stackColumns) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ghostRule,
          const SizedBox(height: V3Space.gridGap),
          eyebrowRow,
          const SizedBox(height: V3Space.gridGap),
          heroFigure,
          const SizedBox(height: V3Space.md),
          shareRows,
        ],
      );
    } else {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final availW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : V3Size.contentDesignWidth;
          // Figma `486:12207`: `215dp` left rule/hero, `56dp` gap, `82dp` (`85dp`
          // token floor) right share stack on `353dp` content width.
          final compactSideGap =
              availW < V3Size.contentDesignWidth ? V3Space.lg : V3Space.xl + V3Space.lg;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ghostRule,
                    const SizedBox(height: V3Space.gridGap),
                    eyebrowRow,
                    const SizedBox(height: V3Space.xl + V3Space.gridGap),
                    heroFigure,
                  ],
                ),
              ),
              SizedBox(width: compactSideGap),
              SizedBox(
                width: V3Size.dayRing,
                child: shareRows,
              ),
            ],
          );
        },
      );
    }

    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: _semanticSummary(),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: splashShape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _V3ExpenseShareRow extends StatelessWidget {
  final int percent;
  final String label;
  final double startFraction;
  final double widthFraction;
  final Color barColor;

  const _V3ExpenseShareRow({
    super.key,
    required this.percent,
    required this.label,
    required this.startFraction,
    required this.widthFraction,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: V3Size.avatarRing,
          child: CustomPaint(
            painter: _V3CumulativeMiniBarPainter(
              startFraction: startFraction,
              widthFraction: widthFraction,
              barColor: barColor,
              trackColor: V3Colors.ghost,
            ),
          ),
        ),
        const SizedBox(height: V3Space.navPadding),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                '$percent%',
                style: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.ink,
                ),
              ),
            ),
            const SizedBox(width: V3Space.xs),
            Text(
              label,
              style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
            ),
          ],
        ),
      ],
    );
  }
}

class _V3CumulativeMiniBarPainter extends CustomPainter {
  final double startFraction;
  final double widthFraction;
  final Color barColor;
  final Color trackColor;

  const _V3CumulativeMiniBarPainter({
    required this.startFraction,
    required this.widthFraction,
    required this.barColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - V3Size.hairline, size.width, V3Size.hairline),
      trackPaint,
    );

    final clampedWidth = widthFraction.clamp(0.0, 1.0);
    if (clampedWidth <= 0) return;

    final clampedStart = startFraction.clamp(0.0, 1.0 - clampedWidth);
    final segLeft = size.width * clampedStart;
    final segWidth = math.max(V3Size.avatarRing, size.width * clampedWidth);
    final safeLeft = math.min(segLeft, math.max(0.0, size.width - segWidth));

    final barPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(safeLeft, 0, segWidth, size.height),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _V3CumulativeMiniBarPainter oldDelegate) =>
      oldDelegate.startFraction != startFraction ||
      oldDelegate.widthFraction != widthFraction ||
      oldDelegate.barColor != barColor ||
      oldDelegate.trackColor != trackColor;
}

// =============================================================================
// 3. FOUR STATUS CARDS (`Figma 486:12274`, `2×2` grid reflowing to 3 in Phase 3)
// =============================================================================

class _V3MoneyStatusCardsGrid extends StatelessWidget {
  /// Inner min-height so each card measures `154dp` (`126 + 2 * 14`) at `1.0x`,
  /// matching Figma `486:12276`..`486:12297`.
  static const double _kCardInnerMinHeight =
      V3Size.pickerTileHeight + V3Space.navPadding;

  final DateTime zonedNow;
  final bool isCurrentMonth;
  final MonthSpendTotals spendTotals;
  final V3SpentWidgetData? homeSpent;
  final MoneyBillsSnapshot billsSnapshot;
  final V3BillsWidgetData? homeBills;
  final MoneyLoansSnapshot loansSnapshot;
  final V3LoanFreeWidgetData? homeLoanFree;
  final MoneySavingsSnapshot savingsSnapshot;
  final VoidCallback onTapLeftToSpend;
  final VoidCallback onTapBillsLeft;
  final VoidCallback onTapLoanFree;
  final VoidCallback? onTapSavedSoFar;

  const _V3MoneyStatusCardsGrid({
    super.key,
    required this.zonedNow,
    required this.isCurrentMonth,
    required this.spendTotals,
    required this.homeSpent,
    required this.billsSnapshot,
    required this.homeBills,
    required this.loansSnapshot,
    required this.homeLoanFree,
    required this.savingsSnapshot,
    required this.onTapLeftToSpend,
    required this.onTapBillsLeft,
    required this.onTapLoanFree,
    this.onTapSavedSoFar,
  });

  Widget _buildLeftToSpendCard(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final effectiveHasBudget =
        homeSpent != null ? homeSpent!.hasBudget : spendTotals.hasBudget;
    final effectiveBudget =
        homeSpent != null ? homeSpent!.budget : spendTotals.budget;
    final effectiveSpent =
        homeSpent != null ? homeSpent!.spent : spendTotals.spent;
    final effectiveIsOver =
        homeSpent != null ? homeSpent!.isOverBudget : spendTotals.isOverBudget;

    if (!effectiveHasBudget || effectiveBudget == null) {
      return _V3MoneyStatusCardShell(
        key: V3MoneyPage.leftToSpendCardKey,
        icon: V3IconKey.card,
        label: 'LEFT TO SPEND',
        semanticLabel: 'Left to spend: None. Set one to see your pace.',
        onTap: onTapLeftToSpend,
        figure: Text(
          'None',
          style: V3Text.headline.copyWith(color: V3Colors.ink),
        ),
        subline: Text(
          'Set one to see your pace',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final leftRupees =
        paiseToRupees(moneyAmountInPaise(effectiveBudget) - moneyAmountInPaise(effectiveSpent));
    final budgetCompact = '₹${formatCoveAmount(effectiveBudget, compact: true)}';
    final leftCompact = formatCoveCurrency(leftRupees, '₹', compact: true);

    final Widget sublineWidget;
    final String semanticTail;
    if (effectiveIsOver) {
      final ranOut = spendTotals.ranOutDate;
      if (ranOut != null) {
        final mon = shortSpendMonthName(ranOut.month);
        semanticTail = 'of $budgetCompact, ran out ${ranOut.day} $mon.';
        sublineWidget = Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'of ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: budgetCompact,
                style: V3Text.monoSmall
                    .copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    )
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' · ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: 'ran out ',
                style: V3Text.small
                    .copyWith(color: V3Colors.burnt)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: '${ranOut.day}',
                style: V3Text.monoSmall
                    .copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.burnt,
                    )
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $mon',
                style: V3Text.small
                    .copyWith(color: V3Colors.burnt)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      } else {
        semanticTail = 'of $budgetCompact, over budget.';
        sublineWidget = Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'of ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: budgetCompact,
                style: V3Text.monoSmall
                    .copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    )
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' · ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: 'over budget',
                style: V3Text.small
                    .copyWith(color: V3Colors.burnt)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      }
    } else if (spendTotals.isHeadingOver && spendTotals.runsOutDate != null) {
      final runsOut = spendTotals.runsOutDate!;
      final mon = shortSpendMonthName(runsOut.month);
      semanticTail = 'of $budgetCompact, runs out ${runsOut.day} $mon.';
      sublineWidget = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'of ',
              style: V3Text.small
                  .copyWith(color: V3Colors.graphite)
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: budgetCompact,
              style: V3Text.monoSmall
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  )
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: ' · ',
              style: V3Text.small
                  .copyWith(color: V3Colors.graphite)
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: 'runs out ',
              style: V3Text.small
                  .copyWith(color: V3Colors.burnt)
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: '${runsOut.day}',
              style: V3Text.monoSmall
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.burnt,
                  )
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: ' $mon',
              style: V3Text.small
                  .copyWith(color: V3Colors.burnt)
                  .withBoldText(boldText),
            ),
          ],
        ),
      );
    } else {
      semanticTail = 'of $budgetCompact.';
      sublineWidget = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'of ',
              style: V3Text.small
                  .copyWith(color: V3Colors.graphite)
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: budgetCompact,
              style: V3Text.monoSmall
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  )
                  .withBoldText(boldText),
            ),
          ],
        ),
      );
    }

    return _V3MoneyStatusCardShell(
      key: V3MoneyPage.leftToSpendCardKey,
      icon: V3IconKey.card,
      label: 'LEFT TO SPEND',
      semanticLabel: 'Left to spend: $leftCompact $semanticTail',
      onTap: onTapLeftToSpend,
      figure: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: V3MonoFloorBox.figureOnly(
          child: CoveAmount(
            amount: leftRupees,
            compact: true,
            style: V3Text.monoCard,
            color: effectiveIsOver ? V3Colors.burnt : V3Colors.ink,
          ),
        ),
      ),
      subline: sublineWidget,
    );
  }

  Widget _buildBillsLeftCard(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final leftAmount =
        homeBills != null ? homeBills!.leftAmount : billsSnapshot.left;
    final hasAnyBills = homeBills != null
        ? homeBills!.state != V3BillsState.empty
        : billsSnapshot.hasData;

    final String? nextName;
    final DateTime? nextDue;
    if (homeBills != null) {
      if (homeBills!.state == V3BillsState.toPay &&
          homeBills!.nextCommitment != null &&
          homeBills!.dueDate != null) {
        nextName = homeBills!.nextCommitment!.name;
        nextDue = homeBills!.dueDate;
      } else {
        nextName = null;
        nextDue = null;
      }
    } else {
      nextName = billsSnapshot.nextBill?.name;
      nextDue = billsSnapshot.nextBill?.dueDate;
    }

    final DateTime? upcomingWhenAllPaid = homeBills != null
        ? ((homeBills!.state == V3BillsState.allPaid ||
                homeBills!.state == V3BillsState.nothingDue)
            ? homeBills!.dueDate
            : null)
        : billsSnapshot.nextUpcomingDueDate;

    final leftCompact = '₹${formatCoveAmount(leftAmount, compact: true)}';
    final Widget sublineWidget;
    final String semanticSubline;

    if (!hasAnyBills) {
      semanticSubline = 'Add your bills.';
      sublineWidget = Text(
        'Add your bills',
        style: V3Text.small.copyWith(color: V3Colors.graphite),
      );
    } else if (nextName != null && nextDue != null) {
      final todayStart = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);
      final dueStart = DateTime(nextDue.year, nextDue.month, nextDue.day);
      final diffDays = dueStart.difference(todayStart).inDays;

      if (isCurrentMonth && diffDays == 0) {
        semanticSubline = '$nextName, today.';
        sublineWidget = Text(
          '$nextName, today',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        );
      } else if (isCurrentMonth && diffDays == 1) {
        semanticSubline = '$nextName, tomorrow.';
        sublineWidget = Text(
          '$nextName, tomorrow',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        );
      } else {
        final mon = shortSpendMonthName(nextDue.month);
        semanticSubline = '$nextName, ${nextDue.day} $mon.';
        sublineWidget = Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$nextName, ',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: '${nextDue.day}',
                style: V3Text.monoSmall
                    .copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    )
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $mon',
                style: V3Text.small
                    .copyWith(color: V3Colors.graphite)
                    .withBoldText(boldText),
              ),
            ],
          ),
        );
      }
    } else if (upcomingWhenAllPaid != null) {
      final mon = shortSpendMonthName(upcomingWhenAllPaid.month);
      semanticSubline = 'Nothing due till ${upcomingWhenAllPaid.day} $mon.';
      sublineWidget = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Nothing due till ',
              style: V3Text.small
                  .copyWith(color: V3Colors.goodText)
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: '${upcomingWhenAllPaid.day}',
              style: V3Text.monoSmall
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.goodText,
                  )
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: ' $mon',
              style: V3Text.small
                  .copyWith(color: V3Colors.goodText)
                  .withBoldText(boldText),
            ),
          ],
        ),
      );
    } else {
      semanticSubline = 'All paid.';
      sublineWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Icons.of(
            V3IconKey.tick,
            size: V3Space.gridGap,
            color: V3Colors.good,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.xs),
          Flexible(
            child: Text(
              'All paid',
              style: V3Text.small.copyWith(color: V3Colors.goodText),
            ),
          ),
        ],
      );
    }

    return _V3MoneyStatusCardShell(
      key: V3MoneyPage.billsLeftCardKey,
      icon: V3IconKey.doc,
      label: 'BILLS LEFT',
      semanticLabel: 'Bills left: $leftCompact. $semanticSubline',
      onTap: onTapBillsLeft,
      figure: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: V3MonoFloorBox.figureOnly(
          child: CoveAmount(
            amount: leftAmount,
            compact: true,
            style: V3Text.monoCard,
            color: V3Colors.ink,
          ),
        ),
      ),
      subline: sublineWidget,
    );
  }

  Widget _buildLoanFreeCard(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final DateTime? loanFreeDate = isCurrentMonth
        ? homeLoanFree?.lastInstalmentMonth
        : loansSnapshot.loanFreeDate;
    final emisLeft = loansSnapshot.emisLeft;

    if (loanFreeDate == null || !loansSnapshot.hasData) {
      return _V3MoneyStatusCardShell(
        key: V3MoneyPage.loanFreeCardKey,
        icon: V3IconKey.bank,
        label: 'LOAN-FREE IN',
        semanticLabel: 'Loan-free in: None. Loan-free.',
        onTap: onTapLoanFree,
        figure: Text(
          'None',
          style: V3Text.headline.copyWith(color: V3Colors.ink),
        ),
        subline: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V3Icons.of(
              V3IconKey.tick,
              size: V3Space.gridGap,
              color: V3Colors.good,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: V3Space.xs),
            Flexible(
              child: Text(
                'Loan-free',
                style: V3Text.small.copyWith(color: V3Colors.goodText),
              ),
            ),
          ],
        ),
      );
    }

    final monthShort = shortSpendMonthName(loanFreeDate.month);
    final fullMonthYear =
        '${fullSpendMonthName(loanFreeDate.month)} ${loanFreeDate.year}';
    final emiCountText = '$emisLeft ${emisLeft == 1 ? 'EMI' : 'EMIs'} to go';

    return _V3MoneyStatusCardShell(
      key: V3MoneyPage.loanFreeCardKey,
      icon: V3IconKey.bank,
      label: 'LOAN-FREE IN',
      semanticLabel: 'Loan-free in $fullMonthYear, $emiCountText.',
      onTap: onTapLoanFree,
      figure: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: V3MonoFloorBox(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$monthShort ',
                  style: V3Text.headline
                      .copyWith(
                        fontWeight: FontWeight.w500,
                        color: V3Colors.ink,
                      )
                      .withBoldText(boldText),
                ),
                TextSpan(
                  text: '${loanFreeDate.year}',
                  style: V3Text.monoCard
                      .copyWith(color: V3Colors.ink)
                      .withBoldText(boldText),
                ),
              ],
            ),
          ),
        ),
      ),
      subline: V3InlineMonoText(
        text: emiCountText,
        proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoSmall.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        ),
      ),
    );
  }

  Widget _buildSavedSoFarCard(BuildContext context) {
    final savedSoFarCompact =
        '₹${formatCoveAmount(savingsSnapshot.savedSoFar, compact: true)}';
    final hasMonthlyDelta = moneyAmountInPaise(savingsSnapshot.savedThisMonth) > 0;
    final deltaText = hasMonthlyDelta
        ? '+₹${formatCoveAmount(savingsSnapshot.savedThisMonth, compact: true)} this month'
        : 'Saved and invested';

    return _V3MoneyStatusCardShell(
      key: V3MoneyPage.savedSoFarCardKey,
      icon: V3IconKey.savings,
      label: 'SAVED SO FAR',
      semanticLabel: 'Saved so far: $savedSoFarCompact, $deltaText.',
      onTap: onTapSavedSoFar,
      showChevron: onTapSavedSoFar != null,
      figure: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V3MonoFloorBox.figureOnly(
              child: CoveAmount(
                amount: savingsSnapshot.savedSoFar,
                compact: true,
                style: V3Text.monoCard,
                color: V3Colors.ink,
              ),
            ),
            const SizedBox(width: V3Space.xs),
            V3Icons.of(
              V3IconKey.up,
              size: V3Size.addHeaderChevron,
              color: V3Colors.good,
              excludeFromSemantics: true,
            ),
          ],
        ),
      ),
      subline: hasMonthlyDelta
          ? V3InlineMonoText(
              text: deltaText,
              proseStyle: V3Text.small.copyWith(color: V3Colors.goodText),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.goodText,
              ),
            )
          : Text(
              deltaText,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      _buildLeftToSpendCard(context),
      _buildBillsLeftCard(context),
      _buildLoanFreeCard(context),
      if (savingsSnapshot.hasData) _buildSavedSoFarCard(context),
    ];

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        final stackSingleColumn = textScale > 1.35 || availW < 300.0;

        if (stackSingleColumn) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: V3Space.gridGap),
                cards[i],
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < cards.length; i += 2) {
          if (i > 0) {
            rows.add(const SizedBox(height: V3Space.gridGap));
          }
          final hasSecond = i + 1 < cards.length;
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: hasSecond ? cards[i + 1] : const SizedBox.shrink(),
                ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}

class _V3MoneyStatusCardShell extends StatelessWidget {
  final V3IconKey icon;
  final String label;
  final String semanticLabel;
  final Widget figure;
  final Widget subline;
  final VoidCallback? onTap;
  final bool showChevron;

  const _V3MoneyStatusCardShell({
    super.key,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.figure,
    required this.subline,
    this.onTap,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.cardPadding),
      semanticLabel: semanticLabel,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: _V3MoneyStatusCardsGrid._kCardInnerMinHeight,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: V3Size.iconPlate,
                    height: V3Size.iconPlate,
                    decoration: CoveShape.decoration(
                      V3Radius.iconPlate,
                      color: V3Colors.mist,
                      smoothing: V3Radius.smoothing,
                    ),
                    child: Center(
                      child: V3Icons.of(
                        icon,
                        size: V3Size.navIcon,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  if (showChevron)
                    V3Icons.of(
                      V3IconKey.chevronRight,
                      size: V3Size.chevron,
                      color: V3Colors.graphite,
                      excludeFromSemantics: true,
                    ),
                ],
              ),
              const SizedBox(height: V3Space.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  figure,
                  const SizedBox(height: V3Space.xs),
                  subline,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 4. DAY-ONE EMPTY VIEW (`Figma 486:35677`)
// =============================================================================

/// Day-one onboarding body for [V3MoneyPage] (`Figma 486:35677`).
///
/// Omitted artwork slots (`V3.3e` item 5 & Phase 3 Decision — zero illustration
/// artwork on this page):
/// - `Illustration · money` (`486:35689`, `140×140dp` /
///   [V3Size.illustrationMedium], left-aligned at `x = 20dp`, `30dp` below
///   `"Money"` and `20dp` above `"One look at your month"`) is left out.
/// - Isometric row icons (`486:35705` coins, `486:35711` bill receipt,
///   `486:35717` bank minus) are replaced by v3 line icons ([V3Icons]) inside
///   `48×48dp` `mist` `r12` plates.
class _V3MoneyDayOneBody extends StatelessWidget {
  final bool showIncomeStep;
  final bool showBillsStep;
  final bool showLoansStep;
  final VoidCallback onTapAddIncome;
  final VoidCallback onTapAddBills;
  final VoidCallback onTapAddLoans;

  const _V3MoneyDayOneBody({
    super.key,
    required this.showIncomeStep,
    required this.showBillsStep,
    required this.showLoansStep,
    required this.onTapAddIncome,
    required this.onTapAddBills,
    required this.onTapAddLoans,
  });

  @override
  Widget build(BuildContext context) {
    final stepCards = <Widget>[
      if (showIncomeStep)
        _V3MoneyDayOneStepCard(
          key: V3MoneyPage.dayOneStepKey(1),
          icon: V3IconKey.money,
          title: 'Add your income',
          subtitle: 'Salary or freelance. Cove plans around it.',
          stepNumber: '01',
          onTap: onTapAddIncome,
        ),
      if (showBillsStep)
        _V3MoneyDayOneStepCard(
          key: V3MoneyPage.dayOneStepKey(2),
          icon: V3IconKey.doc,
          title: 'Add your bills',
          subtitle: 'Rent, the cook, Wi-Fi, Netflix.',
          stepNumber: '02',
          onTap: onTapAddBills,
        ),
      if (showLoansStep)
        _V3MoneyDayOneStepCard(
          key: V3MoneyPage.dayOneStepKey(3),
          icon: V3IconKey.bank,
          title: 'Add your loans',
          subtitle: 'The EMI and how many are left.',
          stepNumber: '03',
          onTap: onTapAddLoans,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'One look at your month',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'Add your pay and what goes out. Cove shows where it all goes.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Semantics(
          header: true,
          child: Text(
            'START HERE',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        for (var i = 0; i < stepCards.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.sheetTopPadding),
          stepCards[i],
        ],
        const SizedBox(height: V3Space.pickerGap),
        Text(
          'Skip any step. Nothing locks.',
          style: V3Text.small.copyWith(color: V3Colors.midText),
        ),
      ],
    );
  }
}

class _V3MoneyDayOneStepCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final String stepNumber;
  final VoidCallback onTap;

  const _V3MoneyDayOneStepCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.stepNumber,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final iconBox = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      child: Center(
        child: V3Icons.of(
          icon,
          size: V3Size.fabIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );

    final stepBadge = Text(
      stepNumber,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.midText,
      ),
    );

    final Widget inner;
    if (textScale > 1.35) {
      inner = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              iconBox,
              const Spacer(),
              stepBadge,
            ],
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            title,
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          ),
          const SizedBox(height: V3Space.xxs),
          Text(
            subtitle,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      );
    } else {
      inner = Row(
        children: [
          iconBox,
          const SizedBox(width: V3Space.cardPadding),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                ),
                const SizedBox(height: V3Space.xxs),
                Text(
                  subtitle,
                  style: V3Text.small.copyWith(color: V3Colors.graphite),
                ),
              ],
            ),
          ),
          const SizedBox(width: V3Space.sm),
          stepBadge,
        ],
      );
    }

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.cardPadding),
      semanticLabel: 'Step $stepNumber: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(child: inner),
    );
  }
}
