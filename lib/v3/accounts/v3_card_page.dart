import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../loans/v3_loan_page.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_spend_detail_page.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_data.dart';
import 'account_maths.dart';
import 'account_page_helpers.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';
import 'v3_account_pickers.dart';
import 'v3_account_sheets.dart';
import 'v3_statement_check_sheet.dart';

/// Builder signature for the Statement Check card slot on [V3CardPage]
/// (`486:34087`; hidden slot in `V3.5e`, wired in `V3.5f`).
typedef V3CardStatementCheckSlotBuilder = Widget Function(
  BuildContext context,
  V3CardCycleDetails details,
);

/// Cove v3 Credit Card detail page (`V3.5e` item 2; Figma `486:34073`
/// `Cove · More · Card · HDFC Regalia` and `03-prototype/src/wave2.js`
/// `SCREENS.card`):
///
/// - **Header (`486:34074`..`486:34081`)**: `<` back button (`48×48dp` target),
///   white `"Edit"` pill (opens `V3.5b` [openEditAccount]; omitted when stopped),
///   card nickname ([V3Text.pageTitle]), and `"Your card · statement on the 12th"`
///   (or `"Ancy’s card · statement on the 12th"` / `"Your card · Stopped"`).
/// - **Next statement block (`486:34082`..`486:34086`)**: `"NEXT STATEMENT"` and
///   `"PAY BY 2 DEC"`, big mono date (`"12 Nov"`), and `"In 22 days."`.
/// - **Statement Check slot (`486:34087`)**: hidden slot (`SizedBox.shrink` by
///   default in `V3.5e`) with optional [statementCheckSlotBuilder] stub hook for
///   `V3.5f`.
/// - **`"On it so far"` (`486:34093`..`486:34125`)**: cycle total in mono on the
///   section header, followed by a lazy [SliverList.builder] rendering linked
///   card EMIs (`"Fridge EMI"`, `"EMI · 6 left"`) and linked spends newest-first
///   (`"Toit"`, `"Eating out · 20 Oct · You"`). Tapping a spend opens
///   [V3SpendDetailPage]; tapping a card EMI opens [V3LoanPage].
/// - **Footer (`486:34126`)**: `"Card EMIs are paid with the card bill. Pay the
///   bill, then tick it."`
/// - **Stopped state (`V3.5e` item 6)**: read-only page (no `"Edit"`, no totals,
///   non-tappable rows) except `"Start tracking again"`.
class V3CardPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_card_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_card_back_button');
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_card_edit_button');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_card_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_card_subtitle');
  static const ValueKey<String> nextStatementSectionKey =
      ValueKey<String>('v3_card_next_statement_section');
  static const ValueKey<String> payByCapsKey =
      ValueKey<String>('v3_card_pay_by_caps');
  static const ValueKey<String> nextStatementDateKey =
      ValueKey<String>('v3_card_next_statement_date');
  static const ValueKey<String> nextStatementCountdownKey =
      ValueKey<String>('v3_card_next_statement_countdown');
  static const ValueKey<String> statementCheckSlotKey =
      ValueKey<String>('v3_card_statement_check_slot');
  static const ValueKey<String> stoppedCardKey =
      ValueKey<String>('v3_card_stopped_card');
  static const ValueKey<String> startTrackingAgainButtonKey =
      ValueKey<String>('v3_card_start_tracking_again');
  static const ValueKey<String> onItSoFarSectionKey =
      ValueKey<String>('v3_card_on_it_so_far_section');
  static const ValueKey<String> cycleTotalKey =
      ValueKey<String>('v3_card_cycle_total');
  static const ValueKey<String> emptyCycleKey =
      ValueKey<String>('v3_card_empty_cycle');
  static const ValueKey<String> footerKey = ValueKey<String>('v3_card_footer');

  static ValueKey<String> emiRowKey(String subscriptionId) =>
      ValueKey<String>('v3_card_emi_row_$subscriptionId');

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_card_spend_row_$expenseId');

  static const String routeName = '/v3/accounts/card';

  final String accountId;
  final LocalAccount? fallbackAccount;
  final ScrollController? scrollController;
  final bool hasBottomNav;
  final V3CardStatementCheckSlotBuilder? statementCheckSlotBuilder;
  final ValueChanged<LocalAccount>? onOpenEditCard;
  final ValueChanged<String>? onOpenSpendDetail;
  final ValueChanged<String>? onOpenLoanDetail;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final V3ToastHostState? parentToastHost;

  const V3CardPage({
    super.key,
    required this.accountId,
    this.fallbackAccount,
    this.scrollController,
    this.hasBottomNav = true,
    this.statementCheckSlotBuilder,
    this.onOpenEditCard,
    this.onOpenSpendDetail,
    this.onOpenLoanDetail,
    this.onSelectNavPlace,
    this.parentToastHost,
  });

  /// Pushes [V3CardPage] via [CupertinoPageRoute] so `<` back, Android/system
  /// Back, horizontal edge swipe-back, and [V3Nav] tab transitions all work.
  static Future<void> push(
    BuildContext context, {
    required String accountId,
    LocalAccount? fallbackAccount,
    String? routeName,
    bool hasBottomNav = true,
    V3CardStatementCheckSlotBuilder? statementCheckSlotBuilder,
    ValueChanged<LocalAccount>? onOpenEditCard,
    ValueChanged<String>? onOpenSpendDetail,
    ValueChanged<String>? onOpenLoanDetail,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final callerToastHost = V3ToastHost.maybeOf(context);
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: RouteSettings(name: routeName ?? V3CardPage.routeName),
        builder: (_) => V3CardPage(
          accountId: accountId,
          fallbackAccount: fallbackAccount,
          hasBottomNav: hasBottomNav,
          statementCheckSlotBuilder: statementCheckSlotBuilder,
          onOpenEditCard: onOpenEditCard,
          onOpenSpendDetail: onOpenSpendDetail,
          onOpenLoanDetail: onOpenLoanDetail,
          onSelectNavPlace: onSelectNavPlace,
          parentToastHost: callerToastHost,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3CardPage> createState() => _V3CardPageState();
}

class _V3CardPageState extends ConsumerState<V3CardPage> {
  static const double _kTopBarHitOverhang =
      (V3Size.minTapTarget - V3Size.iconPlate) / 2;

  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  bool _deletedInSession = false;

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
    if (place == V3NavPlace.more) {
      final controller = _effectiveScrollController;
      if (controller.hasClients && controller.offset > 0.0) {
        _scrollToTop(context);
        return;
      }
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      if (widget.onSelectNavPlace != null) {
        widget.onSelectNavPlace!(place);
      } else {
        AppShell.maybeNavigateTo(context, 'more');
      }
      return;
    }

    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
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
    await V3AddFlow.show(context, anchor: now);
  }

  Future<void> _handleEditTap(BuildContext context, LocalAccount card) async {
    if (widget.onOpenEditCard != null) {
      widget.onOpenEditCard!(card);
      return;
    }
    final host = widget.parentToastHost ??
        V3ToastHost.maybeOf(context) ??
        _localToastHostKey.currentState;
    final changed = await openEditAccount(
      context,
      card.id,
      toastHost: host,
    );
    if (!mounted || !changed) return;

    final stillPresent = ref.read(v3RawAccountByIdProvider(card.id));
    if (stillPresent == null) {
      setState(() => _deletedInSession = true);
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      }
    }
  }

  Future<void> _handleResumeTracking(
    BuildContext context,
    LocalAccount card,
  ) async {
    final now = ref.read(homeClockNowProvider);
    final result = await ref
        .read(accountsControllerProvider)
        .resumeTrackingAccount(id: card.id, nowOverride: now);
    if (!context.mounted) return;
    final host = V3ToastHost.maybeOf(context) ??
        _localToastHostKey.currentState ??
        widget.parentToastHost;
    showV3AccountToast(
      context: context,
      toastHost: host,
      message: formatAccountResumedToastMessage(card),
      onUndo: () => unawaited(result.undo()),
    );
  }

  Future<void> _handleTapEmi(
    BuildContext context,
    CardCycleEmiItem emi,
  ) async {
    if (widget.onOpenLoanDetail != null) {
      widget.onOpenLoanDetail!(emi.subscription.id);
      return;
    }
    await V3LoanPage.push(
      context,
      subscriptionId: emi.subscription.id,
      fallbackSubscription: emi.subscription,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _handleTapSpend(
    BuildContext context,
    CardCycleSpendItem spend,
  ) async {
    if (widget.onOpenSpendDetail != null) {
      widget.onOpenSpendDetail!(spend.expense.id);
      return;
    }
    await V3SpendDetailPage.push(
      context,
      expenseId: spend.expense.id,
      fallbackExpense: spend.expense,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Widget _buildScaffold(BuildContext hostContext) {
    final rawCard = ref.watch(v3RawAccountByIdProvider(widget.accountId));
    final cycleDetails = ref.watch(v3CardCycleProvider(widget.accountId));
    final now = ref.watch(homeClockNowProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);
    final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

    final headerPartner = header.partner?.name.trim() ?? '';
    final profilePartner = partnerProfile.displayName.trim();
    final partnerName = headerPartner.isNotEmpty
        ? headerPartner
        : (profilePartner.isNotEmpty ? profilePartner : 'Ancy');

    LocalAccount? card = cycleDetails?.card ?? rawCard;
    if (card != null) {
      _deletedInSession = false;
    } else if (!_deletedInSession) {
      card = widget.fallbackAccount;
    }

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final topPad = math.max(
      V3Space.headerTop - _kTopBarHitOverhang - V3Space.xs,
      topInset + V3Space.md,
    );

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
                  selected: V3NavPlace.more,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              ),
            ),
          )
        : null;

    if (card == null || card.kind != AccountKind.card.wireValue) {
      return V3Scaffold(
        key: V3CardPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3CardBackButton(
              onTap: () => Navigator.of(hostContext).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                'Deleted',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
        body: Text(
          'This card is gone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final isStopped = card.closedAt != null;
    final isPartnerOwned = isPartnerOwnedAccount(
      account: card,
      currentUserId: currentUserId,
      partnerUserId: partnerProfile.userId,
      homeCreatorId: homeCreatorId,
    );

    final resolvedSchedule = cycleDetails?.schedule ??
        computeCardNextStatement(
          statementDay: (card.statementDay ?? 1).clamp(0, 31),
          dueDay: card.dueDay,
          today: now,
        );
    final resolvedCycle = cycleDetails?.currentCycle ??
        CardCycleSummary(
          accountId: card.id,
          cycle: resolvedSchedule.currentCycle,
          spends: const <CardCycleSpendItem>[],
          emis: const <CardCycleEmiItem>[],
          spendTotalPaise: 0,
          emiTotalPaise: 0,
          totalPaise: 0,
        );
    final resolvedDetails = cycleDetails ??
        V3CardCycleDetails(
          card: card,
          schedule: resolvedSchedule,
          currentCycle: resolvedCycle,
          statementInStatus: CardStatementInStatus.notApplicable,
          lastPassedCycle: resolvedCycle,
          checks: const <LocalStatementCheck>[],
        );

    final cardTitle = card.nickname.trim().isNotEmpty
        ? card.nickname.trim()
        : formatAccountDisplayLabel(
            nickname: card.nickname,
            last4: card.last4,
          );
    final cardSubtitle = V3AccountPageHelpers.formatCardPageSubtitle(
      card: card,
      isPartnerOwned: isPartnerOwned,
      partnerName: partnerName,
    );

    final emis = resolvedCycle.emis;
    final spends = resolvedCycle.spends;
    final totalRows = emis.length + spends.length;

    final checkedLine = isStopped
        ? null
        : V3AccountPageHelpers.resolveCardStatementCheckedLine(resolvedDetails);

    Widget? statementSlotWidget;
    var statementSlotTopPadding = V3Space.pageMargin;
    if (!isStopped) {
      if (resolvedDetails.isStatementIn) {
        statementSlotWidget = widget.statementCheckSlotBuilder != null
            ? widget.statementCheckSlotBuilder!(hostContext, resolvedDetails)
            : V3StatementCheckCard(details: resolvedDetails);
      } else if (checkedLine != null) {
        statementSlotTopPadding = V3Space.cardPadding;
        statementSlotWidget = V3StatementCheckedLine(text: checkedLine);
      }
    }

    return V3Scaffold.slivers(
      key: V3CardPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: _V3CardHeader(
          title: cardTitle,
          subtitle: cardSubtitle,
          isStopped: isStopped,
          onBack: () => Navigator.of(hostContext).maybePop(),
          onEdit: () => _handleEditTap(hostContext, card!),
        ),
      ),
      bodySlivers: [
        // 1. Next statement block OR stopped read-only banner (`486:34082`..`486:34086` / item 6)
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: isStopped
                ? _V3StoppedCardBanner(
                    displayLabel: formatAccountDisplayLabel(
                      nickname: card.nickname,
                      last4: card.last4,
                    ),
                    onResume: () => _handleResumeTracking(hostContext, card!),
                  )
                : _V3CardNextStatementBlock(schedule: resolvedSchedule),
          ),
        ),

        // 2. Statement Check card (`486:34087`) OR small `"Checked"` line (`V3.5f` items 1 & 3)
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: V3CardPage.statementCheckSlotKey,
            child: statementSlotWidget == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: EdgeInsets.only(top: statementSlotTopPadding),
                    child: Semantics(
                      sortKey: const OrdinalSortKey(3.0),
                      container: true,
                      explicitChildNodes: true,
                      child: statementSlotWidget,
                    ),
                  ),
          ),
        ),

        const SliverToBoxAdapter(
          child: SizedBox(height: V3Space.lg + V3Space.xxs),
        ),

        // 3. "On it so far" section header (`486:34093`..`486:34096`)
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(4.0),
            container: true,
            explicitChildNodes: true,
            child: V3Section(
              key: V3CardPage.onItSoFarSectionKey,
              label: 'On it so far',
              trailing: isStopped
                  ? null
                  : CoveAmount(
                      key: V3CardPage.cycleTotalKey,
                      amount: resolvedCycle.total,
                      compact: false,
                      style: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                      color: V3Colors.graphite,
                    ),
            ),
          ),
        ),

        // 4. Lazy sliver list of card EMIs + spends (`486:34097`..`486:34125` & item 7)
        if (totalRows == 0)
          SliverToBoxAdapter(
            child: Padding(
              key: V3CardPage.emptyCycleKey,
              padding: const EdgeInsets.symmetric(vertical: V3Space.md),
              child: Text(
                'Nothing yet',
                style: V3Text.secondary.copyWith(
                  color: isStopped ? V3Colors.midText : V3Colors.graphite,
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: totalRows,
            itemBuilder: (itemContext, index) {
              final isLast = index == totalRows - 1;
              if (index < emis.length) {
                final emi = emis[index];
                final titleColor =
                    isStopped ? V3Colors.midText : V3Colors.ink;
                final subColor =
                    isStopped ? V3Colors.midText : V3Colors.graphite;
                return V3Row(
                  key: V3CardPage.emiRowKey(emi.subscription.id),
                  title: emi.subscription.name,
                  titleWidget: V3InlineMonoText(
                    text: emi.subscription.name,
                    proseStyle: V3Text.rowTitle.copyWith(color: titleColor),
                    monoStyle: V3Text.monoAmount.copyWith(
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  subLine: emi.subtitleLabel,
                  subLineWidget: V3InlineMonoText(
                    text: emi.subtitleLabel,
                    proseStyle: V3Text.secondary.copyWith(color: subColor),
                    monoStyle: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w400,
                      color: subColor,
                    ),
                  ),
                  trailing: CoveAmount(
                    amount: emi.amount,
                    compact: false,
                    style: V3Text.monoAmount,
                    color: titleColor,
                  ),
                  showSeparator: !isLast,
                  onTap: isStopped
                      ? null
                      : () => _handleTapEmi(itemContext, emi),
                );
              }

              final spend = spends[index - emis.length];
              final payerLabel = V3AccountPageHelpers.resolveSpendPayerLabel(
                paidByUserId: spend.expense.paidBy,
                partnerName: partnerName,
                currentUserId: header.currentUserId ?? currentUserId,
                partnerUserId: header.partnerUserId ?? partnerProfile.userId,
                homeCreatorId: homeCreatorId,
              );
              final rawTitle = spend.expense.title.trim();
              final displayTitle =
                  rawTitle.isNotEmpty ? rawTitle : spend.cleanCategory;
              final subtitle = V3AccountPageHelpers.formatCardSpendRowSubtitle(
                item: spend,
                payerLabel: payerLabel,
              );
              final titleColor = isStopped ? V3Colors.midText : V3Colors.ink;
              final subColor = isStopped ? V3Colors.midText : V3Colors.graphite;

              return V3Row(
                key: V3CardPage.spendRowKey(spend.expense.id),
                title: displayTitle,
                titleWidget: V3InlineMonoText(
                  text: displayTitle,
                  proseStyle: V3Text.rowTitle.copyWith(color: titleColor),
                  monoStyle: V3Text.monoAmount.copyWith(
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                subLine: subtitle,
                subLineWidget: V3InlineMonoText(
                  text: subtitle,
                  proseStyle: V3Text.secondary.copyWith(color: subColor),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: subColor,
                  ),
                ),
                trailing: CoveAmount(
                  amount: spend.amount,
                  compact: false,
                  style: V3Text.monoAmount,
                  color: titleColor,
                ),
                showSeparator: !isLast,
                onTap: isStopped
                    ? null
                    : () => _handleTapSpend(itemContext, spend),
              );
            },
          ),

        // 5. Footer (`486:34126`)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.cardPadding),
            child: Semantics(
              sortKey: const OrdinalSortKey(6.0),
              child: Text(
                'Card EMIs are paid with the card bill. Pay the bill, then tick it.',
                key: V3CardPage.footerKey,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            ),
          ),
        ),
      ],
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

class _V3CardHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isStopped;
  final VoidCallback onBack;
  final VoidCallback onEdit;

  const _V3CardHeader({
    required this.title,
    required this.subtitle,
    required this.isStopped,
    required this.onBack,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _V3CardBackButton(onTap: onBack),
            if (!isStopped) _V3CardEditPillButton(onTap: onEdit),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3CardPage.titleKey,
            text: title,
            proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoWidget.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        V3InlineMonoText(
          key: V3CardPage.subtitleKey,
          text: subtitle,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
  }
}

class _V3CardBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3CardBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3CardPage.backButtonKey,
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
                height: V3Size.iconPlate,
                child: Center(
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

class _V3CardEditPillButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3CardEditPillButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3CardPage.editButtonKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Edit card',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          widthFactor: 1.0,
          child: Material(
            color: V3Colors.paper,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.monthPillHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.md,
                    vertical: V3Space.navPadding,
                  ),
                  child: Center(
                    widthFactor: 1.0,
                    heightFactor: 1.0,
                    child: Text(
                      'Edit',
                      style: V3Text.pill.copyWith(color: V3Colors.ink),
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

class _V3CardNextStatementBlock extends StatelessWidget {
  final CardNextStatementSchedule schedule;

  const _V3CardNextStatementBlock({required this.schedule});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final leftCaps = Text(
      'NEXT STATEMENT',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
    final rightCaps = V3InlineMonoText(
      key: V3CardPage.payByCapsKey,
      text: schedule.payByLabel.toUpperCase(),
      proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final Widget capsRow = textScale > 1.35
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [leftCaps, rightCaps],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: leftCaps),
              const SizedBox(width: V3Space.sm),
              rightCaps,
            ],
          );

    return Column(
      key: V3CardPage.nextStatementSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        capsRow,
        const SizedBox(height: V3Space.xxs),
        Text(
          schedule.nextStatementShortLabel,
          key: V3CardPage.nextStatementDateKey,
          style: V3Text.monoHero.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          key: V3CardPage.nextStatementCountdownKey,
          text: schedule.countdownLabel,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
  }
}

class _V3StoppedCardBanner extends StatelessWidget {
  final String displayLabel;
  final VoidCallback onResume;

  const _V3StoppedCardBanner({
    required this.displayLabel,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      key: V3CardPage.stoppedCardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'STOPPED',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            text:
                'Cove stopped tracking $displayLabel. Past spends and EMIs stay as they were.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.secondary(
            key: V3CardPage.startTrackingAgainButtonKey,
            label: 'Start tracking again',
            size: V3ButtonSize.small,
            outlined: true,
            onPressed: onResume,
          ),
        ],
      ),
    );
  }
}
