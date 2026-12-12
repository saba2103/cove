import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/share_gate.dart' show ShareKind;
import '../privacy/v3_partner_share_note.dart';


import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../widgets/v3_widgets.dart';
import '../view/v3_view_pill.dart';
import '../view/v3_view_scope.dart';
import 'saving_view.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'v3_bring_in_sheet.dart' show openBringInFlow;
import 'v3_did_you_put_it_in_sheet.dart';
import 'v3_update_values_sheet.dart';
import 'v3_saving_pickers.dart' show showV3SavingToast;
import 'saving_celebrations.dart';
import 'v3_goal_reached_card.dart';
import 'v3_goal_view.dart';
import 'v3_saving_celebration_page.dart';
import 'v3_saving_detail_sheet.dart';
import 'v3_holding_view.dart';
import 'v3_saving_sheets.dart';
import 'v3_savings_history_page.dart';
import 'v3_savings_page_sections.dart';

/// The one card that may sit on top of a page (`04-states-and-reminders.md`,
/// "One nudge at a time"), in priority order.
enum V3TopCardKind {
  missedPayment,
  missedSaving,
  goalReached,
  monthEndReport,
  payday,
  statementCheck,
}

/// Picks the single top card in the rule 5 order, or `null` when none applies.
V3TopCardKind? resolveV3TopCard({
  bool missedPayment = false,
  bool missedSaving = false,
  bool goalReached = false,
  bool monthEndReport = false,
  bool payday = false,
  bool statementCheck = false,
}) {
  if (missedPayment) return V3TopCardKind.missedPayment;
  if (missedSaving) return V3TopCardKind.missedSaving;
  if (goalReached) return V3TopCardKind.goalReached;
  if (monthEndReport) return V3TopCardKind.monthEndReport;
  if (payday) return V3TopCardKind.payday;
  if (statementCheck) return V3TopCardKind.statementCheck;
  return null;
}

/// Which Savings tab is showing (`486:24091` Goals, `486:23678` Portfolio).
enum V3SavingsTab { goals, portfolio }

/// Cove v3 Savings page (`V3.6d`; Figma `486:24091` Goals tab, `486:23678`
/// Portfolio tab, `486:25090` missed saving on top, `486:35875` Day one).
///
/// Two layouts, each exactly as its frames show it:
/// - **Usual** (`486:24091` / `486:23678`): "Saved from pay", the white
///   "Worth now" card with the growth chart, the Emergency fund block, the
///   Goals / Portfolio tabs (goal cards with a photo slot), Coming up, History.
/// - **Missed saving on top** (`486:25090`): the missed-saving card, "Saved
///   together" (Now / Invested), "Who put it in", the tabs (goal cards with a
///   ring), Coming up, History and "All history".
///
/// Only Savings-page nudges compete for the top slot here (the missed saving);
/// missed bills and EMIs sit on Home and Loans per `04-states-and-reminders.md`.
class V3SavingsPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/savings';

  static const ValueKey<String> pageKey = ValueKey<String>('v3_savings_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_savings_back_button');
  static const ValueKey<String> headerAddButtonKey =
      ValueKey<String>('v3_savings_header_add');
  static const ValueKey<String> missedCardKey =
      ValueKey<String>('v3_savings_missed_card');
  static const ValueKey<String> missedPutItInKey =
      ValueKey<String>('v3_savings_missed_put_it_in');
  static const ValueKey<String> missedSkipKey =
      ValueKey<String>('v3_savings_missed_skip');
  static const ValueKey<String> celebrationCardKey =
      ValueKey<String>('v3_savings_celebration_card');
  static const ValueKey<String> goalReachedCardKey =
      ValueKey<String>('v3_savings_goal_reached_card');
  static const ValueKey<String> savedFromPayKey =
      ValueKey<String>('v3_savings_saved_from_pay');
  static const ValueKey<String> savedFromPayBarKey =
      ValueKey<String>('v3_savings_saved_from_pay_bar');
  static const ValueKey<String> worthCardKey =
      ValueKey<String>('v3_savings_worth_card');
  static const ValueKey<String> valuesFromLinkKey =
      ValueKey<String>('v3_savings_values_from_link');
  static const ValueKey<String> growthChartKey =
      ValueKey<String>('v3_savings_growth_chart');
  static const ValueKey<String> emergencyFundKey =
      ValueKey<String>('v3_savings_emergency_fund');
  static const ValueKey<String> raiseGoalButtonKey =
      ValueKey<String>('v3_savings_raise_goal');
  static const ValueKey<String> keepGoalButtonKey =
      ValueKey<String>('v3_savings_keep_goal');
  static const ValueKey<String> savedTogetherKey =
      ValueKey<String>('v3_savings_saved_together');
  static const ValueKey<String> whoPutItInKey =
      ValueKey<String>('v3_savings_who_put_it_in');
  static const ValueKey<String> tabsKey = ValueKey<String>('v3_savings_tabs');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_savings_subtitle');
  static const ValueKey<String> goalsTabKey =
      ValueKey<String>('v3_savings_tab_goals');
  static const ValueKey<String> portfolioTabKey =
      ValueKey<String>('v3_savings_tab_portfolio');
  static const ValueKey<String> newGoalTileKey =
      ValueKey<String>('v3_savings_new_goal');
  static const ValueKey<String> bringInRowKey =
      ValueKey<String>('v3_savings_bring_in_row');
  static const ValueKey<String> kindStripKey =
      ValueKey<String>('v3_savings_kind_strip');
  static const ValueKey<String> comingUpKey =
      ValueKey<String>('v3_savings_coming_up');
  static const ValueKey<String> comingUpCardsKey =
      ValueKey<String>('v3_savings_coming_up_cards');
  static const ValueKey<String> historyKey =
      ValueKey<String>('v3_savings_history');
  static const ValueKey<String> allHistoryKey =
      ValueKey<String>('v3_savings_all_history');
  static const ValueKey<String> dayOneBodyKey =
      ValueKey<String>('v3_savings_day_one');
  static const ValueKey<String> stubSheetKey =
      ValueKey<String>('v3_savings_stub_sheet');

  static ValueKey<String> goalCardKey(String goalId) =>
      ValueKey<String>('v3_savings_goal_$goalId');
  static ValueKey<String> goalRingKey(String goalId) =>
      ValueKey<String>('v3_savings_goal_ring_$goalId');
  static ValueKey<String> goalPhotoSlotKey(String goalId) =>
      ValueKey<String>('v3_savings_goal_photo_$goalId');
  static ValueKey<String> kindRowKey(String kindKey) =>
      ValueKey<String>('v3_savings_kind_$kindKey');
  static ValueKey<String> comingUpRowKey(String dueOn, String sipId) =>
      ValueKey<String>('v3_savings_coming_up_${sipId}_$dueOn');
  static ValueKey<String> comingUpTickKey(String dueOn, String sipId) =>
      ValueKey<String>('v3_savings_coming_up_tick_${sipId}_$dueOn');
  static ValueKey<String> historyMonthKey(String monthKey) =>
      ValueKey<String>('v3_savings_history_month_$monthKey');
  static ValueKey<String> historyRowKey(String entryId) =>
      ValueKey<String>('v3_savings_history_row_$entryId');
  static ValueKey<String> dayOneStepKey(int step) =>
      ValueKey<String>('v3_savings_day_one_step_$step');

  /// History months shown on the page; the rest sit behind "All history".
  static const int historyMonthsOnPage = 2;

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final V3SavingsTab initialTab;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// Test hooks. When `null`: goal and kind push the V3.6e pages, Update
  /// values, Did you put it in and Skip use the V3.6f sheets and writes, and
  /// All history pushes [V3SavingsHistoryPage] (V3.16e).
  final ValueChanged<String>? onOpenGoal;
  final ValueChanged<String>? onOpenKind;
  final VoidCallback? onOpenUpdateValues;
  final ValueChanged<V3ComingUpSipItem>? onOpenDidYouPutItIn;

  /// Test hook: a SIP or saving row was tapped (`V3.10e`).
  final ValueChanged<String>? onOpenSavingDetail;
  final ValueChanged<V3ComingUpSipItem>? onSkipThisMonth;
  final VoidCallback? onOpenAllHistory;

  /// A toast to show once the page is up (Bring in's "Brought in" with Undo,
  /// `V3.6g`, when Savings opens fresh on top of the sheet).
  final CoveToastEntry? toastOnOpen;

  const V3SavingsPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.initialTab = V3SavingsTab.goals,
    this.onSelectNavPlace,
    this.onOpenGoal,
    this.onOpenKind,
    this.onOpenUpdateValues,
    this.onOpenDidYouPutItIn,
    this.onOpenSavingDetail,
    this.onSkipThisMonth,
    this.onOpenAllHistory,
    this.toastOnOpen,
  });

  /// Pushes the Savings page with a swipe-back route (Money page "Savings"
  /// row, "Saved so far", Home widgets, notification taps).
  static Future<void> push(
    BuildContext context, {
    bool hasBottomNav = true,
    V3SavingsTab initialTab = V3SavingsTab.goals,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
    CoveToastEntry? toastOnOpen,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => V3SavingsPage(
          hasBottomNav: hasBottomNav,
          initialTab: initialTab,
          onSelectNavPlace: onSelectNavPlace,
          toastOnOpen: toastOnOpen,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SavingsPage> createState() => _V3SavingsPageState();
}

class _V3SavingsPageState extends ConsumerState<V3SavingsPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  late V3SavingsTab _tab = widget.initialTab;
  bool _efBusy = false;

  ScrollController get _scrollController =>
      widget.scrollController ?? _fallbackScrollController;


  @override
  void initState() {
    super.initState();
    final toast = widget.toastOnOpen;
    if (toast != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        (_localToastHostKey.currentState ?? V3ToastHost.maybeOf(context))
            ?.show(toast);
      });
    }
  }

  @override
  void dispose() {
    _fallbackScrollController.dispose();
    super.dispose();
  }

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void _scrollToTop(BuildContext context) {
    final controller = _scrollController;
    if (!controller.hasClients || controller.offset <= 0.0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0.0);
    } else {
      controller.animateTo(0.0, duration: V3Motion.quick, curve: V3Motion.easing);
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
    final now = ref.homeNow();
    await V3AddFlow.show(context, anchor: now);
  }

  Future<void> _openAddSaving(BuildContext context) async {
    await openAddSaving(context, toastHost: _toastHost(context));
  }

  Future<void> _openAddGoal(BuildContext context) async {
    await openAddGoal(context, toastHost: _toastHost(context));
  }

  Future<void> _openBringIn(BuildContext context) async {
    final launcher = ref.read(v3BringInFlowLauncherProvider);
    if (launcher != null) {
      await launcher(context);
      return;
    }
    await openBringInFlow(context, toastHost: _toastHost(context));
  }

  void _openGoal(BuildContext context, V3GoalMaths goal) {
    if (widget.onOpenGoal != null) {
      widget.onOpenGoal!(goal.id);
      return;
    }
    unawaited(_pushGoal(context, goal.id));
  }

  void _openKind(BuildContext context, V3HoldingByKind holding) {
    if (widget.onOpenKind != null) {
      widget.onOpenKind!(holding.kindKey);
      return;
    }
    // V3.14e: a holding opens as its sheet over Savings (44).
    unawaited(V3HoldingItem.open(context, holding.kindKey));
  }

  Future<void> _pushGoal(BuildContext context, String goalId) =>
      V3GoalItem.open(context, goalId);

  void _openUpdateValues(BuildContext context) {
    if (widget.onOpenUpdateValues != null) {
      widget.onOpenUpdateValues!();
      return;
    }
    unawaited(openUpdateValuesSheet(context, toastHost: _toastHost(context)));
  }

  void _openDidYouPutItIn(BuildContext context, V3ComingUpSipItem viewItem) {
    // A person's view shows half of a joint SIP; what goes in is the whole
    // instalment (V3.15e), so the sheet gets the household's item.
    final item = findSavingSipItem(
          ref,
          subscriptionId: viewItem.sip.subscriptionId,
          dueOn: viewItem.dueOn,
        ) ??
        viewItem;
    if (widget.onOpenDidYouPutItIn != null) {
      widget.onOpenDidYouPutItIn!(item);
      return;
    }
    unawaited(
      openDidYouPutItInSheet(context, item: item, toastHost: _toastHost(context)),
    );
  }

  void _skipThisMonth(BuildContext context, V3ComingUpSipItem item) {
    if (widget.onSkipThisMonth != null) {
      widget.onSkipThisMonth!(item);
      return;
    }
    unawaited(
      skipSavingInstalment(
        ref: ref,
        context: context,
        item: item,
        toastHost: _toastHost(context),
      ),
    );
  }

  void _openAllHistory(BuildContext context) {
    if (widget.onOpenAllHistory != null) {
      widget.onOpenAllHistory!();
      return;
    }
    unawaited(V3SavingsHistoryPage.push(context));
  }

  /// Every row that shows a SIP or a saving opens its detail (`V3.10e`).
  void _openSavingDetail(BuildContext context, String id) {
    if (widget.onOpenSavingDetail != null) {
      widget.onOpenSavingDetail!(id);
      return;
    }
    unawaited(openSavingDetail(context, id));
  }

  void _openComingUpRow(BuildContext context, V3ComingUpSipItem item) {
    _openSavingDetail(context, item.sip.subscriptionId);
  }

  // ---------------------------------------------------------------------------
  // Emergency fund (writes only on tap, through V3.6b's raise rule)
  // ---------------------------------------------------------------------------

  Future<void> _raiseEmergencyFund(
    BuildContext context,
    V3EmergencyFundSummary summary,
  ) async {
    if (_efBusy) return;
    setState(() => _efBusy = true);
    final host = _toastHost(context);
    final sizedShort =
        '₹${formatCoveAmount(summary.sizedForYou, compact: true)}';
    try {
      final result = await ref.read(savingsRepositoryProvider).raiseEmergencyFundGoal(
            goalId: summary.goal.id,
            newTargetAmount: summary.sizedForYou,
            nowOverride: ref.homeNow(),
          );
      if (!context.mounted) return;
      showV3SavingToast(
        context: context,
        toastHost: host,
        message: 'Emergency fund goal is $sizedShort now',
        onUndo: () => unawaited(result.undo()),
      );
    } finally {
      if (mounted) setState(() => _efBusy = false);
    }
  }

  void _keepEmergencyFund(BuildContext context, V3EmergencyFundSummary summary) {
    final targetShort =
        '₹${formatCoveAmount(summary.goalTarget, compact: true)}';
    showV3SavingToast(
      context: context,
      toastHost: _toastHost(context),
      message: 'Keeping $targetShort. You can change it anytime',
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  Widget _sorted(double order, Widget child) => Semantics(
        sortKey: OrdinalSortKey(order),
        container: true,
        explicitChildNodes: true,
        child: child,
      );

  Widget? _bottomBar(BuildContext hostContext) {
    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return _sorted(
      40.0,
      RepaintBoundary(
        child: Builder(
          builder: (navContext) => V3Nav(
            selected: V3NavPlace.money,
            onSelect: (place) => _handleNavSelect(navContext, place),
            onAdd: () => _handleNavAdd(navContext),
          ),
        ),
      ),
    );
  }

  Widget _buildPage(BuildContext hostContext) {
    // V3.15e: the page reads the tab's view (both tabs share it); Day one is
    // the household's.
    final scope = ref.watch(v3ViewScopeProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final goals = ref.watch(v3ViewActiveGoalsMathsProvider);
    final portfolio = ref.watch(v3ViewPortfolioSummaryProvider);
    final sips = ref.watch(v3SavingSipsProvider);
    final comingUp = ref.watch(v3ViewComingUpSummaryProvider);
    final history = ref.watch(v3ViewSavingHistoryGroupsProvider);

    final isDayOne = ref.watch(v3ActiveGoalsMathsProvider).isEmpty &&
        !ref.watch(v3PortfolioSummaryProvider).hasData &&
        sips.isEmpty;
    final topPad = V3Scaffold.backHeaderTopPaddingFor(hostContext);

    if (isDayOne) {
      return V3Scaffold(
        key: V3SavingsPage.pageKey,
        controller: _scrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.xl,
        bottomBar: _bottomBar(hostContext),
        header: _sorted(
          1.0,
          V3PageHeader(
            title: 'Savings',
            onBack: () => v3BackOrMoney(hostContext),
            backButtonKey: V3SavingsPage.backButtonKey,
          ),
        ),
        body: _sorted(
          2.0,
          V3SavingsDayOneBody(
            key: V3SavingsPage.dayOneBodyKey,
            onBringIn: () => _openBringIn(hostContext),
            onStartSip: () => _openAddSaving(hostContext),
            onSetGoal: () => _openAddGoal(hostContext),
          ),
        ),
      );
    }

    final missedItem = ref.watch(v3MissedSavingItemsProvider).firstOrNull;
    // V3.16e: a full emergency fund keeps its card; any other reached goal
    // shows the quiet card (692:33158) until it is closed or raised.
    final pending = ref.watch(v3SavingCelebrationCardProvider);
    final celebration = pending != null && pending.isFundFull ? pending : null;
    final reachedGoal =
        celebration == null ? ref.watch(v3GoalReachedQuietProvider) : null;
    final topCard = resolveV3TopCard(
      missedSaving: missedItem != null,
      goalReached: celebration != null || reachedGoal != null,
    );
    final missedLayout = topCard == V3TopCardKind.missedSaving;
    final celebrationOnTop = topCard == V3TopCardKind.goalReached;

    final slivers = <Widget>[];
    void addBox(double order, Widget child, {double gapAfter = 0}) {
      slivers.add(
        SliverToBoxAdapter(
          child: _sorted(
            order,
            Padding(
              padding: EdgeInsets.only(bottom: gapAfter),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      );
    }

    if (missedLayout) {
      addBox(
        2.0,
        V3MissedSavingCard(
          key: V3SavingsPage.missedCardKey,
          item: missedItem!,
          onPutItIn: () => _openDidYouPutItIn(hostContext, missedItem),
          onSkip: () => _skipThisMonth(hostContext, missedItem),
        ),
      );
      addBox(
        3.0,
        V3SavedTogetherSection(
          key: V3SavingsPage.savedTogetherKey,
          portfolio: portfolio,
          savedFromPay: ref.watch(v3ViewCurrentMonthSavedFromPayProvider),
        ),
        gapAfter: V3Space.lg,
      );
      if (hasPartner && scope.isTogether) {
        addBox(
          4.0,
          const V3WhoPutItInSection(key: V3SavingsPage.whoPutItInKey),
        );
      }
    } else {
      if (celebrationOnTop) {
        addBox(
          1.5,
          celebration != null
              ? V3SavingCelebrationCard(
                  key: V3SavingsPage.celebrationCardKey,
                  data: celebration,
                  toastHost: () => _toastHost(hostContext),
                )
              : V3GoalReachedQuietCard(
                  key: V3SavingsPage.goalReachedCardKey,
                  goal: reachedGoal!,
                  toastHost: () => _toastHost(hostContext),
                ),
          gapAfter: V3Space.lg,
        );
      }
      addBox(
        2.0,
        V3SavedFromPaySection(
          key: V3SavingsPage.savedFromPayKey,
          summary: ref.watch(v3ViewCurrentMonthSavedFromPayProvider),
        ),
        gapAfter: V3Space.lg,
      );
      if (portfolio.hasData) {
        addBox(
          3.0,
          V3WorthNowCard(
            key: V3SavingsPage.worthCardKey,
            portfolio: portfolio,
            projection: ref.watch(v3ViewSavingsProjectionProvider),
            onOpenValues: () => _openUpdateValues(hostContext),
          ),
        );
        // V3.15g: Who put it in under Worth now, Together only.
        if (hasPartner && scope.isTogether) {
          addBox(
            3.5,
            const Padding(
              padding: EdgeInsets.only(top: V3Space.lg),
              child: V3WhoPutItInSection(key: V3SavingsPage.whoPutItInKey),
            ),
          );
        }
      }
      // The emergency fund stays the household's: its goal is shared and its
      // actions change it (V3.15e).
      final ef = ref.watch(v3EmergencyFundSummaryProvider);
      if (ef != null) {
        addBox(
          4.0,
          V3EmergencyFundSection(
            key: V3SavingsPage.emergencyFundKey,
            summary: ef,
            busy: _efBusy,
            showActions: celebration == null,
            onRaise: () => _raiseEmergencyFund(hostContext, ef),
            onKeep: () => _keepEmergencyFund(hostContext, ef),
          ),
        );
      }
    }

    // Tabs.
    addBox(
      5.0,
      V3SavingsTabsHeader(
        key: V3SavingsPage.tabsKey,
        tab: _tab,
        portfolio: portfolio,
        onSelect: (tab) => setState(() => _tab = tab),
      ),
    );
    if (_tab == V3SavingsTab.goals) {
      slivers.add(
        _sortedSliver(
          6.0,
          V3GoalGridSliver(
            goals: goals,
            useRing: missedLayout,
            onOpenGoal: (goal) => _openGoal(hostContext, goal),
            onNewGoal: () => _openAddGoal(hostContext),
          ),
        ),
      );
    } else {
      slivers.add(
        _sortedSliver(
          6.0,
          V3PortfolioSliver(
            holdings: portfolio.holdings,
            onOpenKind: (holding) => _openKind(hostContext, holding),
            onBringIn: () => _openBringIn(hostContext),
          ),
        ),
      );
    }

    // Coming up.
    if (comingUp.displayItems.isNotEmpty) {
      addBox(
        7.0,
        V3SavingsComingUpSection(
          key: V3SavingsPage.comingUpKey,
          summary: comingUp,
          onTapRow: (item) => _openComingUpRow(hostContext, item),
          onTick: (item) => _openDidYouPutItIn(hostContext, item),
        ),
      );
    }

    // History.
    if (history.isNotEmpty) {
      final shown = history
          .take(V3SavingsPage.historyMonthsOnPage)
          .toList(growable: false);
      addBox(
        8.0,
        const V3Section(
          key: V3SavingsPage.historyKey,
          label: 'History',
          trailing: V3SectionMeta('Newest first'),
        ),
      );
      slivers.add(
        _sortedSliver(
          9.0,
          V3SavingsHistorySliver(
            groups: shown,
            referenceYear: ref.watch(homeClockNowProvider).year,
            onTapRow: (item) => _openSavingDetail(hostContext, item.entry.id),
          ),
        ),
      );
      addBox(
        10.0,
        Align(
          alignment: Alignment.centerRight,
          child: V3Button.quiet(
            key: V3SavingsPage.allHistoryKey,
            label: 'All history',
            onPressed: () => _openAllHistory(hostContext),
            trailing: const V3Icon(
              icon: V3IconKey.arrowRight,
              size: V3Size.linkArrow,
              color: V3Colors.midText,
              excludeFromSemantics: true,
            ),
          ),
        ),
      );
    }

    final goalCount = goals.length;
    return V3Scaffold.slivers(
      key: V3SavingsPage.pageKey,
      controller: _scrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.pageMargin,
      bottomBar: _bottomBar(hostContext),
      header: _sorted(
        1.0,
        V3PartnerShareNote(
          view: scope.view,
          kinds: const [ShareKind.savings],
          header: V3PageHeader(
            title: 'Savings',
            onBack: () => v3BackOrMoney(hostContext),
            backButtonKey: V3SavingsPage.backButtonKey,
            // V3.15e: "Saba's share · 2 goals" names a person's view.
            subtitle: () {
              final count = goalCount == 0
                  ? null
                  : '$goalCount ${goalCount == 1 ? 'goal' : 'goals'}';
              return scope.sub(count) ?? count;
            }(),
            subtitleKey: V3SavingsPage.subtitleKey,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasPartner) const V3ViewPill(),
                V3HeaderIconButton.add(
                  key: V3SavingsPage.headerAddButtonKey,
                  semanticLabel: 'Add a saving',
                  onTap: () => _openAddSaving(hostContext),
                ),
              ],
            ),
          ),
        ),
      ),
      bodySlivers: slivers,
    );
  }

  Widget _sortedSliver(double order, Widget sliver) => SliverSemantics(
        sortKey: OrdinalSortKey(order),
        container: true,
        explicitChildNodes: true,
        sliver: sliver,
      );

  @override
  Widget build(BuildContext context) {
    final child = Builder(
      builder: (hostContext) => RepaintBoundary(child: _buildPage(hostContext)),
    );
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }
}

/// Opens the Savings page from anywhere (entry points listed in `V3.6d` item 9).
Future<void> openV3SavingsPage(
  BuildContext context, {
  V3SavingsTab initialTab = V3SavingsTab.goals,
  ValueChanged<V3NavPlace>? onSelectNavPlace,
}) =>
    V3SavingsPage.push(
      context,
      initialTab: initialTab,
      onSelectNavPlace: onSelectNavPlace,
    );
