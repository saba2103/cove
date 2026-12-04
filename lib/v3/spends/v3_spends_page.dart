import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderSliver, RenderSliverOffstage, SliverConstraints, SliverGeometry;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../charts/v3_arc_gauge.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../income/v3_income_page.dart';
import '../reports/report_data.dart';
import '../reports/report_maths.dart';
import '../reports/report_providers.dart';
import '../reports/v3_month_report_sheet.dart';
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart' show V3DayOnePicture;
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_budget_held_celebration_page.dart';
import 'v3_budget_setup_sheet.dart';
import 'v3_day_spend_sheet.dart';
import 'v3_spend_category_detail_page.dart';
import 'v3_spend_detail_page.dart';
import 'v3_spends_all_tab.dart';
import 'v3_spends_categories_sections.dart';
import 'v3_spends_daily_tab.dart';
import 'v3_spends_month_picker_sheet.dart';
import 'v3_spends_search_page.dart';

/// Sub-tabs on the v3 Spends page (`486:13469`, `486:13618`, `486:13798`).
enum V3SpendsTab {
  categories('Categories'),
  daily('Daily'),
  all('All');

  final String label;
  const V3SpendsTab(this.label);
}

const List<String> _kShortWeekdaysUpper = <String>[
  'MON',
  'TUE',
  'WED',
  'THU',
  'FRI',
  'SAT',
  'SUN',
];

/// Cove v3 Spends page (`V3.2f`):
/// - Header: `"Spends"` title, month pill (`"October ⌄"`, opens empty debug
///   stub sheet in debug only until `V3.2j`), and search button (`V3.2j`).
/// - Budget card (`486:13469` heading-over, `486:14549` over-budget, plus calm
///   on-track and unset-budget states) powered by [v3ActiveMonthSpendTotalsProvider]
///   and [V3ArcGauge.spend].
/// - `"WHO SPENT"` two-card split (`You` & partner) powered by
///   [v3ActiveWhoSpentProvider].
/// - `"Categories / Daily / All"` `36dp` solid chips with dynamic right count,
///   switching between three stub bodies (`V3.2g`..`V3.2h` build the real bodies).
/// - Day-one empty state (`486:15382`) when no spends and no budget exist yet,
///   using the frame's exact copy and omitting the `140×140dp` illustration
///   slot (`486:15394`, which would sit left-aligned `30dp` below the header
///   and `24dp` above the `"DAY 1/30 · MON 1 JUN"` caption).
class V3SpendsPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_spends_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_spends_back_button');
  static const ValueKey<String> monthPillKey =
      ValueKey<String>('v3_spends_month_pill');
  static const ValueKey<String> searchButtonKey =
      ValueKey<String>('v3_spends_search_button');
  static const ValueKey<String> budgetCardKey =
      ValueKey<String>('v3_spends_budget_card');
  static const ValueKey<String> editBudgetButtonKey =
      ValueKey<String>('v3_spends_edit_budget_button');
  static const ValueKey<String> whoSpentYouCardKey =
      ValueKey<String>('v3_spends_who_you_card');
  static const ValueKey<String> whoSpentPartnerCardKey =
      ValueKey<String>('v3_spends_who_partner_card');
  static const ValueKey<String> tabRightCountKey =
      ValueKey<String>('v3_spends_tab_right_count');
  static const ValueKey<String> monthPickerDebugSheetKey =
      ValueKey<String>('v3_spends_month_picker_debug_sheet');
  static const ValueKey<String> budgetSetupStubSheetKey =
      ValueKey<String>('v3_spends_budget_setup_stub_sheet');
  static const ValueKey<String> incomeStubSheetKey =
      ValueKey<String>('v3_spends_income_stub_sheet');
  static const ValueKey<String> debugIncomeEntryKey =
      ValueKey<String>('v3_spends_debug_income_entry');
  static const ValueKey<String> monthEndReportLinkKey =
      ValueKey<String>('v3_spends_month_end_report_link');

  static ValueKey<String> tabChipKey(V3SpendsTab tab) =>
      ValueKey<String>('v3_spends_tab_${tab.name}');

  static ValueKey<String> tabBodyKey(V3SpendsTab tab) =>
      ValueKey<String>('v3_spends_tab_body_${tab.name}');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_spends_day_one_step_$stepNumber');

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenBudgetSetup;
  final VoidCallback? onOpenAddIncome;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final ValueChanged<BuildContext>? onAddWithContext;
  final V3SpendsTab initialTab;
  final bool enableAutoCelebration;

  const V3SpendsPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onOpenSearch,
    this.onOpenBudgetSetup,
    this.onOpenAddIncome,
    this.onSelectNavPlace,
    this.onAddWithContext,
    this.initialTab = V3SpendsTab.categories,
    this.enableAutoCelebration = true,
  });

  /// Pushes [V3SpendsPage] inside Money (`V3.3e`) via [CupertinoPageRoute] so
  /// Android/system Back, horizontal edge swipe-back, and [V3Nav] tab taps all
  /// work cleanly.
  static Future<void> push(
    BuildContext context, {
    V3SpendsTab initialTab = V3SpendsTab.categories,
    String? routeName,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3SpendsPage(
          initialTab: initialTab,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SpendsPage> createState() => _V3SpendsPageState();
}

class _V3SpendsPageState extends ConsumerState<V3SpendsPage> {
  final GlobalKey _tabsHeaderAnchorKey = GlobalKey();
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  late final ValueNotifier<V3SpendsTab> _selectedTabNotifier =
      ValueNotifier<V3SpendsTab>(widget.initialTab);

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  bool get _effectiveDebugMode => widget.isDebugBuildOverride ?? kDebugMode;

  @override
  void dispose() {
    _selectedTabNotifier.dispose();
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

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      } else {
        _scrollToTop(context);
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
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
    if (widget.onAddWithContext != null) {
      widget.onAddWithContext!(context);
      return;
    }
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
    );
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

  Future<void> _openSearchPage(BuildContext context) async {
    if (widget.onOpenSearch != null) {
      widget.onOpenSearch!();
      return;
    }
    await V3SpendsSearchPage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openBudgetSetup(
    BuildContext context, {
    String? initialFocusCategoryLabel,
  }) async {
    if (widget.onOpenBudgetSetup != null) {
      widget.onOpenBudgetSetup!();
      return;
    }
    await V3BudgetSetupSheet.show(
      context: context,
      initialFocusCategoryLabel: initialFocusCategoryLabel,
    );
  }

  Future<void> _openAddIncomeStub(BuildContext context) async {
    if (widget.onOpenAddIncome != null) {
      widget.onOpenAddIncome!();
      return;
    }
    await V3IncomePage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openAddFirstSpend(BuildContext context) async {
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      initialType: V3AddType.spend,
      anchor: now,
    );
  }

  Future<void> _openCategoryDetail(
    BuildContext context,
    String categoryLabel,
  ) async {
    await V3SpendCategoryDetailPage.push(
      context,
      categoryLabel: categoryLabel,
      hasBottomNav: widget.hasBottomNav,
      onEditBudget: widget.onOpenBudgetSetup != null
          ? () => _openBudgetSetup(
                context,
                initialFocusCategoryLabel: categoryLabel,
              )
          : null,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openSpendDetail(
    BuildContext context,
    LocalExpense expense,
  ) async {
    await V3SpendDetailPage.push(
      context,
      expenseId: expense.id,
      fallbackExpense: expense,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _openDaySheet(
    BuildContext context,
    DailySpendPoint point,
    String monthKey,
  ) async {
    await V3DaySpendSheet.show(
      context: context,
      date: point.date,
      monthOverride: monthKey,
      hasBottomNavOnDetail: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  void _handleSeeAllBiggestSpends(BuildContext context) {
    ref.read(v3SpendsFilterProvider.notifier).clearAll();
    ref
        .read(v3SpendsAllSortProvider.notifier)
        .setSort(V3SpendsAllSort.amountDesc);
    if (_selectedTabNotifier.value != V3SpendsTab.all) {
      _selectedTabNotifier.value = V3SpendsTab.all;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchorCtx = _tabsHeaderAnchorKey.currentContext;
      if (anchorCtx == null) return;
      Scrollable.ensureVisible(
        anchorCtx,
        duration: reduceMotion ? Duration.zero : V3Motion.quick,
        curve: V3Motion.easing,
      );
    });
  }

  Widget _buildMonthPill(BuildContext context, String monthName) {
    return V3HeaderMonthPill(
      key: V3SpendsPage.monthPillKey,
      label: monthName,
      onTap: () => _openMonthPicker(context),
    );
  }

  String _rightReadoutForTab({
    required V3SpendsTab tab,
    required MonthSpendTotals totals,
    required int categoryCount,
    required int allTabSpendCount,
  }) {
    switch (tab) {
      case V3SpendsTab.categories:
        return '$categoryCount ${categoryCount == 1 ? 'category' : 'categories'}';
      case V3SpendsTab.daily:
        if (totals.dailyBudget != null) {
          return 'Budget ₹${formatCoveAmount(totals.dailyBudget!)}';
        }
        final d = totals.daysElapsed;
        return '$d ${d == 1 ? 'day' : 'days'}';
      case V3SpendsTab.all:
        final n = allTabSpendCount;
        return '$n ${n == 1 ? 'spend' : 'spends'}';
    }
  }

  List<Widget> _buildTabSlivers(
    BuildContext context, {
    required String monthKey,
  }) {
    final categoriesSliver = SliverToBoxAdapter(
      child: V3SpendsCategoriesTab(
        key: V3SpendsPage.tabBodyKey(V3SpendsTab.categories),
        onTapCategory: (row) => _openCategoryDetail(context, row.label),
      ),
    );
    final dailySliver = SliverToBoxAdapter(
      child: V3SpendsDailyTab(
        key: V3SpendsPage.tabBodyKey(V3SpendsTab.daily),
        onTapDay: (point) => _openDaySheet(context, point, monthKey),
      ),
    );
    final allSliver = V3SpendsAllTab(
      key: V3SpendsPage.tabBodyKey(V3SpendsTab.all),
      onTapSpend: (expense) => _openSpendDetail(context, expense),
    );

    return <Widget>[
      ValueListenableBuilder<V3SpendsTab>(
        valueListenable: _selectedTabNotifier,
        child: categoriesSliver,
        builder: (_, activeTab, child) => _V3TabOffstageSliver(
          offstage: activeTab != V3SpendsTab.categories,
          sliver: child!,
        ),
      ),
      ValueListenableBuilder<V3SpendsTab>(
        valueListenable: _selectedTabNotifier,
        child: dailySliver,
        builder: (_, activeTab, child) => _V3TabOffstageSliver(
          offstage: activeTab != V3SpendsTab.daily,
          sliver: child!,
        ),
      ),
      ValueListenableBuilder<V3SpendsTab>(
        valueListenable: _selectedTabNotifier,
        child: allSliver,
        builder: (_, activeTab, child) => _V3TabOffstageSliver(
          offstage: activeTab != V3SpendsTab.all,
          sliver: child!,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(v3EffectiveSpendMonthProvider, (previous, next) {
      if (previous != null && previous != next) {
        _scrollToTopNow();
      }
    });

    if (widget.enableAutoCelebration) {
      final pendingCelebration = ref.watch(v3PendingBudgetHeldCelebrationProvider);
      if (pendingCelebration != null) {
        V3BudgetHeldCelebrationGate.maybePresentPostFrame(
          context: context,
          ref: ref,
          hasBottomNav: widget.hasBottomNav,
          onSelectNavPlace: widget.onSelectNavPlace,
        );
      }
    }

    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final totals = ref.watch(v3ActiveMonthSpendTotalsProvider);
    final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
    final hasAnyBudgetHistory = budgetRows.any(
      (r) =>
          normalizeBudgetTotal(r.total) != null ||
          decodeBudgetCategoryMap(r.categoryJson).isNotEmpty,
    );
    final isDayOne =
        allSpends.isEmpty && !totals.hasBudget && !hasAnyBudgetHistory;

    final topInset = MediaQuery.paddingOf(context).top;
    final headerTopPad = math.max(
      V3Size.sheetTopClearance,
      topInset + V3Space.md,
    );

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

    Widget buildScaffold(BuildContext scaffoldCtx) {
      if (isDayOne) {
        final now = ref.watch(homeClockNowProvider);
        final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
        final zonedNow =
            (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
        final isCurrentMonth = totals.month == formatBudgetMonthKey(zonedNow);
        final displayDate = isCurrentMonth
            ? zonedNow
            : DateTime(totals.year, totals.monthNumber, 1);

        return V3Scaffold(
          key: V3SpendsPage.pageKey,
          controller: _effectiveScrollController,
          hasBottomNav: widget.hasBottomNav,
          topPadding: headerTopPad,
          headerGap: V3Space.sheetTopPadding,
          bottomBar: bottomBar,
          header: Builder(
            builder: (headerCtx) => GestureDetector(
              key: V3SpendsPage.debugIncomeEntryKey,
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onLongPress: _effectiveDebugMode
                  ? () => V3DebugIncome.pushIfDebug(
                        headerCtx,
                        isDebugOverride: _effectiveDebugMode,
                        hasBottomNav: widget.hasBottomNav,
                        onSelectNavPlace: widget.onSelectNavPlace,
                      )
                  : null,
              child: V3PageHeader(
                title: 'Spends',
                onBack: () => Navigator.of(headerCtx).maybePop(),
                backButtonKey: V3SpendsPage.backButtonKey,
                trailing: _buildMonthPill(headerCtx, totals.monthName),
              ),
            ),
          ),
          body: Builder(
            builder: (bodyCtx) => _V3SpendsDayOneBody(
              totals: totals,
              displayDate: displayDate,
              onTapAddIncome: () => _openAddIncomeStub(bodyCtx),
              onTapSetBudget: () => _openBudgetSetup(bodyCtx),
              onTapAddFirstSpend: () => _openAddFirstSpend(bodyCtx),
            ),
          ),
        );
      }

      final whoSpent = ref.watch(v3ActiveWhoSpentProvider);
      final categoryRows = ref.watch(v3ActiveCategorySpendRowsProvider);
      final headerData = ref.watch(v3HomeHeaderProvider);
      final filter = ref.watch(v3SpendsFilterProvider);
      final hasActiveAllFilters =
          filter.hasActiveAllTabFilters(viewedMonth: totals.month);
      final filteredSpendCount = hasActiveAllFilters
          ? ref.watch(v3FilteredAllTabSpendsProvider).length
          : totals.spendCount;

      final now = ref.watch(homeClockNowProvider);
      final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
      final zonedNow =
          (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
      final currentMonthKey = formatBudgetMonthKey(zonedNow);
      final prevMonthKey = previousReportMonthKey(currentMonthKey);
      final reachableReportMonths = ref.watch(v3ReachableReportMonthsProvider);
      final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
      final viewerUserId = headerData.currentUserId ?? 'local_user';
      final viewerHasSeenPrevReport = moneyDateMarks.any(
        (m) => m.month == prevMonthKey && m.userId == viewerUserId,
      );
      final showMonthEndReportLink = totals.month == currentMonthKey &&
          zonedNow.day <= 7 &&
          reachableReportMonths.contains(prevMonthKey) &&
          !viewerHasSeenPrevReport;
      final MonthReport? prevMonthReport = showMonthEndReportLink
          ? ref.watch(v3ReportForMonthProvider(prevMonthKey))
          : null;

      return V3Scaffold.slivers(
        key: V3SpendsPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: headerTopPad,
        headerGap: V3Space.sheetTopPadding,
        bottomBar: bottomBar,
        header: Builder(
          builder: (headerCtx) => GestureDetector(
            key: V3SpendsPage.debugIncomeEntryKey,
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onLongPress: _effectiveDebugMode
                ? () => V3DebugIncome.pushIfDebug(
                      headerCtx,
                      isDebugOverride: _effectiveDebugMode,
                      hasBottomNav: widget.hasBottomNav,
                      onSelectNavPlace: widget.onSelectNavPlace,
                    )
                : null,
            child: V3PageHeader(
              title: 'Spends',
              onBack: () => Navigator.of(headerCtx).maybePop(),
              backButtonKey: V3SpendsPage.backButtonKey,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildMonthPill(headerCtx, totals.monthName),
                  V3HeaderIconButton(
                    key: V3SpendsPage.searchButtonKey,
                    semanticLabel: 'Search spends',
                    filled: false,
                    onTap: () => _openSearchPage(headerCtx),
                    icon: V3Icons.of(
                      V3IconKey.search,
                      size: V3Size.navIcon,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bodySlivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Builder(
                  builder: (cardCtx) => V3SpendsBudgetCard(
                    totals: totals,
                    onEditBudget: () => _openBudgetSetup(cardCtx),
                  ),
                ),
                const SizedBox(height: V3Space.lg),
                RepaintBoundary(
                  child: _V3WhoSpentSection(
                    whoSpent: whoSpent,
                    viewerAvatar: headerData.viewer,
                    partnerAvatar: headerData.partner ??
                        V3AvatarPerson(name: whoSpent.partner.label),
                  ),
                ),
                const SizedBox(height: V3Space.lg),
                ValueListenableBuilder<V3SpendsTab>(
                  valueListenable: _selectedTabNotifier,
                  builder: (_, activeTab, _) => _V3SpendsTabsHeader(
                    key: _tabsHeaderAnchorKey,
                    selectedTab: activeTab,
                    rightReadout: _rightReadoutForTab(
                      tab: activeTab,
                      totals: totals,
                      categoryCount: categoryRows.length,
                      allTabSpendCount: activeTab == V3SpendsTab.all
                          ? filteredSpendCount
                          : totals.spendCount,
                    ),
                    onSelectTab: (tab) {
                      if (tab == V3SpendsTab.all) {
                        ref
                            .read(v3SpendsAllSortProvider.notifier)
                            .resetToDefault();
                      }
                      if (_selectedTabNotifier.value == tab) return;
                      _selectedTabNotifier.value = tab;
                    },
                  ),
                ),
                const SizedBox(height: V3Space.gridGap),
              ],
            ),
          ),
          ..._buildTabSlivers(
            scaffoldCtx,
            monthKey: totals.month,
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  V3BiggestSpendsSection(
                    onSeeAll: () => _handleSeeAllBiggestSpends(scaffoldCtx),
                    onTapSpend: (expense) =>
                        _openSpendDetail(scaffoldCtx, expense),
                  ),
                  V3SpendsBillsSection(
                    onOpenAllBills: () => openV3Bills(scaffoldCtx),
                  ),
                  if (prevMonthReport != null)
                    _V3SpendsMonthEndReportSection(
                      report: prevMonthReport,
                      onOpenReport: () => V3MonthReportSheet.show(
                        context: scaffoldCtx,
                        month: prevMonthReport.month,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (V3ToastHost.maybeOf(context) != null) {
      return buildScaffold(context);
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: Builder(
        builder: buildScaffold,
      ),
    );
  }
}

/// Top budget hero card on the v3 Spends page (`486:13469`, `486:14549`).
class V3SpendsBudgetCard extends StatelessWidget {
  final MonthSpendTotals totals;
  final VoidCallback onEditBudget;

  const V3SpendsBudgetCard({
    super.key,
    required this.totals,
    required this.onEditBudget,
  });

  String _composeSemanticSummary() {
    final spentStr = '₹${formatCoveAmount(totals.spent)}';
    final month = totals.monthName;
    if (!totals.hasBudget) {
      return 'Spent in $month: $spentStr. Day-to-day spends, bills and EMIs not included.';
    }
    final budgetStr = '₹${formatCoveAmount(totals.budget!)}';
    final paceStr = '₹${formatCoveAmount(totals.pace, compact: true)}';
    if (totals.isOverBudget) {
      final overStr = '₹${formatCoveAmount(totals.overBy, compact: true)}';
      final ranDay = totals.ranOutDate?.day ?? totals.daysElapsed;
      final nextMon = shortSpendMonthName(totals.nextMonthStart.month);
      return 'Spent in $month: $spentStr of $budgetStr budget, over by $overStr. '
          'Ran out $ranDay ${totals.monthShort}, pace $paceStr a day. '
          'Hold big spends till 1 $nextMon.';
    }
    final leftVal = (totals.left ?? 0.0) < 0 ? 0.0 : (totals.left ?? 0.0);
    final leftStr = '₹${formatCoveAmount(leftVal, compact: true)}';
    final keepStr = '₹${formatCoveAmount(totals.keepTo ?? 0, compact: true)}';
    if (totals.isHeadingOver && totals.runsOutDate != null) {
      return 'Spent in $month: $spentStr of $budgetStr budget. '
          'At $paceStr a day, runs out ${totals.runsOutDate!.day} ${totals.monthShort}. '
          '$leftStr left, keep to $keepStr a day.';
    }
    return 'Spent in $month: $spentStr of $budgetStr budget. '
        '$leftStr left, pace $paceStr a day, keep to $keepStr a day, '
        'lasts till ${totals.daysInMonth} ${totals.monthShort}.';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final monthUpper = 'SPENT IN ${totals.monthName.toUpperCase()}';

    final titleText = Text(
      monthUpper,
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );

    final editButton = _EditBudgetActionButton(onTap: onEditBudget);

    final heroSpent = CoveAmount(
      amount: totals.spent,
      compact: false,
      style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
      color: V3Colors.ink,
    );

    final Widget? budgetSlash = totals.hasBudget
        ? Text(
            '/₹${formatCoveAmount(totals.budget!)}',
            style: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          )
        : null;

    final Widget heroBlock;
    if (budgetSlash == null) {
      heroBlock = V3MonoFloorBox.figureOnly(child: heroSpent);
    } else if (textScale > 1.35) {
      heroBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3MonoFloorBox.figureOnly(child: heroSpent),
          const SizedBox(height: V3Space.xxs),
          budgetSlash,
        ],
      );
    } else {
      heroBlock = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            heroSpent,
            const SizedBox(width: V3Space.navPadding),
            budgetSlash,
          ],
        ),
      );
    }

    return V3WidgetCard(
      key: V3SpendsPage.budgetCardKey,
      variant: V3CardVariant.paper,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top row: SPENT IN <MONTH> + Edit budget (>= 48x48dp target).
          Padding(
            padding: const EdgeInsets.only(
              left: V3Space.pageMargin,
              right: V3Space.sm,
              top: V3Space.navPadding,
            ),
            child: textScale > 1.35
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V3Space.sm,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          top: V3Space.cardPadding,
                          bottom: V3Space.xs,
                        ),
                        child: ExcludeSemantics(child: titleText),
                      ),
                      editButton,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: ExcludeSemantics(child: titleText),
                      ),
                      editButton,
                    ],
                  ),
          ),
          // Spoken summary node covering the spent figure, note, arc, and stats
          // as one calm sentence (Rule 7), ordered before "Edit budget".
          Semantics(
            sortKey: const OrdinalSortKey(0.0),
            container: true,
            label: _composeSemanticSummary(),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.pageMargin,
                  ),
                  child: heroBlock,
                ),
                const SizedBox(height: V3Space.xs),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.pageMargin,
                  ),
                  child: Text(
                    'Day-to-day spends. Bills and EMIs not included.',
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ),
                if (totals.hasBudget) ...[
                  const SizedBox(height: V3Space.cardPadding),
                  V3ArcGauge.spend(
                    daysInMonth: totals.daysInMonth,
                    currentDay: totals.daysElapsed.clamp(1, totals.daysInMonth),
                    monthShort: totals.monthShort,
                    depletionDay: totals.budgetDepletionDate?.day,
                    isOverBudget: totals.isOverBudget,
                    showToday: !totals.isCompletedMonth && totals.daysElapsed > 0,
                  ),
                  const SizedBox(height: V3Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.pageMargin,
                    ),
                    child: _BudgetStatsRow(totals: totals),
                  ),
                ],
                const SizedBox(height: V3Space.pageMargin),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditBudgetActionButton extends StatelessWidget {
  final VoidCallback onTap;

  const _EditBudgetActionButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      sortKey: const OrdinalSortKey(1.0),
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Edit budget',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3SpendsPage.editBudgetButtonKey,
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.gridGap),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3Icons.of(
                    V3IconKey.edit,
                    size: V3Size.linkArrow,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.xs),
                  Text(
                    'Edit budget',
                    style: V3Text.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BudgetStatsRow extends StatelessWidget {
  final MonthSpendTotals totals;

  const _BudgetStatsRow({required this.totals});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isOver = totals.isOverBudget;
    final nextMonthShort = shortSpendMonthName(totals.nextMonthStart.month);

    final col1 = isOver
        ? _BudgetStatCell(
            label: 'Over by',
            amount: totals.overBy,
            amountColor: V3Colors.burnt,
          )
        : _BudgetStatCell(
            label: 'Left',
            amount: (totals.left ?? 0.0) < 0 ? 0.0 : (totals.left ?? 0.0),
          );

    final col2 = _BudgetStatCell(
      label: 'Your pace',
      amount: totals.pace,
      unitSuffix: 'a day',
    );

    final col3 = isOver
        ? _BudgetStatCell.words(
            label: 'Till 1 $nextMonthShort',
            wordValue: 'Hold big spends',
          )
        : _BudgetStatCell(
            label: 'Keep to',
            amount: totals.keepTo ?? 0,
            unitSuffix: 'a day',
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackVertically =
            textScale > 1.35 || constraints.maxWidth < 215.0;
        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              col1,
              const SizedBox(height: V3Space.gridGap),
              col2,
              const SizedBox(height: V3Space.gridGap),
              col3,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 9, child: col1),
            const SizedBox(width: V3Space.sm),
            Expanded(flex: 10, child: col2),
            const SizedBox(width: V3Space.sm),
            Expanded(flex: 13, child: col3),
          ],
        );
      },
    );
  }
}

class _BudgetStatCell extends StatelessWidget {
  final String label;
  final num? amount;
  final Color amountColor;
  final String? unitSuffix;
  final String? wordValue;

  const _BudgetStatCell({
    required this.label,
    required num this.amount,
    this.amountColor = V3Colors.ink,
    this.unitSuffix,
  }) : wordValue = null;

  const _BudgetStatCell.words({
    required this.label,
    required String this.wordValue,
  })  : amount = null,
        amountColor = V3Colors.ink,
        unitSuffix = null;

  @override
  Widget build(BuildContext context) {
    final labelWidget = V3InlineMonoText(
      text: label,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final Widget valueWidget;
    if (wordValue != null) {
      valueWidget = Text(
        wordValue!,
        style: V3Text.pill.copyWith(color: V3Colors.ink),
      );
    } else {
      final figure = CoveAmount(
        amount: amount!,
        compact: true,
        style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
        color: amountColor,
      );
      if (unitSuffix == null) {
        valueWidget = V3MonoFloorBox.figureOnly(child: figure);
      } else {
        valueWidget = V3MonoFloorBox.figureWithCaption(
          figure: figure,
          inlineGap: V3Space.xs,
          caption: Text(
            unitSuffix!,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        labelWidget,
        const SizedBox(height: V3Space.xxs),
        valueWidget,
      ],
    );
  }
}

class _V3WhoSpentSection extends StatelessWidget {
  final WhoSpentSummary whoSpent;
  final V3AvatarPerson viewerAvatar;
  final V3AvatarPerson partnerAvatar;

  const _V3WhoSpentSection({
    required this.whoSpent,
    required this.viewerAvatar,
    required this.partnerAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final youCard = _V3WhoSpentCard(
      key: V3SpendsPage.whoSpentYouCardKey,
      person: viewerAvatar,
      share: whoSpent.viewer,
    );
    final partnerCard = _V3WhoSpentCard(
      key: V3SpendsPage.whoSpentPartnerCardKey,
      person: partnerAvatar,
      share: whoSpent.partner,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'WHO SPENT',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final stackVertically =
                textScale > 1.35 || constraints.maxWidth < 260.0;
            if (stackVertically) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  youCard,
                  const SizedBox(height: V3Space.gridGap),
                  partnerCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: youCard),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: partnerCard),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _V3WhoSpentCard extends StatelessWidget {
  final V3AvatarPerson person;
  final PersonSpendShare share;

  const _V3WhoSpentCard({
    super.key,
    required this.person,
    required this.share,
  });

  @override
  Widget build(BuildContext context) {
    final amountStr = '₹${formatCoveAmount(share.amount)}';
    final summary =
        '${share.label} spent $amountStr, ${share.sharePercent} percent of total.';

    // Snapped from Figma 20px (`486:13490`) to handoff display step 22 (`planTitle`).
    final amountStyle = V3Text.planTitle.copyWith(
      fontWeight: FontWeight.w400,
    );

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.cardPadding),
      semanticLabel: summary,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                V3AvatarStack(
                  people: <V3AvatarPerson>[person],
                  size: V3AvatarSize.s28,
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: Text(
                    share.label,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(width: V3Space.xs),
                Text(
                  '${share.sharePercent}%',
                  style: V3Text.monoSmall.copyWith(
                    color: V3Colors.graphite,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            V3MonoFloorBox.figureOnly(
              child: CoveAmount(
                amount: share.amount,
                compact: false,
                style: amountStyle,
                color: V3Colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V3SpendsTabsHeader extends StatelessWidget {
  final V3SpendsTab selectedTab;
  final String rightReadout;
  final ValueChanged<V3SpendsTab> onSelectTab;

  const _V3SpendsTabsHeader({
    super.key,
    required this.selectedTab,
    required this.rightReadout,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final chipsWrap = Wrap(
      spacing: V3Space.sm,
      runSpacing: V3Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final tab in V3SpendsTab.values)
          V3Chip.solid(
            key: V3SpendsPage.tabChipKey(tab),
            label: tab.label,
            selected: tab == selectedTab,
            onSelected: (_) => onSelectTab(tab),
          ),
      ],
    );

    final countText = V3InlineMonoText(
      key: V3SpendsPage.tabRightCountKey,
      text: rightReadout,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        color: V3Colors.graphite,
        fontWeight: FontWeight.w400,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ink,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        const SizedBox(height: V3Space.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final singleRow =
                constraints.maxWidth >= 330.0 && textScale <= 1.15;
            if (singleRow) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: chipsWrap),
                  const SizedBox(width: V3Space.sm),
                  countText,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                chipsWrap,
                const SizedBox(height: V3Space.xs),
                countText,
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Day-one empty body (`486:15382`) shown when the household has zero spends
/// and no monthly budget yet: the spends illustration (`486:15394`), then the
/// day caption.
class _V3SpendsDayOneBody extends StatelessWidget {
  final MonthSpendTotals totals;
  final DateTime displayDate;
  final VoidCallback onTapAddIncome;
  final VoidCallback onTapSetBudget;
  final VoidCallback onTapAddFirstSpend;

  const _V3SpendsDayOneBody({
    required this.totals,
    required this.displayDate,
    required this.onTapAddIncome,
    required this.onTapSetBudget,
    required this.onTapAddFirstSpend,
  });

  @override
  Widget build(BuildContext context) {
    final dow = _kShortWeekdaysUpper[(displayDate.weekday - 1).clamp(0, 6)];
    final monUpper = totals.monthShort.toUpperCase();
    final dayCaption =
        'DAY ${totals.daysElapsed}/${totals.daysInMonth} · $dow ${displayDate.day} $monUpper';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: V3Space.cardPadding),
        const V3DayOnePicture(V3Art.spends),
        // The frame has 24 from the picture to the day caption.
        const SizedBox(height: V3Space.xs),
        V3InlineMonoText(
          text: dayCaption,
          proseStyle: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.sm),
        V3MonoFloorBox.figureOnly(
          child: CoveAmount(
            amount: totals.spent,
            compact: false,
            style: V3Text.monoAmountInput,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Nothing spent yet. Three steps and Cove keeps count for both of you.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xl),
        Semantics(
          header: true,
          child: Text(
            'START HERE',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        _V3DayOneStepCard(
          key: V3SpendsPage.dayOneStepKey(1),
          icon: V3PrimaryIconKey.income,
          title: 'Add your income',
          subtitle: 'Cove fits the budget to your pay.',
          stepNumber: '01',
          onTap: onTapAddIncome,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3DayOneStepCard(
          key: V3SpendsPage.dayOneStepKey(2),
          icon: V3PrimaryIconKey.budget,
          title: 'Set a monthly budget',
          subtitle: 'Cove turns it into a daily amount.',
          stepNumber: '02',
          onTap: onTapSetBudget,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3DayOneStepCard(
          key: V3SpendsPage.dayOneStepKey(3),
          icon: V3PrimaryIconKey.spend,
          title: 'Add your first spend',
          subtitle: 'How much, who paid. Done.',
          stepNumber: '03',
          onTap: onTapAddFirstSpend,
        ),
        const SizedBox(height: V3Space.pageMargin),
        Text(
          'You add everything yourself. Cove never reads your bank, SMS or email.',
          style: V3Text.small.copyWith(color: V3Colors.midText),
        ),
      ],
    );
  }
}

class _V3DayOneStepCard extends StatelessWidget {
  final V3PrimaryIconKey icon;
  final String title;
  final String subtitle;
  final String stepNumber;
  final VoidCallback onTap;

  const _V3DayOneStepCard({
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
    final iconWidget = V3PrimaryIcon(
      icon: icon,
      size: V3Size.primaryIcon,
      excludeFromSemantics: true,
    );
    final stepBadge = Text(
      stepNumber,
      style: V3Text.monoSmall.copyWith(
        color: V3Colors.midText,
        fontWeight: FontWeight.w400,
      ),
    );
    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        Text(
          subtitle,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $stepNumber: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: textScale > 1.65
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      iconWidget,
                      stepBadge,
                    ],
                  ),
                  const SizedBox(height: V3Space.sm),
                  textColumn,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  iconWidget,
                  const SizedBox(width: V3Space.cardPadding),
                  Expanded(child: textColumn),
                  const SizedBox(width: V3Space.sm),
                  stepBadge,
                ],
              ),
      ),
    );
  }
}

/// Empty [V3Sheet] stub containing zero invented copy (`V3.2f` items 1 & 5)
/// that closes cleanly when tapped, dragged down, or dismissed via the grabber
/// or scrim.
class V3SpendsEmptyStubSheet extends StatelessWidget {
  final VoidCallback onDismiss;

  const V3SpendsEmptyStubSheet({
    super.key,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      onDismiss: onDismiss,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onDismiss,
        child: const SizedBox(
          width: double.infinity,
          height: V3Size.minTapTarget,
        ),
      ),
    );
  }
}

/// [SliverOffstage] subclass for [V3SpendsPage] sub-tabs that keeps a stable
/// relayout boundary (`parentUsesSize: true`) and preserves the child sliver's
/// last onstage [SliverConstraints] while offstage unless viewport dimensions
/// change, avoiding redundant full-subtree relayouts across all three tabs on
/// every tab switch.
class _V3TabOffstageSliver extends SliverOffstage {
  const _V3TabOffstageSliver({
    required super.offstage,
    required Widget super.sliver,
  });

  @override
  RenderSliverOffstage createRenderObject(BuildContext context) =>
      _RenderV3TabOffstageSliver(offstage: offstage);
}

class _RenderV3TabOffstageSliver extends RenderSliverOffstage {
  _RenderV3TabOffstageSliver({required super.offstage});

  RenderSliver? _laidOutChild;
  SliverConstraints? _cachedChildConstraints;

  @override
  void performLayout() {
    assert(child != null);
    final currentChild = child!;
    if (!offstage) {
      currentChild.layout(constraints, parentUsesSize: true);
      _laidOutChild = currentChild;
      _cachedChildConstraints = constraints;
      geometry = currentChild.geometry;
      return;
    }
    final cached =
        identical(_laidOutChild, currentChild) ? _cachedChildConstraints : null;
    final effectiveConstraints = cached != null &&
            cached.crossAxisExtent == constraints.crossAxisExtent &&
            cached.viewportMainAxisExtent ==
                constraints.viewportMainAxisExtent &&
            cached.axisDirection == constraints.axisDirection
        ? cached
        : constraints;
    currentChild.layout(effectiveConstraints, parentUsesSize: true);
    _laidOutChild = currentChild;
    _cachedChildConstraints = effectiveConstraints;
    geometry = SliverGeometry.zero;
  }
}

/// Month-end report link rendered on [V3SpendsPage] during the month-end window
/// when the preceding completed month has a report ready and the current viewer
/// has not yet marked it seen (`V3.3g` item 4 & item 6; `spends.js:49`).
class _V3SpendsMonthEndReportSection extends StatelessWidget {
  final MonthReport report;
  final VoidCallback onOpenReport;

  const _V3SpendsMonthEndReportSection({
    required this.report,
    required this.onOpenReport,
  });

  @override
  Widget build(BuildContext context) {
    final header = report.header;
    final linkTitle = '${header.monthName} report is ready';
    final spentStr = '₹${formatCoveAmount(header.spent)} spent';
    final subline = header.budgetStatusLine != null
        ? '$spentStr · ${header.budgetStatusLine}'
        : spentStr;
    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ColoredBox(
            color: V3Colors.ink,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
          const SizedBox(height: V3Space.sm),
          Semantics(
            container: true,
            button: true,
            enabled: true,
            onTap: onOpenReport,
            label: '$linkTitle, $subline',
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: V3SpendsPage.monthEndReportLinkKey,
                customBorder: shape,
                onTap: onOpenReport,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.rowHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: V3Space.gridGap,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const V3PrimaryIcon(
                          icon: V3PrimaryIconKey.report,
                          size: V3Size.iconPlate,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: V3Space.gridGap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                linkTitle,
                                style: V3Text.rowTitle.copyWith(
                                  color: V3Colors.ink,
                                ),
                              ),
                              const SizedBox(height: V3Space.xxs),
                              V3InlineMonoText(
                                text: subline,
                                proseStyle: V3Text.small.copyWith(
                                  color: V3Colors.graphite,
                                ),
                                monoStyle: V3Text.monoSmall.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: V3Colors.graphite,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: V3Space.sm),
                        V3Icons.of(
                          V3IconKey.chevronRight,
                          size: V3Size.chevron,
                          color: V3Colors.graphite,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
