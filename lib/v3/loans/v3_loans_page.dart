import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../commitments/v3_who_pays_tiles.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../charts/v3_loans_payoff_curve.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../bills/v3_bill_sheets.dart' show skipBillMonthWithToast;
import '../commitments/v3_did_you_pay_sheet.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../home/v3_home_actions.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart';
import '../widgets/v3_widgets.dart';
import '../../sync/providers/active_home_provider.dart';
import '../view/v3_view_pill.dart';
import '../view/v3_view_scope.dart';
import 'loan_row_sub_line.dart';
import 'v3_all_loans_page.dart';
import 'v3_loan_view.dart';
import 'v3_loan_sheet.dart';

/// Cove v3 Loans overview and Day-one Loans page (`V3.4e`; Figma `486:16857`
/// `Cove · Loans · 2 Loan-free`, `486:21381` `Cove · Loans · 7 Month · missed EMI on top`,
/// `486:10675` `Chart v3/Loans left`, `486:35826` `Cove · Loans · Day one`,
/// `486:35677` Money Day-one pattern, and `docs/cove-v2-handoff/03-prototype/src/{wave1.js,wave4.js,charts.js}`):
///
/// - **Header (`486:16858`)**: `"Loans"` ([V3Text.pageTitle]) with the round
///   `40×40dp` white `+` button (`48×48dp` target; opens New loan in `V3.4h`,
///   with a `kDebugMode`-only stub until `V3.4h` lands). Omitted on Day one (`486:35827`).
/// - **Missed-EMI Card (`486:21387`, `V3.4e` item 8)**: pinned on top when at
///   least one `'manual'` ("by-you") loan payable by the viewer is past due
///   (at most **one** nudge at a time per `04-states-and-reminders.md`, showing
///   the oldest missed loan first with `" · +N more"` when several slipped).
///   `"Mark it paid"` (`burnt` primary pill) writes the v17 payment record via
///   `V3.4a`'s [CommitmentsController.markCommitmentPaid] with a `3.2 s` Undo
///   toast until `V3.4i`'s sheet lands; `"Remind me tonight"` reuses Home's
///   [remindV3MissedPaymentTonight] (`21:00` notification + toast).
/// - **`"LEFT TO PAY"` Card (`486:16864` / `486:10675`)**: white `r14` card with
///   `"LEFT TO PAY"` caps, `"All loans >"` (`48×48dp` target; opens `V3.4f`,
///   debug stub until it exists), full Indian-grouped hero [CoveAmount],
///   [V3LoansPayoffCurve], and three stats (`"Every month"` short [CoveAmount],
///   `"Paid back"` percent, `"Loans"` count).
/// - **`"WHO PAYS THE EMIS, A MONTH"` (692:20507, `V3.15g`)**: Together
///   only, the two [V3WhoCard]s (EMIs a month, share, what is left). It
///   replaces Share of your pay (change log 29).
/// - **`"LOAN-FREE IN"` (`486:16933`)**: `1dp` `ink` top rule, `"LOAN-FREE IN"`,
///   big mono month & year (`"Aug ’29"`), and `"<Name> ends last. <N> EMIs to go."`.
/// - **`"Your plan"` (`486:16881`)**: two squircle radio cards, `"Smallest first"`
///   (`"<Name> closes first, <Mon ’YY>."`) and `"Costliest first"` (disabled
///   with `"Least interest. Add each loan’s rate to see it."` until every
///   running loan has a rate; persisted locally via [v3SelectedLoanPlanStrategyProvider]).
/// - **`"ROLL EACH CLOSED EMI INTO THE NEXT LOAN"` + `"PAY A BIT MORE"`
///   (`486:16892` .. `486:16908`)**: live recomputed plan month (`"Mar ’28"`),
///   green `"17 months sooner"`, subline (`"Loan-free by then, paying the same ₹1.39L a month."`,
///   updating live with `"+₹XK a month: loan-free ..."` when an extra chip is
///   selected), and `36dp` choice chips (`No extra`, `+₹2K`, `+₹5K`, `+₹10K`).
///   Changes nothing stored in SQLite or the sync outbox.
/// - **`"Coming up"` (`486:16913`)**: dated groups (`"22 OCT · TOMORROW"` with
///   day total when `> 1` loan falls on that day), rows with loan name,
///   `"Merchant EMI · Bajaj Finserv"` subtitle, and full mono amount; tapping
///   opens the loan (`V3.4g`, debug stub until it exists).
/// - **Day one (`486:35826` & `wave4.js:15–16`)**: `"See the day you’re loan-free"`,
///   `"Add each loan once: the EMI and how many are left. Cove works out the rest."`,
///   `"START HERE"` (`01` `"Add a bank loan"`, `02` `"Add a card EMI"`), and
///   `"No account numbers. Ever."` with zero illustration artwork (`Phase 4` rule).
class V3LoansPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_loans_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_loans_back_button');
  static const ValueKey<String> headerAddButtonKey =
      ValueKey<String>('v3_loans_header_add_button');
  static const ValueKey<String> viewSubKey =
      ValueKey<String>('v3_loans_view_sub');
  static const ValueKey<String> missedLoanCardKey =
      ValueKey<String>('v3_loans_missed_card');
  static const ValueKey<String> missedMarkPaidButtonKey =
      ValueKey<String>('v3_loans_missed_mark_paid_button');
  static const ValueKey<String> missedRemindTonightButtonKey =
      ValueKey<String>('v3_loans_missed_remind_tonight_button');
  static const ValueKey<String> leftToPayCardKey =
      ValueKey<String>('v3_loans_left_to_pay_card');
  static const ValueKey<String> allLoansButtonKey =
      ValueKey<String>('v3_loans_all_loans_button');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_loans_hero_amount');
  static const ValueKey<String> payoffCurveKey =
      ValueKey<String>('v3_loans_payoff_curve');
  static const ValueKey<String> statEveryMonthKey =
      ValueKey<String>('v3_loans_stat_every_month');
  static const ValueKey<String> statPaidBackKey =
      ValueKey<String>('v3_loans_stat_paid_back');
  static const ValueKey<String> statLoansCountKey =
      ValueKey<String>('v3_loans_stat_loans_count');
  static const ValueKey<String> whoPaysEmisSectionKey =
      ValueKey<String>('v3_loans_who_pays_emis_section');
  static const ValueKey<String> loanFreeInSectionKey =
      ValueKey<String>('v3_loans_loan_free_in_section');
  static const ValueKey<String> loanFreeInReadoutKey =
      ValueKey<String>('v3_loans_loan_free_in_readout');
  static const ValueKey<String> yourPlanSectionKey =
      ValueKey<String>('v3_loans_your_plan_section');
  static const ValueKey<String> smallestFirstCardKey =
      ValueKey<String>('v3_loans_plan_smallest_first');
  static const ValueKey<String> costliestFirstCardKey =
      ValueKey<String>('v3_loans_plan_costliest_first');
  static const ValueKey<String> rollSectionKey =
      ValueKey<String>('v3_loans_roll_section');
  static const ValueKey<String> rollMonthReadoutKey =
      ValueKey<String>('v3_loans_roll_month_readout');
  static const ValueKey<String> rollSoonerLabelKey =
      ValueKey<String>('v3_loans_roll_sooner_label');
  static const ValueKey<String> rollSublineKey =
      ValueKey<String>('v3_loans_roll_subline');
  static const ValueKey<String> extraChipsRowKey =
      ValueKey<String>('v3_loans_extra_chips_row');
  static const ValueKey<String> comingUpSectionKey =
      ValueKey<String>('v3_loans_coming_up_section');

  /// The missed card's Skip this month (`V3.16b`).
  static const ValueKey<String> missedSkipButtonKey =
      ValueKey<String>('v3_loans_missed_skip_button');

  /// `Skipped in <Month>` (`V3.16b`).
  static const ValueKey<String> skippedSectionKey =
      ValueKey<String>('v3_loans_skipped_section');
  static ValueKey<String> skippedRowKey(String subscriptionId) =>
      ValueKey<String>('v3_loans_skipped_row_$subscriptionId');
  static ValueKey<String> skippedUndoKey(String subscriptionId) =>
      ValueKey<String>('v3_loans_skipped_undo_$subscriptionId');
  static const ValueKey<String> dayOneBodyKey =
      ValueKey<String>('v3_loans_day_one_body');
  static const ValueKey<String> addLoanDebugStubSheetKey =
      ValueKey<String>('v3_loans_add_stub_sheet');
  static const ValueKey<String> allLoansDebugStubSheetKey =
      ValueKey<String>('v3_loans_all_loans_stub_sheet');
  static const ValueKey<String> loanDetailDebugStubSheetKey =
      ValueKey<String>('v3_loans_detail_stub_sheet');

  static ValueKey<String> extraChipKey(int extraRupees) =>
      ValueKey<String>('v3_loans_extra_chip_$extraRupees');

  static ValueKey<String> comingUpDayHeaderKey(int day) =>
      ValueKey<String>('v3_loans_coming_up_day_$day');

  static ValueKey<String> loanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_loans_row_$subscriptionId');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_loans_day_one_step_$stepNumber');

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final ValueChanged<CommitmentLoanType>? onOpenAddLoan;
  final VoidCallback? onOpenAllLoans;
  final ValueChanged<LoanSummaryItem>? onOpenLoan;
  final ValueChanged<CommitmentEvaluatedItem>? onMarkMissedLoanPaid;
  final ValueChanged<CommitmentEvaluatedItem>? onRemindMissedLoanTonight;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3LoansPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onOpenAddLoan,
    this.onOpenAllLoans,
    this.onOpenLoan,
    this.onMarkMissedLoanPaid,
    this.onRemindMissedLoanTonight,
    this.onSelectNavPlace,
  });

  /// Pushes [V3LoansPage] via [CupertinoPageRoute] so Android/system Back,
  /// horizontal edge swipe-back, and [V3Nav] tab transitions work seamlessly.
  static Future<void> push(
    BuildContext context, {
    String? routeName,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3LoansPage(
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3LoansPage> createState() => _V3LoansPageState();
}

class _V3LoansPageState extends ConsumerState<V3LoansPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  @override
  void dispose() {
    _fallbackScrollController.dispose();
    super.dispose();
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
    final now = ref.homeNow();
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  Future<void> _handleOpenAddLoan(
    BuildContext context, {
    required CommitmentLoanType loanType,
  }) async {
    if (widget.onOpenAddLoan != null) {
      widget.onOpenAddLoan!(loanType);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddLoan(
      context,
      loanType: loanType,
      toastHost: toastHost,
    );
  }

  Future<void> _handleOpenAllLoans(BuildContext context) async {
    if (widget.onOpenAllLoans != null) {
      widget.onOpenAllLoans!();
      return;
    }
    await V3AllLoansPage.push(
      context,
      hasBottomNav: widget.hasBottomNav,
      isDebugBuildOverride: widget.isDebugBuildOverride,
      onOpenLoan: widget.onOpenLoan,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _handleOpenLoanDetail(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    if (widget.onOpenLoan != null) {
      widget.onOpenLoan!(loan);
      return;
    }
    await V3LoanItem.open(
      context,
      loan.subscription.id,
      fallback: loan.subscription,
    );
  }

  Future<void> _handleMarkMissedLoanPaid(
    BuildContext context,
    CommitmentEvaluatedItem missedItem, {
    required int additionalCount,
  }) async {
    if (widget.onMarkMissedLoanPaid != null) {
      widget.onMarkMissedLoanPaid!(missedItem);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openDidYouPaySheet(
      context,
      subscription: missedItem.subscription,
      dueOn: missedItem.dueOn,
      additionalMissedCount: additionalCount,
      toastHost: toastHost,
    );
  }

  /// Skip this month on the missed card (`V3.16b`): the bill's skip, toast
  /// and Undo.
  Future<void> _handleSkipMissedLoan(
    BuildContext context,
    CommitmentEvaluatedItem missedItem,
  ) async {
    await skipBillMonthWithToast(
      context,
      ref,
      subscription: missedItem.subscription,
      now: ref.homeNow(),
      dueOn: missedItem.dueOn,
      toastHost:
          V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState,
    );
  }

  // NO-FRAME: the Skipped list's Undo and its toast (V3.16b, as V3.16a's
  // bills list). Words PROPOSED.
  Future<void> _handleUndoSkip(
    BuildContext context,
    LoanSkippedItem item,
  ) async {
    await ref
        .read(commitmentsControllerProvider)
        .undoSkipCommitmentMonth(
          id: item.loan.subscription.id,
          dueOn: item.dueOn,
          nowOverride: ref.homeNow(),
        );
    if (!context.mounted) return;
    final host =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    final message =
        '${item.loan.subscription.name} is back in ${fullSpendMonthName(item.dueDate.month)}';
    if (host != null) {
      host.show(CoveToastEntry(message: message));
    } else {
      showV3OrLegacyUndoToast(context, message: message);
    }
  }

  Future<void> _handleRemindMissedLoanTonight(
    BuildContext context,
    CommitmentEvaluatedItem missedItem, {
    required int additionalCount,
  }) async {
    if (widget.onRemindMissedLoanTonight != null) {
      widget.onRemindMissedLoanTonight!(missedItem);
      return;
    }
    await remindV3MissedPaymentTonight(
      context,
      ref,
      missedItem.subscription,
      additionalCount: additionalCount,
    );
  }

  Widget _buildScaffold(BuildContext hostContext) {
    // V3.15e: the page reads the tab's view; Day one is the household's.
    final household = ref.watch(v3LoansBaseOverviewProvider);
    final overview = ref.watch(v3ViewLoansBaseOverviewProvider);
    final scope = ref.watch(v3ViewScopeProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final viewerDue = ref.watch(v3ViewerCommitmentsDueProvider);

    // One nudge at a time (`04-states-and-reminders.md` & `V3.4e` item 8):
    // at most ONE missed-EMI card on top, showing the oldest missed by-you EMI
    // payable by the viewer (`You` or `Both`) with a count when > 1 slipped.
    final missedLoans = viewerDue.missedLoans;
    final oldestMissedLoan = missedLoans.firstOrNull;
    final additionalMissedCount = math.max(0, missedLoans.length - 1);

    final topPad = V3Scaffold.backHeaderTopPaddingFor(hostContext);

    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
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

    // Day one only while there are no loans at all: closed loans are data,
    // so the page never falls back to Day one over them (V3.8k).
    final isDayOne =
        !household.hasRunningLoans && household.closedLoans.isEmpty;
    if (isDayOne) {
      return V3Scaffold(
        key: V3LoansPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.xl,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: V3PageHeader(
            title: 'Loans',
            onBack: () => v3BackOrMoney(hostContext),
            backButtonKey: V3LoansPage.backButtonKey,
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: V3LoansDayOneBody(
            key: V3LoansPage.dayOneBodyKey,
            onTapAddBankLoan: () => _handleOpenAddLoan(
              hostContext,
              loanType: CommitmentLoanType.bank,
            ),
            onTapAddCardEmi: () => _handleOpenAddLoan(
              hostContext,
              loanType: CommitmentLoanType.cardEmi,
            ),
          ),
        ),
      );
    }

    final parsedTodayMonth = parseCommitmentMonthKey(overview.todayMonth);
    final currentMonthFullName = fullSpendMonthName(parsedTodayMonth.month);

    return V3Scaffold(
      key: V3LoansPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.pickerGap,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: V3PageHeader(
          title: 'Loans',
          // V3.15e: "Saba's share" names a person's view.
          subtitle: scope.sub(),
          subtitleKey: V3LoansPage.viewSubKey,
          onBack: () => v3BackOrMoney(hostContext),
          backButtonKey: V3LoansPage.backButtonKey,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasPartner) const V3ViewPill(),
              _V3LoansHeaderAddButton(
                key: V3LoansPage.headerAddButtonKey,
                onTap: () => _handleOpenAddLoan(
                  hostContext,
                  loanType: CommitmentLoanType.bank,
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (oldestMissedLoan != null) ...[
            Semantics(
              sortKey: const OrdinalSortKey(2.0),
              container: true,
              explicitChildNodes: true,
              child: RepaintBoundary(
                child: _V3MissedLoanEmiCard(
                  key: V3LoansPage.missedLoanCardKey,
                  item: oldestMissedLoan,
                  additionalCount: additionalMissedCount,
                  onMarkPaid: () => _handleMarkMissedLoanPaid(
                    hostContext,
                    oldestMissedLoan,
                    additionalCount: additionalMissedCount,
                  ),
                  onSkip: () =>
                      _handleSkipMissedLoan(hostContext, oldestMissedLoan),
                  onRemindTonight: () => _handleRemindMissedLoanTonight(
                    hostContext,
                    oldestMissedLoan,
                    additionalCount: additionalMissedCount,
                  ),
                ),
              ),
            ),
            const SizedBox(height: V3Space.pickerGap),
          ],
          Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LeftToPayCard(
                key: V3LoansPage.leftToPayCardKey,
                overview: overview,
                onOpenAllLoans: () => _handleOpenAllLoans(hostContext),
              ),
            ),
          ),
          // V3.15g: Who pays the EMIs, Together only (Share of your pay is
          // gone from the page; the Add a loan sheet keeps its line).
          if (scope.isTogether && hasPartner) ...[
            const SizedBox(height: V3Space.lg),
            Semantics(
              sortKey: const OrdinalSortKey(4.0),
              container: true,
              explicitChildNodes: true,
              child: const RepaintBoundary(
                child: _V3WhoPaysEmisSection(
                  key: V3LoansPage.whoPaysEmisSectionKey,
                ),
              ),
            ),
          ],
          const SizedBox(height: V3Space.xl),
          Semantics(
            sortKey: const OrdinalSortKey(5.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LoanFreeInSection(
                key: V3LoansPage.loanFreeInSectionKey,
                overview: overview,
              ),
            ),
          ),
          const SizedBox(height: V3Space.xl),
          Semantics(
            sortKey: const OrdinalSortKey(6.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: Consumer(
                builder: (context, ref, _) {
                  final plan = ref.watch(v3ViewLoanPlanComparisonProvider);
                  final selectedExtra = ref.watch(
                    v3SelectedLoanExtraChipProvider,
                  );
                  return _V3YourPlanSection(
                    key: V3LoansPage.yourPlanSectionKey,
                    plan: plan,
                    selectedExtra: selectedExtra,
                    onSelectStrategy: (strategy) {
                      unawaited(
                        ref
                            .read(v3SelectedLoanPlanStrategyProvider.notifier)
                            .select(strategy),
                      );
                    },
                    onSelectExtra: (extraRupees) {
                      ref
                          .read(v3SelectedLoanExtraChipProvider.notifier)
                          .select(extraRupees);
                    },
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: V3Space.xl),
          Semantics(
            sortKey: const OrdinalSortKey(7.0),
            container: true,
            explicitChildNodes: true,
            child: _V3LoansComingUpSection(
              key: V3LoansPage.comingUpSectionKey,
              groups: overview.comingUpGroups,
              currentMonthFullName: currentMonthFullName,
              justAddedLoanId: ref.watch(v3JustAddedLoanIdProvider),
              onTapLoan: (loan) => _handleOpenLoanDetail(hostContext, loan),
            ),
          ),
          if (overview.skippedItems.isNotEmpty) ...[
            const SizedBox(height: V3Space.xl),
            Semantics(
              sortKey: const OrdinalSortKey(8.0),
              container: true,
              explicitChildNodes: true,
              child: _V3LoansSkippedSection(
                key: V3LoansPage.skippedSectionKey,
                monthName: currentMonthFullName,
                items: overview.skippedItems,
                total: overview.skippedTotal,
                onTapLoan: (loan) => _handleOpenLoanDetail(hostContext, loan),
                onUndo: (item) => _handleUndoSkip(hostContext, item),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(
      builder: (hostContext) => RepaintBoundary(
        child: _buildScaffold(hostContext),
      ),
    );
    if (V3ToastHost.maybeOf(context) != null) {
      return child;
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }
}

// =============================================================================
// 1. HEADER `+` BUTTON (`486:16860`)
// =============================================================================

/// Round `40×40dp` white `+` button (`Figma 486:16860` `iconbtn`) right-aligned
/// inside a `48×48dp` ([V3Size.minTapTarget]) accessible hit area.
class _V3LoansHeaderAddButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3LoansHeaderAddButton({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hitShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Add a loan',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: hitShape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                decoration: CoveShape.decoration(
                  V3Radius.pill,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                ),
                child: Center(
                  child: SizedBox(
                    width: V3Size.linkArrow,
                    height: V3Size.linkArrow,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: V3Size.linkArrow,
                          height: V3Size.avatarRing,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.ink,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                        Container(
                          width: V3Size.avatarRing,
                          height: V3Size.linkArrow,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.ink,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. MISSED-EMI CARD ON TOP (`486:21387`, `V3.4e` item 8)
// =============================================================================

class _V3MissedLoanEmiCard extends StatelessWidget {
  /// Visual overhang of a `42dp` (`[V3Size.toastHeight]`) action pill inside a
  /// `48dp` (`[V3Size.minTapTarget]`) accessible hit box (`3dp` top & bottom).
  static const double _kActionHitOverhang =
      (V3Size.minTapTarget - V3Size.toastHeight) / 2;

  final CommitmentEvaluatedItem item;
  final int additionalCount;
  final VoidCallback onMarkPaid;
  final VoidCallback onSkip;
  final VoidCallback onRemindTonight;

  const _V3MissedLoanEmiCard({
    super.key,
    required this.item,
    required this.additionalCount,
    required this.onMarkPaid,
    required this.onSkip,
    required this.onRemindTonight,
  });

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final amountStr = '₹${formatCoveAmount(item.amount)}';
    final dueLine = 'Due ${item.weekdayDateLabel}. Pay it today, then mark it paid.';

    final spokenTitle = additionalCount > 0
        ? 'Missed $amountStr for ${item.subscription.name}, plus $additionalCount more.'
        : 'Missed $amountStr for ${item.subscription.name}.';

    final burntTitleStyle =
        V3Text.cardTitle.copyWith(color: V3Colors.burnt).withBoldText(boldText);
    final burntMonoStyle =
        V3Text.monoAmount.copyWith(color: V3Colors.burnt).withBoldText(boldText);
    final graphiteTitleStyle = V3Text.cardTitle
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final graphiteMonoTitleStyle = V3Text.monoAmount
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);

    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.md,
          V3Space.md,
          V3Space.md - _kActionHitOverhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '$spokenTitle $dueLine',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: 'Missed ', style: burntTitleStyle),
                        TextSpan(text: amountStr, style: burntMonoStyle),
                        TextSpan(
                          text: ' for ${item.subscription.name}',
                          style: burntTitleStyle,
                        ),
                        if (additionalCount > 0) ...[
                          TextSpan(text: ' · +', style: graphiteTitleStyle),
                          TextSpan(
                            text: '$additionalCount',
                            style: graphiteMonoTitleStyle,
                          ),
                          TextSpan(text: ' more', style: graphiteTitleStyle),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: dueLine,
                    proseStyle:
                        V3Text.secondary.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap - _kActionHitOverhang),
            Wrap(
              spacing: V3Space.md,
              runSpacing: V3Space.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _V3MissedMarkPaidButton(
                  key: V3LoansPage.missedMarkPaidButtonKey,
                  semanticLabel: 'Mark ${item.subscription.name} paid',
                  onTap: onMarkPaid,
                ),
                // V3.16b: Skip this month beside Mark it paid.
                _V3MissedRemindTonightButton(
                  key: V3LoansPage.missedSkipButtonKey,
                  label: 'Skip this month',
                  semanticLabel:
                      'Skip ${item.subscription.name} for ${fullSpendMonthName(item.dueDate.month)}',
                  onTap: onSkip,
                ),
                _V3MissedRemindTonightButton(
                  key: V3LoansPage.missedRemindTonightButtonKey,
                  semanticLabel:
                      'Remind me tonight about ${item.subscription.name}',
                  onTap: onRemindTonight,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Primary `42dp` (`[V3Size.toastHeight]`) burnt pill button (`486:21390`)
/// wrapped inside a `48×48dp` ([V3Size.minTapTarget]) hit area.
class _V3MissedMarkPaidButton extends StatelessWidget {
  final String semanticLabel;
  final VoidCallback onTap;

  const _V3MissedMarkPaidButton({
    super.key,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pillShape = CoveShape.border(
      V3Radius.toast,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Material(
            color: V3Colors.burnt,
            shape: pillShape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: pillShape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.toastHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.toastHorizontal,
                    vertical: V3Space.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Mark it paid',
                          style: V3Text.pill.copyWith(color: V3Colors.paper),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet ink action (`486:21392` `"Remind me tonight"`) with a `48×48dp`
/// ([V3Size.minTapTarget]) accessible hit area.
class _V3MissedRemindTonightButton extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  const _V3MissedRemindTonightButton({
    super.key,
    this.label = 'Remind me tonight',
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1.0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
                child: Text(
                  label,
                  style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 3. WHITE `"LEFT TO PAY"` CARD (`486:16864` / `486:10675`, `V3.4e` item 2)
// =============================================================================

class _V3LeftToPayCard extends StatelessWidget {
  static const double _kTopLinkOverhang =
      (V3Size.minTapTarget - V3Size.avatarTiny) / 2;

  final LoansOverviewSummary overview;
  final VoidCallback onOpenAllLoans;

  const _V3LeftToPayCard({
    super.key,
    required this.overview,
    required this.onOpenAllLoans,
  });

  static const int _kPayoffCurveLookbackMonths = 6;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final curve = overview.payoffCurve;
    final windowStart = curve.points.isEmpty
        ? 0
        : math.max(0, curve.todayIndex - _kPayoffCurveLookbackMonths)
            .clamp(0, curve.points.length - 1);
    final windowPoints = curve.points.isEmpty
        ? const <LoanPayoffCurvePoint>[]
        : curve.points.sublist(windowStart);
    final curveValues = windowPoints
        .map((p) => p.balance)
        .toList(growable: false);
    final windowTodayIndex = windowPoints.isEmpty
        ? 0
        : (curve.todayIndex - windowStart).clamp(0, windowPoints.length - 1);
    final windowStartLabel = windowPoints.isEmpty
        ? curve.startLabel
        : windowPoints.first.shortMonthYearLabel;

    final eyebrowWidget = Semantics(
      header: true,
      child: Text(
        'LEFT TO PAY',
        style: V3Text.tinyCaps.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.96,
          color: V3Colors.graphite,
        ),
      ),
    );

    const allLoansLink = _V3AllLoansHeaderLink(
      key: V3LoansPage.allLoansButtonKey,
    );

    final everyMonthStat = _V3LoanHeroStat(
      key: V3LoansPage.statEveryMonthKey,
      label: 'Every month',
      semanticValue:
          '₹${formatCoveAmount(overview.monthlyEmis, compact: true)}',
      valueWidget: CoveAmount(
        amount: overview.monthlyEmis,
        compact: true,
        style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
        color: V3Colors.ink,
      ),
    );
    final paidBackStat = _V3LoanHeroStat(
      key: V3LoansPage.statPaidBackKey,
      label: 'Paid back',
      semanticValue: '${overview.paidBackPercent} percent',
      valueWidget: Text(
        '${overview.paidBackPercent}%',
        style: V3Text.monoRow.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.ink,
        ),
      ),
    );
    final loansCountStat = _V3LoanHeroStat(
      key: V3LoansPage.statLoansCountKey,
      label: 'Loans',
      semanticValue: '${overview.activeLoanCount}',
      valueWidget: Text(
        '${overview.activeLoanCount}',
        style: V3Text.monoRow.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.ink,
        ),
      ),
    );

    // V3.10b: the whole card opens All loans, with one focus stop.
    final semanticLabel = 'Left to pay, '
        '₹${formatCoveAmount(overview.leftToPay)}. Opens all loans.';
    return Semantics(
      button: true,
      enabled: true,
      label: semanticLabel,
      onTap: onOpenAllLoans,
      excludeSemantics: true,
      child: V3WidgetCard(
        variant: V3CardVariant.paper,
        onTap: onOpenAllLoans,
        padding: const EdgeInsets.fromLTRB(
          V3Space.pageMargin,
          V3Space.pageMargin - _kTopLinkOverhang,
          V3Space.pageMargin,
          V3Space.pageMargin,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (textScale > 1.35)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [eyebrowWidget, allLoansLink],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(child: eyebrowWidget),
                  const SizedBox(width: V3Space.sm),
                  allLoansLink,
                ],
              ),
            CoveAmount(
              key: V3LoansPage.heroAmountKey,
              amount: overview.leftToPay,
              compact: false,
              style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
              color: V3Colors.ink,
            ),
            const SizedBox(height: V3Space.xs),
            V3LoansPayoffCurve(
              key: V3LoansPage.payoffCurveKey,
              values: curveValues,
              todayIndex: windowTodayIndex,
              startLabel: windowStartLabel,
              endLabel: curve.loanFreeFootLabel,
              dotRingColor: V3Colors.paper,
            ),
            const SizedBox(height: V3Space.cardPadding),
            if (textScale > 1.35)
              Wrap(
                spacing: V3Space.lg,
                runSpacing: V3Space.sm,
                children: [
                  everyMonthStat,
                  paidBackStat,
                  loansCountStat,
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: everyMonthStat),
                  Expanded(child: paidBackStat),
                  Expanded(child: loansCountStat),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The `"All loans >"` cue at the top right of the Left to pay card. Since
/// `V3.10b` it is visual only: the whole card is the tap target.
class _V3AllLoansHeaderLink extends StatelessWidget {
  const _V3AllLoansHeaderLink({super.key});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: V3Size.minTapTarget,
        minHeight: V3Size.minTapTarget,
      ),
      child: Align(
        alignment: Alignment.centerRight,
        widthFactor: 1.0,
        child: Padding(
          padding: const EdgeInsets.only(left: V3Space.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  'All loans',
                  style: V3Text.small.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.graphite,
                  ),
                ),
              ),
              const SizedBox(width: V3Space.xxs),
              V3Icons.of(
                V3IconKey.chevronRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _V3LoanHeroStat extends StatelessWidget {
  final String label;
  final String semanticValue;
  final Widget valueWidget;

  const _V3LoanHeroStat({
    super.key,
    required this.label,
    required this.semanticValue,
    required this.valueWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label: $semanticValue',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          valueWidget,
        ],
      ),
    );
  }
}

// =============================================================================
// 4. `"WHO PAYS THE EMIS, A MONTH"` (692:20507, `V3.15g`; replaces Share of
//    your pay, change log 29). Together only.
// =============================================================================

class _V3WhoPaysEmisSection extends ConsumerWidget {
  const _V3WhoPaysEmisSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sides = ref.watch(v3LoansWhoPaysProvider);
    if (sides == null) return const SizedBox.shrink();
    final header = ref.watch(v3HomeHeaderProvider);
    final partner = header.partner ?? const V3AvatarPerson(name: 'Ancy');
    return V3WhoCardsSection(
      label: 'Who pays the EMIs, a month',
      you: V3WhoCardSide(
        person: header.viewer,
        name: 'You',
        amount: sides.viewer.monthlyEmis,
        left: sides.viewer.leftToPay,
      ),
      partner: V3WhoCardSide(
        person: partner,
        name: partner.name,
        amount: sides.partner.monthlyEmis,
        left: sides.partner.leftToPay,
      ),
    );
  }
}

// =============================================================================
// 5. `"LOAN-FREE IN"` SECTION (`486:16933`, `V3.4e` item 4)
// =============================================================================

/// Renders `"Aug ’29"` / `"Mar ’28"` with [SpaceMonoCove] for letters & digits
/// and [Urbanist] for the curly apostrophe (`U+2019`) so Skia never falls back
/// to a wide CJK glyph for `’`.
Widget _buildMonoMonthYearReadout({
  Key? key,
  required String label,
  required TextStyle monoStyle,
  required TextStyle apostropheStyle,
}) {
  final idx = label.indexOf('’');
  if (idx < 0) {
    return Text(label, key: key, style: monoStyle);
  }
  return Text.rich(
    TextSpan(
      children: [
        if (idx > 0)
          TextSpan(text: label.substring(0, idx), style: monoStyle),
        TextSpan(text: '’', style: apostropheStyle),
        if (idx + 1 < label.length)
          TextSpan(text: label.substring(idx + 1), style: monoStyle),
      ],
    ),
    key: key,
  );
}

class _V3LoanFreeInSection extends StatelessWidget {
  final LoansOverviewSummary overview;

  const _V3LoanFreeInSection({
    super.key,
    required this.overview,
  });

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final loanFreeLabel = overview.loanFreeShortLabel ?? '';
    final endsLast = overview.endsLastSubtitle;
    final monoHeroRegular = V3Text.monoHero
        .copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.ink,
        )
        .withBoldText(boldText);
    final apostropheHero = V3Text.pageTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.ink,
        )
        .withBoldText(boldText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: V3Size.hairline,
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.pageMargin),
        Semantics(
          header: true,
          child: Text(
            'LOAN-FREE IN',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        _buildMonoMonthYearReadout(
          key: V3LoansPage.loanFreeInReadoutKey,
          label: loanFreeLabel,
          monoStyle: monoHeroRegular,
          apostropheStyle: apostropheHero,
        ),
        if (endsLast != null) ...[
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            text: endsLast,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// 6. `"YOUR PLAN"`, `"ROLL EACH CLOSED EMI"` & `"PAY A BIT MORE"` (`486:16881`)
// =============================================================================

class _V3YourPlanSection extends StatelessWidget {
  final LoanPlanComparison plan;
  final int selectedExtra;
  final ValueChanged<LoanPlanStrategy> onSelectStrategy;
  final ValueChanged<int> onSelectExtra;

  const _V3YourPlanSection({
    super.key,
    required this.plan,
    required this.selectedExtra,
    required this.onSelectStrategy,
    required this.onSelectExtra,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);
    final isSmallestSelected =
        plan.effectiveStrategy == LoanPlanStrategy.smallestFirst;
    final isCostliestSelected =
        plan.effectiveStrategy == LoanPlanStrategy.costliestFirst &&
            plan.canUseCostliestFirst;

    final rollMonthWidget = _buildMonoMonthYearReadout(
      key: V3LoansPage.rollMonthReadoutKey,
      label: plan.activePlan.loanFreeShortLabel,
      monoStyle: V3Text.monoCard
          .copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.ink,
          )
          .withBoldText(boldText),
      apostropheStyle: V3Text.headline
          .copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          )
          .withBoldText(boldText),
    );
    final rollSoonerWidget = V3InlineMonoText(
      key: V3LoansPage.rollSoonerLabelKey,
      text: plan.activeMonthsSoonerLabel,
      proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.goodTextOnBg),
      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.goodTextOnBg),
    );

    final rollSublineText =
        plan.formatExtraImpactLine() ?? plan.formatRolledSamePayLine();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const V3Section(label: 'Your plan'),
        const SizedBox(height: V3Space.xxs),
        _V3PlanRadioCard(
          key: V3LoansPage.smallestFirstCardKey,
          title: 'Smallest first',
          subtitle: plan.smallestFirstSubtitle,
          selected: isSmallestSelected,
          enabled: true,
          onTap: () => onSelectStrategy(LoanPlanStrategy.smallestFirst),
        ),
        const SizedBox(height: V3Space.sm),
        _V3PlanRadioCard(
          key: V3LoansPage.costliestFirstCardKey,
          title: 'Costliest first',
          subtitle: plan.costliestFirstSubtitle,
          selected: isCostliestSelected,
          enabled: plan.canUseCostliestFirst,
          onTap: plan.canUseCostliestFirst
              ? () => onSelectStrategy(LoanPlanStrategy.costliestFirst)
              : null,
        ),
        const SizedBox(height: V3Space.md),
        Column(
          key: V3LoansPage.rollSectionKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: V3Size.hairline,
              color: V3Colors.line,
            ),
            const SizedBox(height: V3Space.cardPadding),
            Semantics(
              header: true,
              child: Text(
                'ROLL EACH CLOSED EMI INTO THE NEXT LOAN',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            const SizedBox(height: V3Space.navPadding),
            if (textScale > 1.35)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [rollMonthWidget, rollSoonerWidget],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(child: rollMonthWidget),
                  const SizedBox(width: V3Space.sm),
                  Flexible(child: rollSoonerWidget),
                ],
              ),
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              key: V3LoansPage.rollSublineKey,
              text: rollSublineText,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.pickerGap),
        Semantics(
          header: true,
          child: Text(
            'PAY A BIT MORE',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Wrap(
          key: V3LoansPage.extraChipsRowKey,
          spacing: V3Space.sm,
          runSpacing: 0,
          children: [
            for (final extra in kLoanPlanExtraOptions)
              V3Chip(
                key: V3LoansPage.extraChipKey(extra),
                label: extra == 0
                    ? 'No extra'
                    : '+${formatCoveCurrency(extra, '₹', compact: true)}',
                monoFigures: extra > 0,
                selected: selectedExtra == extra,
                semanticLabel: extra == 0
                    ? 'No extra monthly payment'
                    : 'Pay plus ${formatCoveCurrency(extra, '₹', compact: true)} a month',
                onSelected: (_) => onSelectExtra(extra),
              ),
          ],
        ),
      ],
    );
  }
}

/// Squircle radio card (`486:16884` & `486:16888`, `.w1-opt` in `style.css:446`).
class _V3PlanRadioCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  const _V3PlanRadioCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderSide = selected
        ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
        : BorderSide.none;
    final cardShape = CoveShape.border(
      V3Radius.card,
      side: borderSide,
      smoothing: V3Radius.smoothing,
    );

    final radioIndicator = Padding(
      padding: const EdgeInsets.only(top: V3Space.xxs),
      child: Container(
        width: V3Size.avatarTiny,
        height: V3Size.avatarTiny,
        decoration: CoveShape.decoration(
          V3Size.avatarTiny / 2,
          color: V3Colors.paper,
          side: selected
              ? const BorderSide(color: V3Colors.ink, width: V3Space.navPadding)
              : const BorderSide(
                  color: V3Colors.midMark,
                  width: V3Size.iconStroke,
                ),
          smoothing: 0.0,
        ),
      ),
    );

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      selected: selected,
      button: true,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: Material(
        color: V3Colors.paper,
        shape: cardShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: cardShape,
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.avatarHero),
            child: Padding(
              padding: const EdgeInsets.all(V3Space.cardPadding),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  radioIndicator,
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                        ),
                        const SizedBox(height: V3Space.xxs),
                        V3InlineMonoText(
                          text: subtitle,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: V3Text.monoRow.copyWith(
                            fontWeight: FontWeight.w400,
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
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

// =============================================================================
// 7. `"COMING UP"` SECTION (`486:16913`, `V3.4e` item 7)
// =============================================================================

class _V3LoansComingUpSection extends StatelessWidget {
  final List<LoanComingUpGroup> groups;
  final String currentMonthFullName;
  final String? justAddedLoanId;
  final ValueChanged<LoanSummaryItem> onTapLoan;

  const _V3LoansComingUpSection({
    super.key,
    required this.groups,
    required this.currentMonthFullName,
    this.justAddedLoanId,
    required this.onTapLoan,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const V3Section(label: 'Coming up'),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Text(
              'Nothing else due in $currentMonthFullName.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          )
        else
          for (var gIdx = 0; gIdx < groups.length; gIdx++) ...[
            _V3LoanComingUpDayHeader(
              key: V3LoansPage.comingUpDayHeaderKey(groups[gIdx].dueDate.day),
              group: groups[gIdx],
              isFirstGroup: gIdx == 0,
            ),
            for (var lIdx = 0; lIdx < groups[gIdx].loans.length; lIdx++)
              _V3LoanComingUpRow(
                key: V3LoansPage.loanRowKey(
                  groups[gIdx].loans[lIdx].subscription.id,
                ),
                loan: groups[gIdx].loans[lIdx],
                dueDate: groups[gIdx].dueDate,
                isJustAdded:
                    groups[gIdx].loans[lIdx].subscription.id == justAddedLoanId,
                showSeparator: lIdx < groups[gIdx].loans.length - 1,
                onTap: () => onTapLoan(groups[gIdx].loans[lIdx]),
              ),
          ],
      ],
    );
  }
}

class _V3LoanComingUpDayHeader extends StatelessWidget {
  final LoanComingUpGroup group;
  final bool isFirstGroup;

  const _V3LoanComingUpDayHeader({
    super.key,
    required this.group,
    required this.isFirstGroup,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);

    final graphiteCaps = V3Text.tinyCaps
        .copyWith(
          color: V3Colors.graphite,
          letterSpacing: 1.12,
        )
        .withBoldText(boldText);
    final graphiteMonoCaps = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.graphite,
          letterSpacing: 0.6,
        )
        .withBoldText(boldText);

    final datePrefix =
        '${group.dueDate.day} ${shortSpendMonthName(group.dueDate.month).toUpperCase()}';
    final String? urgentSuffix = group.daysFromToday == 0
        ? 'TODAY'
        : group.daysFromToday == 1
            ? 'TOMORROW'
            : null;
    final burntSuffixStyle = graphiteCaps.copyWith(color: V3Colors.burnt);

    final leftLabel = Text.rich(
      TextSpan(
        children: [
          ...V3InlineMonoText.buildSpans(
            input: datePrefix,
            prose: graphiteCaps,
            mono: graphiteMonoCaps,
          ),
          if (urgentSuffix != null) ...[
            TextSpan(text: ' · ', style: graphiteCaps),
            TextSpan(text: urgentSuffix, style: burntSuffixStyle),
          ],
        ],
      ),
      style: graphiteCaps,
    );

    final Widget? rightTotal = group.showDayTotal
        ? CoveAmount(
            amount: group.dayTotal,
            compact: false,
            style: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400),
            color: V3Colors.graphite,
          )
        : null;

    final dayTotalSpoken = group.showDayTotal
        ? ', total ₹${formatCoveAmount(group.dayTotal)}'
        : '';

    return Semantics(
      header: true,
      container: true,
      label: '${group.headerLabel}$dayTotalSpoken',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(
          top: isFirstGroup ? V3Space.sm : V3Space.md,
          bottom: V3Space.xxs,
        ),
        child: rightTotal == null
            ? leftLabel
            : (textScale > 1.5
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xxs,
                    children: [leftLabel, rightTotal],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: leftLabel),
                      const SizedBox(width: V3Space.sm),
                      rightTotal,
                    ],
                  )),
      ),
    );
  }
}

class _V3LoanComingUpRow extends ConsumerWidget {
  final LoanSummaryItem loan;
  final DateTime dueDate;
  final bool isJustAdded;
  final bool showSeparator;
  final VoidCallback onTap;

  /// Read as "skipped" instead of `due <date>` (`V3.16b`).
  final bool isSkipped;

  const _V3LoanComingUpRow({
    super.key,
    required this.loan,
    required this.dueDate,
    this.isJustAdded = false,
    required this.showSeparator,
    required this.onTap,
    this.isSkipped = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // V3.15c: who pays as photos, in the Together view only.
    final rowWho = watchRowWho(ref, loan.whoPays);
    final whoSpeech = rowWho == null ? '' : ', ${rowWho.spoken}';
    final amountStr = '₹${formatCoveAmount(loan.installmentAmount)}';
    final dateSpoken =
        '${dueDate.day} ${shortSpendMonthName(dueDate.month)}';
    final justAddedSpoken = isJustAdded ? 'just added, ' : '';
    final semanticSummary =
        '${loan.subscription.name}, $justAddedSpoken$amountStr, ${loanRowSubText(loan, loan.typeThenLenderSubtitle)}$whoSpeech, ${isSkipped ? 'skipped' : 'due $dateSpoken'}.';

    final Widget? customTitle = isJustAdded
        ? Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                loan.subscription.name,
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              ),
              Text(
                'JUST ADDED',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.burnt),
              ),
            ],
          )
        : null;

    return V3Row(
      title: loan.subscription.name,
      titleWidget: customTitle,
      subLine: loan.typeThenLenderSubtitle,
      subLineWidget: loan.viewPartLabel == null
          ? null
          : V3LoanRowSubLine(loan: loan, base: loan.typeThenLenderSubtitle),
      trailing: V3RowWhoAmount(
        who: rowWho,
        photosKey: V3WhoPaysKeys.rowPhotos(loan.subscription.id),
        amount: CoveAmount(
          amount: loan.installmentAmount,
          compact: false,
          style: V3Text.monoAmount,
          color: V3Colors.ink,
        ),
      ),
      showSeparator: showSeparator,
      semanticLabel: semanticSummary,
      excludeSemanticsWhenLabeled: true,
      onTap: onTap,
    );
  }
}

// =============================================================================
// 8b. "SKIPPED IN <MONTH>" (`V3.16b`, the same as Bills' list, V3.16a)
// =============================================================================

/// EMIs skipped this month: the total on the right, each loan as its Coming
/// up row, and an Undo under each (NO-FRAME: no loan frame has the list).
class _V3LoansSkippedSection extends StatelessWidget {
  final String monthName;
  final List<LoanSkippedItem> items;
  final double total;
  final ValueChanged<LoanSummaryItem> onTapLoan;
  final ValueChanged<LoanSkippedItem> onUndo;

  const _V3LoansSkippedSection({
    super.key,
    required this.monthName,
    required this.items,
    required this.total,
    required this.onTapLoan,
    required this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Skipped in $monthName',
          trailing: CoveAmount(
            amount: total,
            compact: false,
            style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
            color: V3Colors.graphite,
          ),
        ),
        for (var i = 0; i < items.length; i++) ...[
          _V3LoanComingUpRow(
            key: V3LoansPage.skippedRowKey(items[i].loan.subscription.id),
            loan: items[i].loan,
            dueDate: items[i].dueDate,
            isSkipped: true,
            showSeparator: false,
            onTap: () => onTapLoan(items[i].loan),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: V3Button.quiet(
              key: V3LoansPage.skippedUndoKey(items[i].loan.subscription.id),
              label: 'Undo',
              size: V3ButtonSize.small,
              semanticLabel:
                  'Undo skip, ${items[i].loan.subscription.name} for $monthName',
              onPressed: () => onUndo(items[i]),
            ),
          ),
          if (i < items.length - 1)
            const ColoredBox(
              color: V3Colors.line,
              child: SizedBox(height: V3Size.hairline),
            ),
        ],
      ],
    );
  }
}

// =============================================================================
// 9. DAY-ONE EMPTY VIEW (`Figma 486:35826`, `486:35677` & `wave4.js:15–16`)
// =============================================================================

/// Day-one onboarding body for [V3LoansPage] (`Figma 486:35826` + `wave4.js:15–16`).
class V3LoansDayOneBody extends StatelessWidget {
  final VoidCallback onTapAddBankLoan;
  final VoidCallback onTapAddCardEmi;

  const V3LoansDayOneBody({
    super.key,
    required this.onTapAddBankLoan,
    required this.onTapAddCardEmi,
  });

  @override
  Widget build(BuildContext context) => V3DayOneBody(
    picture: V3Art.loans,
    headline: 'See the day you’re loan-free',
    line:
        'Add each loan once: the EMI and how many are left. Cove works out the rest.',
    note: 'No account numbers. Ever.',
    steps: [
      V3DayOneStep(
        key: V3LoansPage.dayOneStepKey(1),
        title: 'Add a bank loan',
        subtitle: 'Car, home, personal, education.',
        onTap: onTapAddBankLoan,
      ),
      V3DayOneStep(
        key: V3LoansPage.dayOneStepKey(2),
        title: 'Add a card EMI',
        subtitle: 'Phones, laptops, no-cost EMIs.',
        onTap: onTapAddCardEmi,
      ),
    ],
  );
}
