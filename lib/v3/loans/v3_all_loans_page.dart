import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../charts/v3_split_bars.dart';
import '../charts/v3_tick_bar.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'v3_close_early_page.dart';
import 'v3_loan_page.dart';
import 'v3_loan_sheet.dart';
import 'v3_loans_page.dart';

/// Builds the hero summary sentence beneath the monthly EMI figure on
/// [V3AllLoansPage] (`Figma 486:16958` & `money.js:191`):
/// - With known regular pay: `"27% of your pay. Free of them all in Aug 2029. ₹23.3L left to pay."`
/// - Without regular pay (`regularPay <= 0`): `"Free of them all in Aug 2029. ₹23.3L left to pay."`
String buildAllLoansHeroSubline(
  LoansOverviewSummary overview, {
  String currencySymbol = '₹',
}) {
  final freeLabel = overview.loanFreeFullYearLabel ?? '';
  final leftShort = formatCoveCurrency(
    overview.leftToPay,
    currencySymbol,
    compact: true,
  );
  final sharePrefix =
      (overview.shareOfPay.isKnown && overview.shareOfPay.percent != null)
          ? '${overview.shareOfPay.percent}% of your pay. '
          : '';
  return '${sharePrefix}Free of them all in $freeLabel. $leftShort left to pay.';
}

/// Cove v3 All loans page (`V3.4f`; Figma `486:16944` `Cove · Loans · 10 Loans (all 19)`,
/// `486:18610` `Cove · Loans · 10b Loans · You folded`, and
/// `docs/cove-v2-handoff/03-prototype/src/money.js` `SCREENS.emis`):
///
/// 1. **Header & Hero (`486:16945` .. `486:16960`)**: `<` back button,
///    `"All loans"` ([V3Text.pageTitle]), `"EVERY MONTH"` with `"<N> RUNNING"`,
///    full Indian-grouped monthly total ([CoveAmount]), prose summary with
///    inline `SpaceMonoCove` figures (`"27% of your pay. Free of them all in Aug 2029. ₹23.3L left to pay."`),
///    and the three stacked tick-bar rows (`MERCHANT EMIS · 4`, `CARD EMIS · 8`,
///    `BANK LOANS · 7`) rendered via [V3SplitBars] with short `K`/`L` amounts.
/// 2. **Close Early Card (`486:17062`)**: white `r14` card
///    `"Want more in hand each month?"`,
///    `"Pick the loans you could pay off. See what it frees up."`, and the
///    primary `burnt` `"Close early"` pill (opens `V3.4j`, debug stub until it lands).
/// 3. **Sort Chips & Collapsible Groups (`486:17071` .. `486:18604`, `486:18610`)**:
///    `36dp` chips `"By who / Ends first / Biggest"` persisted locally via
///    [v3SelectedLoanSortProvider]. `"By who"` groups into `"You · 16"` and
///    `"Ancy · 3"` with monthly sums (`"₹1,14,100 a month"`) and per-session
///    fold chevrons ([v3FoldedLoanGroupsProvider]). `"Ends first"` and
///    `"Biggest"` render flat lists using the handoff sort rules ([sortLoanItems]).
/// 4. **Loan Rows & Navigation (`486:17082`)**: each row renders loan name,
///    `"<Lender> · <Type>"`, monthly EMI in `SpaceMonoCove`, `"<N> left"`, and
///    a `71`-tick [V3TickBar] (`good` green paid, `ghost` remaining). Tapping
///    opens the loan page (`V3.4g`, debug route stub until it lands) while
///    keeping the floating `Money` [V3Nav] bar visible.
/// 5. **Sliver Virtualisation**: built on [V3Scaffold.slivers] + lazy
///    [SliverList] delegates so `40+` loans scroll without jank (`< 16ms/frame`).
class V3AllLoansPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_all_loans_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_all_loans_back_button');
  static const ValueKey<String> heroSectionKey =
      ValueKey<String>('v3_all_loans_hero_section');
  static const ValueKey<String> runningCountLabelKey =
      ValueKey<String>('v3_all_loans_running_count');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_all_loans_hero_amount');
  static const ValueKey<String> heroSublineKey =
      ValueKey<String>('v3_all_loans_hero_subline');
  static const ValueKey<String> splitBarsKey =
      ValueKey<String>('v3_all_loans_split_bars');
  static const ValueKey<String> closeEarlyCardKey =
      ValueKey<String>('v3_all_loans_close_early_card');
  static const ValueKey<String> closeEarlyButtonKey =
      ValueKey<String>('v3_all_loans_close_early_button');
  static const ValueKey<String> justClosedCardKey =
      ValueKey<String>('v3_all_loans_just_closed_card');
  static const ValueKey<String> justClosedCloseMoreButtonKey =
      ValueKey<String>('v3_all_loans_just_closed_close_more');
  static const ValueKey<String> justClosedUndoButtonKey =
      ValueKey<String>('v3_all_loans_just_closed_undo');
  static const ValueKey<String> closedSectionHeaderKey =
      ValueKey<String>('v3_all_loans_closed_section_header');
  static const ValueKey<String> sortChipsRowKey =
      ValueKey<String>('v3_all_loans_sort_chips');
  static const ValueKey<String> dayOneFallbackBodyKey =
      ValueKey<String>('v3_all_loans_day_one_fallback');
  static const ValueKey<String> closeEarlyDebugStubSheetKey =
      ValueKey<String>('v3_all_loans_close_early_stub_sheet');
  static const ValueKey<String> loanPageDebugStubKey =
      ValueKey<String>('v3_all_loans_loan_page_stub');

  static ValueKey<String> sortChipKey(LoanSortMode mode) =>
      ValueKey<String>('v3_all_loans_sort_${mode.name}');

  static ValueKey<String> groupHeaderKey(CommitmentWhoPays who) =>
      ValueKey<String>('v3_all_loans_group_header_${who.wireValue}');

  static ValueKey<String> loanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_all_loans_row_$subscriptionId');

  static ValueKey<String> closedLoanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_all_loans_closed_row_$subscriptionId');

  static ValueKey<String> loanTickBarKey(String subscriptionId) =>
      ValueKey<String>('v3_all_loans_tick_bar_$subscriptionId');

  static ValueKey<String> justAddedBadgeKey(String subscriptionId) =>
      ValueKey<String>('v3_all_loans_just_added_$subscriptionId');

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final VoidCallback? onOpenCloseEarly;
  final ValueChanged<LoanSummaryItem>? onOpenLoan;
  final ValueChanged<CommitmentLoanType>? onOpenAddLoan;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3AllLoansPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onOpenCloseEarly,
    this.onOpenLoan,
    this.onOpenAddLoan,
    this.onSelectNavPlace,
  });

  /// Pushes [V3AllLoansPage] via [CupertinoPageRoute] so `<` back, Android/system
  /// Back, horizontal edge swipe-back, and [V3Nav] tab transitions all work.
  static Future<void> push(
    BuildContext context, {
    String? routeName,
    bool hasBottomNav = true,
    bool? isDebugBuildOverride,
    VoidCallback? onOpenCloseEarly,
    ValueChanged<LoanSummaryItem>? onOpenLoan,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3AllLoansPage(
          hasBottomNav: hasBottomNav,
          isDebugBuildOverride: isDebugBuildOverride,
          onOpenCloseEarly: onOpenCloseEarly,
          onOpenLoan: onOpenLoan,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3AllLoansPage> createState() => _V3AllLoansPageState();
}

class _V3AllLoansPageState extends ConsumerState<V3AllLoansPage> {
  static const double _kBackHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;
  static const double _kChipHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;
  static const double _kSectionHitOverhang =
      (V3Size.minTapTarget - V3Size.sectionHeight) / 2;

  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  bool _closedSectionExpanded = false;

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
        Navigator.of(context).popUntil((route) => route.isFirst);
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
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  Future<void> _handleOpenCloseEarly(BuildContext context) async {
    if (widget.onOpenCloseEarly != null) {
      widget.onOpenCloseEarly!();
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await V3CloseEarlyPage.push(
      context,
      clearInitialSelection: true,
      hasBottomNav: widget.hasBottomNav,
      toastHost: toastHost,
      onSelectNavPlace: widget.onSelectNavPlace,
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

  Future<void> _handleOpenLoan(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    if (widget.onOpenLoan != null) {
      widget.onOpenLoan!(loan);
      return;
    }
    await V3LoanPage.push(
      context,
      subscriptionId: loan.subscription.id,
      fallbackSubscription: loan.subscription,
      hasBottomNav: widget.hasBottomNav,
      isDebugBuildOverride: widget.isDebugBuildOverride,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Widget _buildBottomNavBar(BuildContext hostContext) {
    return Semantics(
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
    );
  }

  Widget _buildScaffold(BuildContext hostContext) {
    final baseOverview = ref.watch(v3LoansBaseOverviewProvider);
    final overview = ref.watch(v3LoansOverviewProvider);
    final sortMode = ref.watch(v3SelectedLoanSortProvider);
    final foldedGroups = ref.watch(v3FoldedLoanGroupsProvider);
    final justAddedLoanId = ref.watch(v3JustAddedLoanIdProvider);
    final justClosedBanner = ref.watch(v3JustClosedLoansNoticeProvider);

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final rawTopPad = math.max(V3Space.headerTop, topInset + V3Space.md);
    final effectiveTopPad = math.max(0.0, rawTopPad - _kBackHitOverhang);

    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final bottomBar =
        showStandaloneBottomNav ? _buildBottomNavBar(hostContext) : null;

    // True Day-one (`0` running loans and `0` closed loans): render the
    // approved Loans Day-one body cleanly without inventing copy.
    if (!overview.hasRunningLoans &&
        overview.closedLoans.isEmpty &&
        justClosedBanner == null) {
      return V3Scaffold(
        key: V3AllLoansPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: effectiveTopPad,
        headerGap: V3Space.pickerSectionTop,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: _V3AllLoansHeader(
            onBack: () => Navigator.of(hostContext).maybePop(),
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: V3LoansDayOneBody(
            key: V3AllLoansPage.dayOneFallbackBodyKey,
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

    final bodySlivers = <Widget>[];

    if (overview.hasRunningLoans) {
      bodySlivers.addAll(<Widget>[
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3AllLoansHeroAndSplitSection(
                key: V3AllLoansPage.heroSectionKey,
                overview: baseOverview,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(top: V3Space.lg),
                child: justClosedBanner != null
                    ? _V3JustClosedLoansCard(
                        key: V3AllLoansPage.justClosedCardKey,
                        entry: justClosedBanner,
                        showCloseMore: overview.hasRunningLoans,
                        onTapCloseMore: () => _handleOpenCloseEarly(hostContext),
                        onTapUndo: () {
                          final undoFn = justClosedBanner.onUndo;
                          ref
                              .read(v3JustClosedLoansNoticeProvider.notifier)
                              .clear();
                          if (undoFn != null) {
                            unawaited(undoFn());
                          }
                        },
                      )
                    : _V3CloseEarlyCard(
                        key: V3AllLoansPage.closeEarlyCardKey,
                        onTapCloseEarly: () =>
                            _handleOpenCloseEarly(hostContext),
                      ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(4.0),
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: const EdgeInsets.only(
                top: V3Space.pickerSectionTop - _kChipHitOverhang,
                bottom: V3Space.sm - _kChipHitOverhang,
              ),
              child: _V3AllLoansSortChipsRow(
                key: V3AllLoansPage.sortChipsRowKey,
                selectedMode: sortMode,
                onSelectMode: (mode) {
                  unawaited(
                    ref.read(v3SelectedLoanSortProvider.notifier).select(mode),
                  );
                },
              ),
            ),
          ),
        ),
      ]);

      if (sortMode == LoanSortMode.byWho) {
        final groups = overview.byWhoGroups;
        for (var gIdx = 0; gIdx < groups.length; gIdx++) {
          final group = groups[gIdx];
          final isFolded = foldedGroups.contains(group.who);
          final topGap = math.max(
            0.0,
            V3Size.chipHeight - (gIdx == 0 ? 0.0 : _kSectionHitOverhang),
          );

          bodySlivers.add(
            SliverToBoxAdapter(
              child: Semantics(
                sortKey: OrdinalSortKey(5.0 + gIdx * 2.0),
                container: true,
                explicitChildNodes: true,
                child: Padding(
                  padding: EdgeInsets.only(top: topGap),
                  child: _V3AllLoansPersonGroupHeader(
                    key: V3AllLoansPage.groupHeaderKey(group.who),
                    group: group,
                    isFolded: isFolded,
                    onToggle: () {
                      ref
                          .read(v3FoldedLoanGroupsProvider.notifier)
                          .toggle(group.who);
                    },
                  ),
                ),
              ),
            ),
          );

          if (!isFolded && group.loans.isNotEmpty) {
            final orderedGroupLoans = justAddedLoanId == null
                ? group.loans
                : <LoanSummaryItem>[
                    for (final l in group.loans)
                      if (l.subscription.id == justAddedLoanId) l,
                    for (final l in group.loans)
                      if (l.subscription.id != justAddedLoanId) l,
                  ];
            final groupBaseOrder = 5.0 + gIdx * 2.0;
            bodySlivers.add(
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (itemContext, index) {
                    final loan = orderedGroupLoans[index];
                    return Semantics(
                      sortKey: OrdinalSortKey(
                        groupBaseOrder + (index + 1) * 0.0001,
                      ),
                      container: true,
                      explicitChildNodes: true,
                      child: RepaintBoundary(
                        child: _V3AllLoansRow(
                          key: V3AllLoansPage.loanRowKey(loan.subscription.id),
                          loan: loan,
                          isJustAdded: loan.subscription.id == justAddedLoanId,
                          onTap: () => _handleOpenLoan(itemContext, loan),
                        ),
                      ),
                    );
                  },
                  childCount: orderedGroupLoans.length,
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: false,
                ),
              ),
            );
          }
        }
      } else {
        final flatLoans = overview.sortedLoans;
        bodySlivers.add(
          const SliverToBoxAdapter(
            child: SizedBox(height: V3Space.md),
          ),
        );
        bodySlivers.add(
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (itemContext, index) {
                final loan = flatLoans[index];
                return Semantics(
                  sortKey: OrdinalSortKey(5.0 + index * 0.0001),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: _V3AllLoansRow(
                      key: V3AllLoansPage.loanRowKey(loan.subscription.id),
                      loan: loan,
                      isJustAdded: loan.subscription.id == justAddedLoanId,
                      onTap: () => _handleOpenLoan(itemContext, loan),
                    ),
                  ),
                );
              },
              childCount: flatLoans.length,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
            ),
          ),
        );
      }
    } else if (justClosedBanner != null) {
      bodySlivers.add(
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: const EdgeInsets.only(top: V3Space.md),
              child: _V3JustClosedLoansCard(
                key: V3AllLoansPage.justClosedCardKey,
                entry: justClosedBanner,
                showCloseMore: false,
                onTapCloseMore: () => _handleOpenCloseEarly(hostContext),
                onTapUndo: () {
                  final undoFn = justClosedBanner.onUndo;
                  ref.read(v3JustClosedLoansNoticeProvider.notifier).clear();
                  if (undoFn != null) {
                    unawaited(undoFn());
                  }
                },
              ),
            ),
          ),
        ),
      );
    }

    if (overview.closedLoans.isNotEmpty) {
      final isExpanded = !overview.hasRunningLoans || _closedSectionExpanded;
      bodySlivers.add(
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(14.0),
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: EdgeInsets.only(
                top: overview.hasRunningLoans || justClosedBanner != null
                    ? math.max(0.0, V3Size.chipHeight - _kSectionHitOverhang)
                    : V3Space.md,
              ),
              child: _V3AllLoansClosedSectionHeader(
                key: V3AllLoansPage.closedSectionHeaderKey,
                count: overview.closedLoans.length,
                isFolded: !isExpanded,
                onToggle: () {
                  setState(() {
                    _closedSectionExpanded = !_closedSectionExpanded;
                  });
                },
              ),
            ),
          ),
        ),
      );

      if (isExpanded) {
        bodySlivers.add(
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (itemContext, index) {
                final loan = overview.closedLoans[index];
                return Semantics(
                  sortKey: OrdinalSortKey(14.0 + (index + 1) * 0.0001),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3AllLoansClosedRow(
                    key: V3AllLoansPage.closedLoanRowKey(loan.subscription.id),
                    loan: loan,
                    showDivider: index < overview.closedLoans.length - 1,
                    onTap: () => _handleOpenLoan(itemContext, loan),
                  ),
                );
              },
              childCount: overview.closedLoans.length,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
            ),
          ),
        );
      }
    }

    return V3Scaffold.slivers(
      key: V3AllLoansPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: effectiveTopPad,
      headerGap: V3Space.md,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: _V3AllLoansHeader(
          onBack: () => Navigator.of(hostContext).maybePop(),
        ),
      ),
      bodySlivers: bodySlivers,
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
// 1. HEADER (`486:16945` .. `486:16949`)
// =============================================================================

class _V3AllLoansHeader extends StatelessWidget {
  static const double _kBackHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;

  final VoidCallback onBack;

  const _V3AllLoansHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _V3AllLoansBackButton(onTap: onBack),
        const SizedBox(height: V3Space.pageMargin - _kBackHitOverhang),
        Semantics(
          header: true,
          child: Text(
            'All loans',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
      ],
    );
  }
}

/// Accessible `48×48dp` (`[V3Size.minTapTarget]`) `<` back button matching
/// Figma `486:16946` (`40×36dp` visual slot, `24×24dp` left-aligned `chevron-left`).
class _V3AllLoansBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3AllLoansBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3AllLoansPage.backButtonKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Back',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: V3Size.iconPlate,
                height: V3Size.chipHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.fabIcon,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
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
// 2. HERO & STACKED TICK-BAR ROWS (`486:16951` .. `486:17041`)
// =============================================================================

class _V3AllLoansHeroAndSplitSection extends StatelessWidget {
  final LoansOverviewSummary overview;

  const _V3AllLoansHeroAndSplitSection({
    super.key,
    required this.overview,
  });

  String _heroSemanticLabel(String subline) {
    final fullAmount = formatCoveCurrency(
      overview.monthlyEmis,
      '₹',
      compact: false,
    );
    return 'Every month, ${overview.activeLoanCount} running: $fullAmount. $subline';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final subline = buildAllLoansHeroSubline(overview);
    final splitItems = overview.typeBreakdown.toSplitBarItems();

    final leftEyebrow = Text(
      'EVERY MONTH',
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    );

    final rightRunning = V3InlineMonoText(
      key: V3AllLoansPage.runningCountLabelKey,
      text: '${overview.activeLoanCount} RUNNING',
      proseStyle: V3Text.widgetCaps.copyWith(
        letterSpacing: 0.88,
        color: V3Colors.graphite,
      ),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: 0.88,
        color: V3Colors.graphite,
      ),
    );

    final eyebrowRow = textScale > 1.35
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [leftEyebrow, rightRunning],
          )
        : Row(
            children: [
              Expanded(child: leftEyebrow),
              const SizedBox(width: V3Space.sm),
              rightRunning,
            ],
          );

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.pickerSectionTop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: _heroSemanticLabel(subline),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                eyebrowRow,
                const SizedBox(height: V3Space.sheetTopPadding),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: V3MonoFloorBox.figureOnly(
                    child: CoveAmount(
                      key: V3AllLoansPage.heroAmountKey,
                      amount: overview.monthlyEmis,
                      compact: false,
                      style: V3Text.monoAmountInput,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.navPadding),
                V3InlineMonoText(
                  key: V3AllLoansPage.heroSublineKey,
                  text: subline,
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
          if (splitItems.isNotEmpty) ...[
            const SizedBox(height: V3Space.lg),
            V3SplitBars(
              key: V3AllLoansPage.splitBarsKey,
              items: splitItems,
              total: overview.monthlyEmis,
              compactAmounts: true,
              semanticTitle: 'Loans by kind',
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// 3. CLOSE EARLY CARD (`486:17062`)
// =============================================================================

class _V3CloseEarlyCard extends StatelessWidget {
  static const double _kButtonHitOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final VoidCallback onTapCloseEarly;

  const _V3CloseEarlyCard({
    super.key,
    required this.onTapCloseEarly,
  });

  @override
  Widget build(BuildContext context) {
    final pillShape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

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
          V3Space.md - _kButtonHitOverhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label:
                  'Want more in hand each month? Pick the loans you could pay off. See what it frees up.',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Want more in hand each month?',
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  Text(
                    'Pick the loans you could pay off. See what it frees up.',
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.cardPadding - _kButtonHitOverhang),
            Semantics(
              key: V3AllLoansPage.closeEarlyButtonKey,
              button: true,
              enabled: true,
              onTap: onTapCloseEarly,
              label: 'Close early',
              excludeSemantics: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: V3Size.minTapTarget,
                  minHeight: V3Size.minTapTarget,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1.0,
                  heightFactor: 1.0,
                  child: Material(
                    color: V3Colors.burnt,
                    shape: pillShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      customBorder: pillShape,
                      onTap: onTapCloseEarly,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: V3Size.buttonSmallHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: V3Space.md,
                            vertical: V3Space.sm,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Close early',
                                  style: V3Text.pill.copyWith(
                                    color: V3Colors.paper,
                                  ),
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
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 4. SORT CHIPS (`486:17071`: `By who / Ends first / Biggest`)
// =============================================================================

class _V3AllLoansSortChipsRow extends StatelessWidget {
  final LoanSortMode selectedMode;
  final ValueChanged<LoanSortMode> onSelectMode;

  const _V3AllLoansSortChipsRow({
    super.key,
    required this.selectedMode,
    required this.onSelectMode,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: V3Space.sm,
      runSpacing: 0.0,
      children: [
        for (final mode in LoanSortMode.values)
          _V3AllLoansSortChip(
            key: V3AllLoansPage.sortChipKey(mode),
            label: mode.label,
            selected: selectedMode == mode,
            onTap: () => onSelectMode(mode),
          ),
      ],
    );
  }
}

/// `36dp` squircle sort chip (`Figma 486:17073`..`486:17077`) with pure white
/// [V3Colors.paper] fill when unselected and [V3Colors.ink] fill when selected,
/// wrapped inside a `48×48dp` ([V3Size.minTapTarget]) accessible hit area.
class _V3AllLoansSortChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _V3AllLoansSortChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fillColor = selected ? V3Colors.ink : V3Colors.paper;
    final textColor = selected ? V3Colors.paper : V3Colors.ink;
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      selected: selected,
      enabled: true,
      onTap: onTap,
      label: label,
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
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.chip,
                  color: fillColor,
                  smoothing: V3Radius.smoothing,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.chipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.gridGap,
                      vertical: V3Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            style: V3Text.pill.copyWith(color: textColor),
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
// 5. COLLAPSIBLE PERSON SECTION HEADER (`486:17080` & `486:18746`)
// =============================================================================

class _V3AllLoansPersonGroupHeader extends StatelessWidget {
  final LoanPersonGroup group;
  final bool isFolded;
  final VoidCallback onToggle;

  const _V3AllLoansPersonGroupHeader({
    super.key,
    required this.group,
    required this.isFolded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final monthlyLabel = group.formatMonthlyTotalLabel();
    final stateWord = isFolded ? 'collapsed' : 'expanded';
    final spokenLabel =
        '${group.label}, ${group.count} ${group.count == 1 ? 'loan' : 'loans'}, '
        '$monthlyLabel, $stateWord';

    final titleWidget = V3InlineMonoText(
      text: group.titleWithCount,
      proseStyle: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w700,
        color: V3Colors.ink,
      ),
      monoStyle: V3Text.monoAmount.copyWith(
        fontWeight: FontWeight.w700,
        color: V3Colors.ink,
      ),
    );

    final rightWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: V3InlineMonoText(
            text: monthlyLabel,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(width: V3Space.sm),
        V3Icons.of(
          isFolded ? V3IconKey.chevronDown : V3IconKey.chevronUp,
          size: V3Size.chevron,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      ],
    );

    final Widget content = textScale > 1.45
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              children: [titleWidget, rightWidget],
            ),
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleWidget),
              const SizedBox(width: V3Space.sm),
              rightWidget,
            ],
          );

    return Semantics(
      button: true,
      header: true,
      enabled: true,
      expanded: !isFolded,
      onTap: onToggle,
      label: spokenLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: V3Size.hairline,
            color: V3Colors.ink,
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: content,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 6. LOAN ROW WITH PROGRESS TICK BAR (`486:17082`)
// =============================================================================

class _V3AllLoansRow extends StatelessWidget {
  /// Number of `1dp` vertical progress ticks drawn across the `353dp` column in
  /// Figma `486:17090` (`17091..17161` = `71`) and `money.js:221`.
  static const int _kLoanProgressTickCount = 71;

  final LoanSummaryItem loan;
  final bool isJustAdded;
  final VoidCallback onTap;

  const _V3AllLoansRow({
    super.key,
    required this.loan,
    this.isJustAdded = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final subtitle = loan.lenderThenTypeSubtitle;
    final leftLabel = '${loan.leftInstallments} left';
    final paidShare = loan.totalInstallments > 0
        ? (loan.paidInstallments / loan.totalInstallments).clamp(0.0, 1.0)
        : 1.0;

    final formattedEmi = formatCoveCurrency(
      loan.monthlyEmi,
      '₹',
      compact: false,
    );
    final justAddedSpoken = isJustAdded ? 'just added, ' : '';
    final spokenLabel =
        '${loan.subscription.name}, $justAddedSpoken$subtitle, $formattedEmi a month, '
        '$leftLabel, ${loan.paidInstallments} of ${loan.totalInstallments} paid';

    final Widget titleLine = isJustAdded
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
                key: V3AllLoansPage.justAddedBadgeKey(loan.subscription.id),
                style: V3Text.widgetCaps.copyWith(color: V3Colors.burnt),
              ),
            ],
          )
        : Text(
            loan.subscription.name,
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          );

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleLine,
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: subtitle,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final bool stackTopRow = textScale > 1.35;
    final rightColumn = Column(
      crossAxisAlignment:
          stackTopRow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        CoveAmount(
          amount: loan.monthlyEmi,
          compact: false,
          style: V3Text.monoAmount,
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: leftLabel,
          textAlign: stackTopRow ? TextAlign.left : TextAlign.right,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final Widget topSection = stackTopRow
        ? CoveReflowRow(
            allowStack: true,
            forceStack: textScale >= 1.75,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            maxInlineTrailingFraction: 0.45,
            minInlineBodyWidth: 140.0,
            body: leftColumn,
            trailing: rightColumn,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: leftColumn),
              const SizedBox(width: V3Space.gridGap),
              rightColumn,
            ],
          );

    final hitShape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: spokenLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: hitShape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: V3Size.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: V3Space.cardPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  topSection,
                  const SizedBox(height: V3Space.sheetTopPadding),
                  V3TickBar(
                    key: V3AllLoansPage.loanTickBarKey(loan.subscription.id),
                    count: _kLoanProgressTickCount,
                    filledShare: paidShare,
                    color: V3Colors.good,
                    unfilledColor: V3Colors.ghost,
                    height: V3Size.linkArrow,
                    strokeWidth: V3Size.iconStroke,
                    expand: true,
                    animateOnMount: false,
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
// 7. POST-CLOSE CONFIRMATION CARD (`486:19825`: `"3 loans closed"`) & CLOSED SECTION
// =============================================================================

class _V3JustClosedLoansCard extends StatelessWidget {
  static const double _kButtonHitOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3JustClosedLoansBannerEntry entry;
  final bool showCloseMore;
  final VoidCallback onTapCloseMore;
  final VoidCallback onTapUndo;

  const _V3JustClosedLoansCard({
    super.key,
    required this.entry,
    required this.showCloseMore,
    required this.onTapCloseMore,
    required this.onTapUndo,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final notice = entry.notice;
    final pillShape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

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
          V3Space.md - _kButtonHitOverhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '${notice.title}. ${notice.body}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      V3Icons.of(
                        V3IconKey.tick,
                        size: V3Size.chevron,
                        color: V3Colors.good,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: V3Space.sm),
                      Expanded(
                        child: V3InlineMonoText(
                          text: notice.title,
                          proseStyle: V3Text.rowTitle.copyWith(
                            color: V3Colors.ink,
                          ),
                          monoStyle: V3Text.monoRow.copyWith(
                            fontWeight: FontWeight.w700,
                            color: V3Colors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.xs),
                  Padding(
                    padding: EdgeInsets.only(
                      left: textScale > 1.35
                          ? 0.0
                          : V3Size.chevron + V3Space.sm,
                    ),
                    child: V3InlineMonoText(
                      text: notice.body,
                      proseStyle: V3Text.small.copyWith(
                        color: V3Colors.graphite,
                      ),
                      monoStyle: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.cardPadding - _kButtonHitOverhang),
            Wrap(
              spacing: V3Space.md,
              runSpacing: 0.0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (showCloseMore)
                  Semantics(
                    key: V3AllLoansPage.justClosedCloseMoreButtonKey,
                    button: true,
                    enabled: true,
                    onTap: onTapCloseMore,
                    label: 'Close more',
                    excludeSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: V3Size.minTapTarget,
                        minHeight: V3Size.minTapTarget,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1.0,
                        heightFactor: 1.0,
                        child: Material(
                          color: V3Colors.burnt,
                          shape: pillShape,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            customBorder: pillShape,
                            onTap: onTapCloseMore,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: V3Size.buttonSmallHeight,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: V3Space.md,
                                  vertical: V3Space.sm,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Close more',
                                        style: V3Text.pill.copyWith(
                                          color: V3Colors.paper,
                                        ),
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
                if (entry.onUndo != null)
                  Semantics(
                    key: V3AllLoansPage.justClosedUndoButtonKey,
                    button: true,
                    enabled: true,
                    onTap: onTapUndo,
                    label: 'Undo',
                    excludeSemantics: true,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: pillShape,
                        onTap: onTapUndo,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: V3Size.minTapTarget,
                            minHeight: V3Size.minTapTarget,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: V3Space.xs,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: 1.0,
                              child: Text(
                                'Undo',
                                style: V3Text.pill.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _V3AllLoansClosedSectionHeader extends StatelessWidget {
  final int count;
  final bool isFolded;
  final VoidCallback onToggle;

  const _V3AllLoansClosedSectionHeader({
    super.key,
    required this.count,
    required this.isFolded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final stateWord = isFolded ? 'collapsed' : 'expanded';
    final spokenLabel =
        'Closed, $count ${count == 1 ? 'loan' : 'loans'}, $stateWord';

    return Semantics(
      button: true,
      header: true,
      enabled: true,
      expanded: !isFolded,
      onTap: onToggle,
      label: spokenLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: V3Size.hairline,
            color: V3Colors.ink,
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: V3InlineMonoText(
                        text: 'Closed · $count',
                        proseStyle: V3Text.cardTitle.copyWith(
                          fontWeight: FontWeight.w700,
                          color: V3Colors.ink,
                        ),
                        monoStyle: V3Text.monoAmount.copyWith(
                          fontWeight: FontWeight.w700,
                          color: V3Colors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: V3Space.sm),
                    V3Icons.of(
                      isFolded ? V3IconKey.chevronDown : V3IconKey.chevronUp,
                      size: V3Size.chevron,
                      color: V3Colors.graphite,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _V3AllLoansClosedRow extends StatelessWidget {
  final LoanSummaryItem loan;
  final bool showDivider;
  final VoidCallback onTap;

  const _V3AllLoansClosedRow({
    super.key,
    required this.loan,
    required this.showDivider,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final closedLabel = loan.closedHow == CommitmentClosedHow.early
        ? 'Closed early'
        : 'Paid off';
    final subtitle = loan.lenderThenTypeSubtitle;

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: loan.subscription.name,
          proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          monoStyle: V3Text.monoRow.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: subtitle,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final rightBadge = Text(
      closedLabel,
      style: V3Text.small.copyWith(
        fontWeight: FontWeight.w600,
        color: V3Colors.goodTextOnBg,
      ),
    );

    final rowLayout = textScale > 1.35
        ? CoveReflowRow(
            allowStack: true,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            body: leftColumn,
            trailing: rightBadge,
          )
        : Row(
            children: [
              Expanded(child: leftColumn),
              const SizedBox(width: V3Space.gridGap),
              rightBadge,
            ],
          );

    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: '${loan.subscription.name}, $subtitle, $closedLabel',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: V3Space.gridGap,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: rowLayout,
                  ),
                ),
              ),
            ),
          ),
          if (showDivider)
            Container(
              height: V3Size.hairline,
              color: V3Colors.line,
            ),
        ],
      ),
    );
  }
}
