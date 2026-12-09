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
import '../../features/profile/preferences_controller.dart';
import '../add/v3_add.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../home/v3_home_actions.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'loan_page_helpers.dart' show formatLoanInterestValue;
import 'v3_loan_celebrations.dart';
import 'v3_loan_view.dart';
import 'v3_loan_sheet.dart';
import 'v3_loans_page.dart';
import 'v3_mark_loans_closed_sheet.dart';

/// Cove v3 `"Close early"` page (`V3.4j` item 1; Figma `486:19439`
/// `Cove · Loans · 12 Close early (3 picked)` and
/// `docs/cove-v2-handoff/03-prototype/src/money.js` `SCREENS.closeEarly`):
///
/// 1. **Header (`486:19440` .. `486:19445`)**: `<` back button, `"Close early"`
///    ([V3Text.pageTitle]), and `"Tick what you could pay off. Cove shows what it frees up."`
/// 2. **Live Summary Card (`486:19446`)**: white `r14` card driven by `V3.4b`
///    step 6 ([v3CloseEarlySummaryProvider]):
///    - `"IF YOU CLOSE THESE 3"` / `"IF YOU CLOSE THIS 1"` / `"IF YOU CLOSE NOTHING"`
///    - Green hero [CoveAmount] (`₹12,000` in [V3Colors.goodText] when picked,
///      [V3Colors.midText] when `₹0`) + `"more in hand every month"`
///    - `"OVER THE NEXT YEAR"` (`12 × moreInHandPerMonth`) and `"TO CLOSE THEM NOW"`
///    - `"That’s what’s left on them. Your lender’s payoff figure is often a little lower."`
/// 3. **Sort Chips (`486:19462`)**: `"By who / Ends first / Biggest"` persisted
///    via [v3SelectedLoanSortProvider].
/// 4. **Selectable Loan List (`486:19469` .. `486:19654`)**: round `24dp` tick
///    circles (`smoothing: 0.0`), loan name (`Bold` when picked), `"<Lender> · <N> left"`,
///    right-aligned `leftToPay` and `"₹X a month"` (`[V3Colors.goodTextOnBg]`
///    SemiBold when picked).
/// 5. **Primary Action (`486:19655` .. `486:19660`)**: burnt `"Mark N as closed"`
///    button (disabled when `0` picked) + `"Do this once you’ve paid them off. Cove takes them off your loans."`
/// 6. **Closed Section (`V3.4g` item 6 & `V3.4j` item 2)**: collapsible
///    `"Closed · <N>"` section when closed loans exist so read-only closed loans
///    (and same-day `"Reopen"`) remain reachable.
class V3CloseEarlyPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_close_early_page',
  );
  static const ValueKey<String> backButtonKey = ValueKey<String>(
    'v3_close_early_back_button',
  );
  static const ValueKey<String> subtitleKey = ValueKey<String>(
    'v3_close_early_subtitle',
  );
  static const ValueKey<String> summaryCardKey = ValueKey<String>(
    'v3_close_early_summary_card',
  );
  static const ValueKey<String> cardHeaderKey = ValueKey<String>(
    'v3_close_early_card_header',
  );
  static const ValueKey<String> heroAmountKey = ValueKey<String>(
    'v3_close_early_hero_amount',
  );
  static const ValueKey<String> overNextYearAmountKey = ValueKey<String>(
    'v3_close_early_over_next_year_amount',
  );
  static const ValueKey<String> toCloseNowAmountKey = ValueKey<String>(
    'v3_close_early_to_close_now_amount',
  );
  static const ValueKey<String> interestSkipAmountKey = ValueKey<String>(
    'v3_close_early_interest_skip_amount',
  );
  static const ValueKey<String> cardFootnoteKey = ValueKey<String>(
    'v3_close_early_card_footnote',
  );
  static const ValueKey<String> sortChipsRowKey = ValueKey<String>(
    'v3_close_early_sort_chips',
  );
  static const ValueKey<String> markClosedButtonKey = ValueKey<String>(
    'v3_close_early_mark_closed_button',
  );
  static const ValueKey<String> ctaFootnoteKey = ValueKey<String>(
    'v3_close_early_cta_footnote',
  );
  static const ValueKey<String> closedSectionHeaderKey = ValueKey<String>(
    'v3_close_early_closed_section_header',
  );
  static const ValueKey<String> dayOneFallbackBodyKey = ValueKey<String>(
    'v3_close_early_day_one_fallback',
  );

  static ValueKey<String> sortChipKey(LoanSortMode mode) =>
      ValueKey<String>('v3_close_early_sort_${mode.name}');

  static ValueKey<String> groupHeaderKey(CommitmentWhoPays who) =>
      ValueKey<String>('v3_close_early_group_header_${who.wireValue}');

  static ValueKey<String> loanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_close_early_row_$subscriptionId');

  static ValueKey<String> loanTickKey(String subscriptionId) =>
      ValueKey<String>('v3_close_early_tick_$subscriptionId');

  static ValueKey<String> loanMonthlyLabelKey(String subscriptionId) =>
      ValueKey<String>('v3_close_early_monthly_$subscriptionId');

  static ValueKey<String> closedLoanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_close_early_closed_row_$subscriptionId');

  final ScrollController? scrollController;
  final bool hasBottomNav;
  final Set<String>? initialPickedIds;
  final V3ToastHostState? toastHost;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3CloseEarlyPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.initialPickedIds,
    this.toastHost,
    this.onSelectNavPlace,
  });

  /// Pushes [V3CloseEarlyPage] via [CupertinoPageRoute]:
  /// - Hand-off from `All loans` passes `clearInitialSelection: true` so the
  ///   picker starts clean unless the user ticks loans.
  /// - Hand-off from a single loan page passes `initialPickedIds: {loanId}` so
  ///   that loan arrives pre-ticked (`V3.4j` item 1).
  static Future<void> push(
    BuildContext context, {
    Set<String>? initialPickedIds,
    bool clearInitialSelection = false,
    String? routeName,
    bool hasBottomNav = true,
    V3ToastHostState? toastHost,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    if (initialPickedIds != null) {
      container
          .read(v3CloseEarlyPickedIdsProvider.notifier)
          .setPicked(initialPickedIds);
    } else if (clearInitialSelection) {
      container.read(v3CloseEarlyPickedIdsProvider.notifier).clear();
    }
    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3CloseEarlyPage(
          hasBottomNav: hasBottomNav,
          toastHost: resolvedToastHost,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3CloseEarlyPage> createState() => _V3CloseEarlyPageState();
}

class _V3CloseEarlyPageState extends ConsumerState<V3CloseEarlyPage> {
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
  void initState() {
    super.initState();
    final seeded = widget.initialPickedIds;
    if (seeded != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(v3CloseEarlyPickedIdsProvider.notifier).setPicked(seeded);
      });
    }
  }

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
    final now = ref.homeNow();
    await V3AddFlow.show(context, anchor: now);
  }

  Future<void> _handleOpenClosedLoan(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    await V3LoanItem.open(
      context,
      loan.subscription.id,
      fallback: loan.subscription,
    );
  }

  Future<void> _handleMarkClosed(
    BuildContext hostContext,
    List<LoanSummaryItem> pickedLoans,
  ) async {
    if (pickedLoans.isEmpty) return;

    final container = ProviderScope.containerOf(hostContext, listen: false);
    final navigator = Navigator.of(hostContext);
    final rootContext = navigator.context;
    final callerToastHost =
        widget.toastHost ??
        V3ToastHost.maybeOf(hostContext) ??
        _localToastHostKey.currentState;
    final currencySymbol = ref.read(currencyPreferenceProvider).symbol;

    final result = await openMarkLoansClosedSheet(
      hostContext,
      pickedLoans: pickedLoans,
    );
    if (result == null || !result.didConfirm) return;

    final notice = JustClosedLoansNotice(
      closedIds: result.closedIds,
      closedNames: result.closedNames,
      freedMonthlyAmount: result.freedMonthlyAmount,
      closedOn: result.closedOn,
      currencySymbol: currencySymbol,
    );

    Future<void> handleUndo() async {
      container.read(v3JustClosedLoansNoticeProvider.notifier).clear();
      if (result.onUndo != null) {
        await result.onUndo!();
      }
    }

    container.read(v3CloseEarlyPickedIdsProvider.notifier).clear();
    container
        .read(v3JustClosedLoansNoticeProvider.notifier)
        .show(notice, onUndo: handleUndo);

    if (mounted && navigator.canPop()) {
      navigator.pop();
    }

    final rolledBefore = container.read(v3LoanPlanRolledClosedEmiProvider);
    if (rootContext.mounted) {
      await V3LoanCelebrationPresenter.presentAfterLoanClose(
        context: rootContext,
        container: container,
        closedLoanIds: result.closedIds,
        closedOnOverride: result.closedOn,
        hasBottomNav: widget.hasBottomNav,
        toastHost: callerToastHost,
        onSelectNavPlace: widget.onSelectNavPlace,
      );
    }
    final rolledAfter = container.read(v3LoanPlanRolledClosedEmiProvider);
    final showedPlanRolloverToast = rolledAfter > rolledBefore + 1e-6;

    if (!showedPlanRolloverToast) {
      if (callerToastHost != null && callerToastHost.mounted) {
        callerToastHost.show(
          CoveToastEntry(
            message: notice.toastMessage,
            undoLabel: 'Undo',
            onUndo: () {
              unawaited(handleUndo());
            },
          ),
        );
      } else if (rootContext.mounted) {
        showV3OrLegacyUndoToast(
          rootContext,
          message: notice.toastMessage,
          onUndo: handleUndo,
        );
      }
    }
  }

  Widget _buildBottomNavBar() {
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
    // The summary and the picked ids are NOT watched here: a tick changes both
    // on every tap, and the page (every sliver and every visible row) would be
    // built again each time. The summary card, the Mark button and each row
    // watch only what they show.
    final overview = ref.watch(v3ViewLoansOverviewProvider);
    final sortMode = ref.watch(v3SelectedLoanSortProvider);
    final foldedGroups = ref.watch(v3FoldedLoanGroupsProvider);
    final currencySymbol = ref.watch(currencyPreferenceProvider).symbol;

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final rawTopPad = math.max(V3Space.headerTop, topInset + V3Space.md);
    final effectiveTopPad = math.max(0.0, rawTopPad - _kBackHitOverhang);

    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final bottomBar = showStandaloneBottomNav ? _buildBottomNavBar() : null;

    if (!overview.hasRunningLoans && overview.closedLoans.isEmpty) {
      return V3Scaffold(
        key: V3CloseEarlyPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: effectiveTopPad,
        headerGap: V3Space.pickerSectionTop,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: _V3CloseEarlyHeader(
            onBack: () => Navigator.of(hostContext).maybePop(),
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: V3LoansDayOneBody(
            key: V3CloseEarlyPage.dayOneFallbackBodyKey,
            onTapAddBankLoan: () {
              final toastHost =
                  widget.toastHost ??
                  V3ToastHost.maybeOf(hostContext) ??
                  _localToastHostKey.currentState;
              unawaited(
                openAddLoan(
                  hostContext,
                  loanType: CommitmentLoanType.bank,
                  toastHost: toastHost,
                ),
              );
            },
            onTapAddCardEmi: () {
              final toastHost =
                  widget.toastHost ??
                  V3ToastHost.maybeOf(hostContext) ??
                  _localToastHostKey.currentState;
              unawaited(
                openAddLoan(
                  hostContext,
                  loanType: CommitmentLoanType.cardEmi,
                  toastHost: toastHost,
                ),
              );
            },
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
              child: Consumer(
                builder: (context, ref, _) => _V3CloseEarlySummaryCard(
                  key: V3CloseEarlyPage.summaryCardKey,
                  summary: ref.watch(v3CloseEarlySummaryProvider),
                  currencySymbol: currencySymbol,
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: const EdgeInsets.only(
                top: V3Space.lg - _kChipHitOverhang,
                bottom: V3Space.sm - _kChipHitOverhang,
              ),
              child: _V3CloseEarlySortChipsRow(
                key: V3CloseEarlyPage.sortChipsRowKey,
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
            (gIdx == 0 ? V3Space.md : V3Space.pickerSectionTop) -
                (gIdx == 0 ? 0.0 : _kSectionHitOverhang),
          );

          bodySlivers.add(
            SliverToBoxAdapter(
              child: Semantics(
                sortKey: OrdinalSortKey(4.0 + gIdx * 2.0),
                container: true,
                explicitChildNodes: true,
                child: Padding(
                  padding: EdgeInsets.only(top: topGap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _V3CloseEarlyPersonGroupHeader(
                        key: V3CloseEarlyPage.groupHeaderKey(group.who),
                        group: group,
                        isFolded: isFolded,
                        onToggle: () {
                          ref
                              .read(v3FoldedLoanGroupsProvider.notifier)
                              .toggle(group.who);
                        },
                      ),
                      if (!isFolded && group.loans.isNotEmpty)
                        const _V3CloseEarlyColumnHeader(),
                    ],
                  ),
                ),
              ),
            ),
          );

          if (!isFolded && group.loans.isNotEmpty) {
            final groupBaseOrder = 4.0 + gIdx * 2.0;
            bodySlivers.add(
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (itemContext, index) {
                    final loan = group.loans[index];
                    final id = loan.subscription.id;
                    return Semantics(
                      sortKey: OrdinalSortKey(
                        groupBaseOrder + (index + 1) * 0.0001,
                      ),
                      container: true,
                      explicitChildNodes: true,
                      child: RepaintBoundary(
                        child: Consumer(
                          builder: (context, ref, _) => _V3CloseEarlyLoanRow(
                            key: V3CloseEarlyPage.loanRowKey(id),
                            loan: loan,
                            isPicked: ref.watch(
                              v3CloseEarlyPickedIdsProvider.select(
                                (ids) => ids.contains(id),
                              ),
                            ),
                            currencySymbol: currencySymbol,
                            showDivider: index < group.loans.length - 1,
                            onToggle: () {
                              ref
                                  .read(v3CloseEarlyPickedIdsProvider.notifier)
                                  .toggle(id);
                            },
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: group.loans.length,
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
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: V3Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(height: V3Size.hairline, color: V3Colors.ink),
                  const SizedBox(height: V3Space.xs),
                  const _V3CloseEarlyColumnHeader(),
                ],
              ),
            ),
          ),
        );
        bodySlivers.add(
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (itemContext, index) {
                final loan = flatLoans[index];
                final id = loan.subscription.id;
                return Semantics(
                  sortKey: OrdinalSortKey(4.0 + index * 0.0001),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: Consumer(
                      builder: (context, ref, _) => _V3CloseEarlyLoanRow(
                        key: V3CloseEarlyPage.loanRowKey(id),
                        loan: loan,
                        isPicked: ref.watch(
                          v3CloseEarlyPickedIdsProvider.select(
                            (ids) => ids.contains(id),
                          ),
                        ),
                        currencySymbol: currencySymbol,
                        showDivider: index < flatLoans.length - 1,
                        onToggle: () {
                          ref
                              .read(v3CloseEarlyPickedIdsProvider.notifier)
                              .toggle(id);
                        },
                      ),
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

      bodySlivers.add(
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(12.0),
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: const EdgeInsets.only(top: V3Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Consumer(
                    builder: (context, ref, _) {
                      final summary = ref.watch(v3CloseEarlySummaryProvider);
                      return V3Button.primary(
                        key: V3CloseEarlyPage.markClosedButtonKey,
                        label: summary.markClosedButtonLabel,
                        monoFigures: true,
                        expand: true,
                        onPressed: summary.pickedCount > 0
                            ? () => _handleMarkClosed(
                                hostContext,
                                summary.pickedLoans,
                              )
                            : null,
                      );
                    },
                  ),
                  const SizedBox(height: V3Space.sheetTopPadding),
                  Text(
                    'Do this once you’ve paid them off. Cove takes them off your loans.',
                    key: V3CloseEarlyPage.ctaFootnoteKey,
                    textAlign: TextAlign.center,
                    style: V3Text.small.copyWith(
                      fontWeight: FontWeight.w500,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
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
                top: overview.hasRunningLoans ? V3Space.lg : 0.0,
              ),
              child: _V3ClosedLoansSectionHeader(
                key: V3CloseEarlyPage.closedSectionHeaderKey,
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
                  child: _V3ClosedLoanSummaryRow(
                    key: V3CloseEarlyPage.closedLoanRowKey(
                      loan.subscription.id,
                    ),
                    loan: loan,
                    showDivider: index < overview.closedLoans.length - 1,
                    onTap: () => _handleOpenClosedLoan(itemContext, loan),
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
      key: V3CloseEarlyPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: effectiveTopPad,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: _V3CloseEarlyHeader(
          onBack: () => Navigator.of(hostContext).maybePop(),
        ),
      ),
      bodySlivers: bodySlivers,
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(
      builder: (hostContext) =>
          RepaintBoundary(child: _buildScaffold(hostContext)),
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
// 1. HEADER (`486:19440` .. `486:19445`)
// =============================================================================

class _V3CloseEarlyHeader extends StatelessWidget {
  final VoidCallback onBack;

  const _V3CloseEarlyHeader({required this.onBack});

  @override
  Widget build(BuildContext context) => V3PageHeader(
        title: 'Close early',
        onBack: onBack,
        backButtonKey: V3CloseEarlyPage.backButtonKey,
        subtitle: 'Tick what you could pay off. Cove shows what it frees up.',
        subtitleKey: V3CloseEarlyPage.subtitleKey,
        subtitleStyle: V3Text.cardTitle.copyWith(fontWeight: FontWeight.w500),
      );
}

// =============================================================================
// 2. LIVE SUMMARY CARD (`486:19446` .. `486:19461`)
// =============================================================================

class _V3CloseEarlySummaryCard extends StatelessWidget {
  final CloseEarlySummary summary;
  final String currencySymbol;

  const _V3CloseEarlySummaryCard({
    super.key,
    required this.summary,
    required this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final heroColor = summary.pickedCount > 0
        ? V3Colors.goodText
        : V3Colors.midText;

    final overYearCell = _V3CloseEarlyStatCell(
      label: 'OVER THE NEXT YEAR',
      amount: summary.overNextYear,
      currencySymbol: currencySymbol,
      amountKey: V3CloseEarlyPage.overNextYearAmountKey,
      amountColor:
          summary.overNextYear > 0 ? V3Colors.goodText : V3Colors.ink,
    );
    final toCloseNowCell = _V3CloseEarlyStatCell(
      label: 'TO CLOSE THEM NOW',
      amount: summary.toCloseNow,
      currencySymbol: currencySymbol,
      amountKey: V3CloseEarlyPage.toCloseNowAmountKey,
    );

    final statsLayout = textScale > 1.35
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              overYearCell,
              const SizedBox(height: V3Space.gridGap),
              toCloseNowCell,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: overYearCell),
              const SizedBox(width: V3Space.gridGap),
              Expanded(child: toCloseNowCell),
            ],
          );

    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            V3InlineMonoText(
              key: V3CloseEarlyPage.cardHeaderKey,
              text: summary.cardCapsHeader,
              proseStyle: V3Text.tinyCaps.copyWith(
                letterSpacing: 0.88,
                color: V3Colors.graphite,
              ),
              monoStyle: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                letterSpacing: 0.88,
                color: V3Colors.graphite,
              ),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: V3CloseEarlyPage.heroAmountKey,
                  amount: summary.moreInHandPerMonth,
                  symbol: currencySymbol,
                  compact: false,
                  style: V3Text.monoBig,
                  color: heroColor,
                ),
              ),
            ),
            const SizedBox(height: V3Space.xs),
            Text(
              'more in hand every month',
              style: V3Text.secondary.copyWith(color: V3Colors.ink),
            ),
            const SizedBox(height: V3Space.md + V3Space.xxs),
            statsLayout,
            const SizedBox(height: V3Space.cardPadding),
            _V3CloseEarlyInterestRow(
              amount: summary.interestSkipped,
              currencySymbol: currencySymbol,
            ),
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              key: V3CloseEarlyPage.cardFootnoteKey,
              text: summary.interestLine,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `"INTEREST YOU SKIP"` with the amount on the right (change log 77,
/// `692:23509`, `style.css` `.ce-int`): a hairline above, green when there is
/// interest to skip.
class _V3CloseEarlyInterestRow extends StatelessWidget {
  final double amount;
  final String currencySymbol;

  const _V3CloseEarlyInterestRow({
    required this.amount,
    required this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    final formatted = formatCoveCurrency(amount, currencySymbol);
    const label = 'INTEREST YOU SKIP';
    final labelText = Text(
      label,
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
    final figure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: CoveAmount(
        key: V3CloseEarlyPage.interestSkipAmountKey,
        amount: amount,
        symbol: currencySymbol,
        compact: false,
        style: V3Text.monoAmount,
        color: amount > 0 ? V3Colors.goodText : V3Colors.ink,
      ),
    );
    return Semantics(
      container: true,
      label: 'Interest you skip: $formatted',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: V3Size.hairline, color: V3Colors.line),
          const SizedBox(height: V3Space.sm),
          if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35) ...[
            labelText,
            const SizedBox(height: V3Space.xxs),
            Align(alignment: Alignment.centerLeft, child: figure),
          ] else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(child: labelText),
                const SizedBox(width: V3Space.sm),
                Flexible(child: figure),
              ],
            ),
        ],
      ),
    );
  }
}

class _V3CloseEarlyStatCell extends StatelessWidget {
  final String label;
  final double amount;
  final String currencySymbol;
  final Key amountKey;
  final Color amountColor;

  const _V3CloseEarlyStatCell({
    required this.label,
    required this.amount,
    required this.currencySymbol,
    required this.amountKey,
    this.amountColor = V3Colors.ink,
  });

  @override
  Widget build(BuildContext context) {
    final formatted = formatCoveCurrency(
      amount,
      currencySymbol,
      compact: false,
    );
    return Semantics(
      container: true,
      label: '$label: $formatted',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: V3Size.hairline, color: V3Colors.line),
          const SizedBox(height: V3Space.gridGap),
          Text(
            label,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: CoveAmount(
              key: amountKey,
              amount: amount,
              symbol: currencySymbol,
              compact: false,
              style: V3Text.monoAmount,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 3. SORT CHIPS (`486:19462`: `By who / Ends first / Biggest`)
// =============================================================================

class _V3CloseEarlySortChipsRow extends StatelessWidget {
  final LoanSortMode selectedMode;
  final ValueChanged<LoanSortMode> onSelectMode;

  const _V3CloseEarlySortChipsRow({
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
          _V3CloseEarlySortChip(
            key: V3CloseEarlyPage.sortChipKey(mode),
            label: mode.label,
            selected: selectedMode == mode,
            onTap: () => onSelectMode(mode),
          ),
      ],
    );
  }
}

class _V3CloseEarlySortChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _V3CloseEarlySortChip({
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
// 4. GROUP HEADER, COLUMN HEADER & SELECTABLE LOAN ROW (`486:19471` .. `486:19654`)
// =============================================================================

class _V3CloseEarlyPersonGroupHeader extends StatelessWidget {
  final LoanPersonGroup group;
  final bool isFolded;
  final VoidCallback onToggle;

  const _V3CloseEarlyPersonGroupHeader({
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

    final content = textScale > 1.45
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
          Container(height: V3Size.hairline, color: V3Colors.ink),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Align(alignment: Alignment.centerLeft, child: content),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _V3CloseEarlyColumnHeader extends StatelessWidget {
  const _V3CloseEarlyColumnHeader();

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final leftLabel = Text(
      'Loan',
      style: V3Text.small.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.midText,
      ),
    );
    final rightLabel = Text(
      'LEFT TO PAY · A MONTH',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
    );

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.xxs),
        child: textScale > 1.45
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [leftLabel, rightLabel],
              )
            : Row(
                children: [
                  Expanded(child: leftLabel),
                  const SizedBox(width: V3Space.sm),
                  rightLabel,
                ],
              ),
      ),
    );
  }
}

class _V3CloseEarlyLoanRow extends StatelessWidget {
  final LoanSummaryItem loan;
  final bool isPicked;
  final String currencySymbol;
  final bool showDivider;
  final VoidCallback onToggle;

  const _V3CloseEarlyLoanRow({
    super.key,
    required this.loan,
    required this.isPicked,
    required this.currencySymbol,
    required this.showDivider,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final lenderLabel = (loan.lender?.trim().isNotEmpty ?? false)
        ? loan.lender!.trim()
        : loan.loanTypeLabel;
    // Each loan's rate first (change log 77): "15% a year" or "No-cost";
    // a loan with no rate added shows none.
    final rateLabel = formatLoanInterestValue(
      isNoCost: loan.isNoCost || loan.effectiveInterestRate == 0.0,
      interestRate: loan.effectiveInterestRate,
    );
    final subline = [
      ?rateLabel,
      lenderLabel,
      '${loan.leftInstallments} left',
    ].join(' · ');
    final formattedLeft = formatCoveCurrency(
      loan.leftToPay,
      currencySymbol,
      compact: false,
    );
    final formattedEmi = formatCoveCurrency(
      loan.monthlyEmi,
      currencySymbol,
      compact: false,
    );
    final monthlyLine = '$formattedEmi a month';
    final spokenState = isPicked ? 'selected' : 'not selected';
    final spokenLabel =
        '${loan.subscription.name}, $spokenState, $subline, '
        'left to pay $formattedLeft, $monthlyLine';

    final tickCircle = SizedBox(
      key: V3CloseEarlyPage.loanTickKey(loan.subscription.id),
      width: V3Size.fabIcon,
      height: V3Size.fabIcon,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.pill,
          color: isPicked ? V3Colors.ink : Colors.transparent,
          side: isPicked
              ? BorderSide.none
              : const BorderSide(
                  color: V3Colors.midMark,
                  width: V3Size.ringStroke,
                ),
          smoothing: 0.0,
        ),
        child: isPicked
            ? Center(
                child: V3Icons.of(
                  V3IconKey.tick,
                  size: V3Size.chevron,
                  color: V3Colors.paper,
                  excludeFromSemantics: true,
                ),
              )
            : null,
      ),
    );

    final titleStyle = V3Text.rowTitle.copyWith(
      fontWeight: isPicked ? FontWeight.w700 : FontWeight.w600,
      color: V3Colors.ink,
    );
    final leftBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: loan.subscription.name,
          proseStyle: titleStyle,
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: isPicked ? FontWeight.w700 : FontWeight.w400,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: subline,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final stackAmounts = textScale > 1.35;
    final monthlyColor = isPicked ? V3Colors.goodTextOnBg : V3Colors.graphite;
    final monthlyWeight = isPicked ? FontWeight.w600 : FontWeight.w500;

    final rightAmounts = Column(
      crossAxisAlignment: stackAmounts
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        CoveAmount(
          amount: loan.leftToPay,
          symbol: currencySymbol,
          compact: false,
          style: V3Text.monoAmount,
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          key: V3CloseEarlyPage.loanMonthlyLabelKey(loan.subscription.id),
          text: monthlyLine,
          textAlign: stackAmounts ? TextAlign.left : TextAlign.right,
          proseStyle: V3Text.small.copyWith(
            fontWeight: monthlyWeight,
            color: monthlyColor,
          ),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: monthlyColor,
          ),
        ),
      ],
    );

    final bodyAndTrailing = stackAmounts
        ? CoveReflowRow(
            allowStack: true,
            forceStack: textScale >= 1.75,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            maxInlineTrailingFraction: 0.48,
            minInlineBodyWidth: 132.0,
            body: leftBody,
            trailing: rightAmounts,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: leftBody),
              const SizedBox(width: V3Space.gridGap),
              rightAmounts,
            ],
          );

    final hitShape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      checked: isPicked,
      enabled: true,
      onTap: onToggle,
      label: spokenLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: hitShape,
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: V3Space.cardPadding,
                  ),
                  child: Row(
                    crossAxisAlignment: stackAmounts
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(
                          top: stackAmounts ? V3Space.xxs : 0.0,
                        ),
                        child: tickCircle,
                      ),
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(child: bodyAndTrailing),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (showDivider)
            Container(height: V3Size.hairline, color: V3Colors.line),
        ],
      ),
    );
  }
}

// =============================================================================
// 5. CLOSED LOANS SECTION (`V3.4g` item 6 & `V3.4j` item 2)
// =============================================================================

class _V3ClosedLoansSectionHeader extends StatelessWidget {
  final int count;
  final bool isFolded;
  final VoidCallback onToggle;

  const _V3ClosedLoansSectionHeader({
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
          Container(height: V3Size.hairline, color: V3Colors.ink),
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

class _V3ClosedLoanSummaryRow extends StatelessWidget {
  final LoanSummaryItem loan;
  final bool showDivider;
  final VoidCallback onTap;

  const _V3ClosedLoanSummaryRow({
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
            Container(height: V3Size.hairline, color: V3Colors.line),
        ],
      ),
    );
  }
}
