import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../add/v3_add.dart';
import '../bills/v3_bill_sheets.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../income/income_data.dart';
import '../loans/v3_loan_page.dart';
import '../savings/v3_goal_page.dart';
import '../savings/v3_savings_page.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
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

/// Cove v3 Bank Account detail page (`V3.5e` item 3; Figma `486:34200`
/// `Cove · More · Bank ••7781` and `03-prototype/src/wave2.js` `SCREENS.bank`):
///
/// - **Header (`486:34201`..`486:34208`)**: `<` back button (`48×48dp` target),
///   white `"Edit"` pill (opens `V3.5b` [openEditAccount]; omitted when stopped),
///   account label (`"Bank ··7781"`), and optional income subtitle
///   (`"Yours · salary lands here on the 1st"` — rendered **only** when an
///   active income goes into this account, or `"Yours · Stopped"` when stopped).
/// - **`"KEEP IN HERE"` + Day-Dot Calendar (`486:34209`..`486:34268`)**:
///   `"KEEP IN HERE"` and `"BY 1 NOV"`, full Indian-grouped hero amount
///   ([CoveAmount]), `"for 19 auto-debits in November"`, Monday-first
///   `M T W T F S S` day-dot calendar (`26dp` black filled circle with white
///   date for dark days where money leaves, `6dp` grey dot otherwise), and
///   `"Dark days: money leaves this account."`.
/// - **`"Auto-debits"` (`486:34269`..`486:34404`)**: total in mono on the
///   section header, followed by a lazy [SliverList.builder] with day + month on
///   the left, commitment name, `"Bill"` / `"Subscription"` / lender, and full
///   mono amount on the right. Auto-debit SIPs are listed too, titled by their
///   goal with `"SIP"` under it (`V3.6i` item 6); tapping one opens its goal,
///   or Savings when it has no goal.
/// - **Footer (`486:34405`)**: `"Cove can’t see the balance. It reminds you to
///   top up on the 28th."` using the account's own `topUpDay`.
/// - **Stopped state (`V3.5e` item 6)**: read-only page (no `"Edit"`, no totals,
///   non-tappable rows) except `"Start tracking again"`.
class V3BankAccountPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_bank_account_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_bank_back_button');
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_bank_edit_button');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_bank_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_bank_subtitle');
  static const ValueKey<String> keepInHereSectionKey =
      ValueKey<String>('v3_bank_keep_in_here_section');
  static const ValueKey<String> byDateCapsKey =
      ValueKey<String>('v3_bank_by_date_caps');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_bank_hero_amount');
  static const ValueKey<String> heroSublineKey =
      ValueKey<String>('v3_bank_hero_subline');
  static const ValueKey<String> calendarKey =
      ValueKey<String>('v3_bank_day_dot_calendar');
  static const ValueKey<String> calendarCaptionKey =
      ValueKey<String>('v3_bank_calendar_caption');
  static const ValueKey<String> stoppedCardKey =
      ValueKey<String>('v3_bank_stopped_card');
  static const ValueKey<String> startTrackingAgainButtonKey =
      ValueKey<String>('v3_bank_start_tracking_again');
  static const ValueKey<String> autoDebitsSectionKey =
      ValueKey<String>('v3_bank_auto_debits_section');
  static const ValueKey<String> autoDebitsTotalKey =
      ValueKey<String>('v3_bank_auto_debits_total');
  static const ValueKey<String> emptyAutoDebitsKey =
      ValueKey<String>('v3_bank_empty_auto_debits');
  static const ValueKey<String> footerKey = ValueKey<String>('v3_bank_footer');

  static ValueKey<String> calendarDayKey(int day) =>
      ValueKey<String>('v3_bank_cal_day_$day');

  static ValueKey<String> autoDebitRowKey(String subscriptionId) =>
      ValueKey<String>('v3_bank_auto_debit_row_$subscriptionId');

  static const String routeName = '/v3/accounts/bank';

  final String accountId;
  final LocalAccount? fallbackAccount;
  final ScrollController? scrollController;
  final bool hasBottomNav;
  final ValueChanged<LocalAccount>? onOpenEditBank;
  final ValueChanged<BankAutoDebitItem>? onOpenAutoDebit;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final V3ToastHostState? parentToastHost;

  const V3BankAccountPage({
    super.key,
    required this.accountId,
    this.fallbackAccount,
    this.scrollController,
    this.hasBottomNav = true,
    this.onOpenEditBank,
    this.onOpenAutoDebit,
    this.onSelectNavPlace,
    this.parentToastHost,
  });

  /// Pushes [V3BankAccountPage] via [CupertinoPageRoute] so `<` back,
  /// Android/system Back, horizontal edge swipe-back, and [V3Nav] tab
  /// transitions all work.
  static Future<void> push(
    BuildContext context, {
    required String accountId,
    LocalAccount? fallbackAccount,
    String? routeName,
    bool hasBottomNav = true,
    ValueChanged<LocalAccount>? onOpenEditBank,
    ValueChanged<BankAutoDebitItem>? onOpenAutoDebit,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final callerToastHost = V3ToastHost.maybeOf(context);
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: RouteSettings(
          name: routeName ?? V3BankAccountPage.routeName,
        ),
        builder: (_) => V3BankAccountPage(
          accountId: accountId,
          fallbackAccount: fallbackAccount,
          hasBottomNav: hasBottomNav,
          onOpenEditBank: onOpenEditBank,
          onOpenAutoDebit: onOpenAutoDebit,
          onSelectNavPlace: onSelectNavPlace,
          parentToastHost: callerToastHost,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3BankAccountPage> createState() => _V3BankAccountPageState();
}

class _V3BankAccountPageState extends ConsumerState<V3BankAccountPage> {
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

  Future<void> _handleEditTap(
    BuildContext context,
    LocalAccount account,
  ) async {
    if (widget.onOpenEditBank != null) {
      widget.onOpenEditBank!(account);
      return;
    }
    final host = widget.parentToastHost ??
        V3ToastHost.maybeOf(context) ??
        _localToastHostKey.currentState;
    final changed = await openEditAccount(
      context,
      account.id,
      toastHost: host,
    );
    if (!mounted || !changed) return;

    final stillPresent = ref.read(v3RawAccountByIdProvider(account.id));
    if (stillPresent == null) {
      setState(() => _deletedInSession = true);
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      }
    }
  }

  Future<void> _handleResumeTracking(
    BuildContext context,
    LocalAccount account,
  ) async {
    final now = ref.read(homeClockNowProvider);
    final result = await ref
        .read(accountsControllerProvider)
        .resumeTrackingAccount(id: account.id, nowOverride: now);
    if (!context.mounted) return;
    final host = V3ToastHost.maybeOf(context) ??
        _localToastHostKey.currentState ??
        widget.parentToastHost;
    showV3AccountToast(
      context: context,
      toastHost: host,
      message: formatAccountResumedToastMessage(account),
      onUndo: () => unawaited(result.undo()),
    );
  }

  Future<void> _handleTapAutoDebit(
    BuildContext context,
    BankAutoDebitItem item,
  ) async {
    if (widget.onOpenAutoDebit != null) {
      widget.onOpenAutoDebit!(item);
      return;
    }
    if (item.isSip) {
      final goalId = item.goalRef;
      if (goalId != null) {
        await V3GoalPage.push(
          context,
          goalId: goalId,
          hasBottomNav: widget.hasBottomNav,
          onSelectNavPlace: widget.onSelectNavPlace,
        );
      } else {
        await V3SavingsPage.push(
          context,
          hasBottomNav: widget.hasBottomNav,
          onSelectNavPlace: widget.onSelectNavPlace,
        );
      }
      return;
    }
    if (item.kind == CommitmentKind.loan) {
      await V3LoanPage.push(
        context,
        subscriptionId: item.subscription.id,
        fallbackSubscription: item.subscription,
        hasBottomNav: widget.hasBottomNav,
        onSelectNavPlace: widget.onSelectNavPlace,
      );
      return;
    }
    final host = V3ToastHost.maybeOf(context) ??
        _localToastHostKey.currentState ??
        widget.parentToastHost;
    await openEditBill(
      context,
      item.subscription.id,
      toastHost: host,
    );
  }

  Widget _buildScaffold(BuildContext hostContext) {
    final rawAccount = ref.watch(v3RawAccountByIdProvider(widget.accountId));
    final summaryFromProvider =
        ref.watch(v3BankAutoDebitsProvider(widget.accountId));
    final rawIncomes =
        ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
    final pendingIncomeDeletes =
        ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.income));
    final activeIncomes = pendingIncomeDeletes.isEmpty
        ? rawIncomes
        : rawIncomes
            .where((i) => !pendingIncomeDeletes.contains(i.id))
            .toList(growable: false);
    final now = ref.watch(homeClockNowProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);
    final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final partnerName = partnerProfile.displayName.trim().isNotEmpty
        ? partnerProfile.displayName.trim()
        : 'Partner';

    LocalAccount? account = rawAccount;
    if (account != null) {
      _deletedInSession = false;
    } else if (!_deletedInSession) {
      account = widget.fallbackAccount;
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

    if (account == null || account.kind != AccountKind.bank.wireValue) {
      return V3Scaffold(
        key: V3BankAccountPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3BankBackButton(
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
          'This account is gone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final isStopped = account.closedAt != null;
    final displayLabel = formatAccountDisplayLabel(
      nickname: account.nickname,
      last4: account.last4,
    );

    final fallbackMonth = formatAccountMonthKey(now);
    final resolvedSummary = summaryFromProvider ??
        computeBankAutoDebitsForMonth(
          account: account,
          month: fallbackMonth,
          subscriptions: const <LocalSubscription>[],
          today: now,
        );

    final partnerOwned = isPartnerOwnedAccount(
      account: account,
      currentUserId: currentUserId,
      partnerUserId: partnerProfile.userId,
      homeCreatorId: homeCreatorId,
    );
    final resolvedEntry = V3AccountListEntry(
      account: account,
      kind: AccountKind.bank,
      displayLabel: displayLabel,
      isPartnerOwned: partnerOwned,
      ownerBadgeLabel: partnerOwned ? "$partnerName's" : 'You',
      linkCounts: AccountLinkCounts.zero,
      bankPlanningMonth: resolvedSummary.month,
      bankAutoDebits: resolvedSummary,
    );

    final subtitle = V3AccountPageHelpers.formatBankPageIncomeSubtitle(
      entry: resolvedEntry,
      allActiveIncomes: activeIncomes,
    );
    final autoDebits = resolvedSummary.autoDebits;

    return V3Scaffold.slivers(
      key: V3BankAccountPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.pageMargin + V3Space.xxs,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: _V3BankHeader(
          title: displayLabel,
          subtitle: subtitle,
          isStopped: isStopped,
          onBack: () => Navigator.of(hostContext).maybePop(),
          onEdit: () => _handleEditTap(hostContext, account!),
        ),
      ),
      bodySlivers: [
        // 1. "KEEP IN HERE" + Day-dot calendar OR Stopped banner (`486:34209`..`486:34268` / item 6)
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: isStopped
                ? _V3StoppedBankBanner(
                    displayLabel: displayLabel,
                    onResume: () =>
                        _handleResumeTracking(hostContext, account!),
                  )
                : _V3BankKeepInHereAndCalendar(summary: resolvedSummary),
          ),
        ),

        const SliverToBoxAdapter(
          child: SizedBox(height: V3Space.lg + V3Space.xxs),
        ),

        // 2. "Auto-debits" section header (`486:34269`..`486:34272`)
        SliverToBoxAdapter(
          child: Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: V3Section(
              key: V3BankAccountPage.autoDebitsSectionKey,
              label: 'Auto-debits',
              trailing: isStopped
                  ? null
                  : CoveAmount(
                      key: V3BankAccountPage.autoDebitsTotalKey,
                      amount: resolvedSummary.keepInHere,
                      compact: false,
                      style: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                      color: V3Colors.graphite,
                    ),
            ),
          ),
        ),

        // 3. Lazy sliver list of auto-debits (`486:34273`..`486:34404` & item 7)
        if (autoDebits.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              key: V3BankAccountPage.emptyAutoDebitsKey,
              padding: const EdgeInsets.symmetric(vertical: V3Space.md),
              child: Text(
                'No auto-debits in ${resolvedSummary.monthName}.',
                style: V3Text.secondary.copyWith(
                  color: isStopped ? V3Colors.midText : V3Colors.graphite,
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: autoDebits.length,
            itemBuilder: (itemContext, index) {
              final item = autoDebits[index];
              return _V3BankAutoDebitRow(
                key: V3BankAccountPage.autoDebitRowKey(item.subscription.id),
                item: item,
                isStopped: isStopped,
                showSeparator: index < autoDebits.length - 1,
                onTap: isStopped
                    ? null
                    : () => _handleTapAutoDebit(itemContext, item),
              );
            },
          ),

        // 4. Footer (`486:34405`)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.cardPadding),
            child: Semantics(
              sortKey: const OrdinalSortKey(5.0),
              child: V3InlineMonoText(
                key: V3BankAccountPage.footerKey,
                text: V3AccountPageHelpers.formatBankFooterLine(
                  account.topUpDay,
                ),
                proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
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

class _V3BankHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool isStopped;
  final VoidCallback onBack;
  final VoidCallback onEdit;

  const _V3BankHeader({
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
            _V3BankBackButton(onTap: onBack),
            if (!isStopped) _V3BankEditPillButton(onTap: onEdit),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3BankAccountPage.titleKey,
            text: title,
            proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoWidget.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3BankAccountPage.subtitleKey,
            text: subtitle!,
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

class _V3BankBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3BankBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3BankAccountPage.backButtonKey,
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

class _V3BankEditPillButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3BankEditPillButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3BankAccountPage.editButtonKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Edit account',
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

class _V3BankKeepInHereAndCalendar extends StatelessWidget {
  final BankMonthAutoDebitsSummary summary;

  const _V3BankKeepInHereAndCalendar({required this.summary});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final byLabel =
        (summary.byFirstAutoDebitLabel ?? 'For ${summary.monthName}')
            .toUpperCase();

    final leftCaps = Text(
      'KEEP IN HERE',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
    final rightCaps = V3InlineMonoText(
      key: V3BankAccountPage.byDateCapsKey,
      text: byLabel,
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
      key: V3BankAccountPage.keepInHereSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        capsRow,
        const SizedBox(height: V3Space.xs),
        CoveAmount(
          key: V3BankAccountPage.heroAmountKey,
          amount: summary.keepInHere,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.navPadding),
        V3InlineMonoText(
          key: V3BankAccountPage.heroSublineKey,
          text: V3AccountPageHelpers.formatBankKeepInHereSubline(summary),
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.pickerGap),
        RepaintBoundary(
          child: _V3BankDayDotCalendar(
            key: V3BankAccountPage.calendarKey,
            summary: summary,
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Dark days: money leaves this account.',
          key: V3BankAccountPage.calendarCaptionKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

/// Monday-first (`M T W T F S S`) day-dot calendar (`486:34214`..`486:34267`):
/// - `26dp` ([V3Radius.navIndicator]) solid [V3Colors.ink] circle with white
///   date number for dark days (`day.isDarkDay == true`).
/// - `6dp` ([V3Space.navPadding]) solid [V3Colors.ghost] dot for non-dark days.
class _V3BankDayDotCalendar extends StatelessWidget {
  static const List<String> _kWeekdayInitials = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  final BankMonthAutoDebitsSummary summary;

  const _V3BankDayDotCalendar({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final cal = summary.calendar;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final darkDiameter = math.max(
      V3Radius.navIndicator,
      (V3Text.monoSmall.fontSize! * textScale * 1.65).ceilToDouble(),
    );
    final rowHeight = math.max(
      V3Size.freeStripHeight,
      darkDiameter + V3Space.sm,
    );

    final totalCells = cal.leadingEmptyCells + cal.daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    final darkCount = summary.darkDays.length;
    final darkDaysJoined = summary.darkDays.isEmpty
        ? 'none'
        : summary.darkDays.join(', ');
    final semanticSummary =
        '${summary.monthName} auto-debit calendar, '
        '$darkCount dark ${darkCount == 1 ? 'day' : 'days'}: $darkDaysJoined';

    return Semantics(
      container: true,
      label: semanticSummary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final wd in _kWeekdayInitials)
                Expanded(
                  child: Center(
                    child: Text(
                      wd,
                      style: V3Text.widgetCaps.copyWith(
                        color: V3Colors.graphite,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.xs),
          for (var r = 0; r < rowCount; r++)
            SizedBox(
              height: rowHeight,
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: _buildDayCell(
                        cellIndex: r * 7 + c,
                        calendar: cal,
                        darkDiameter: darkDiameter,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required int cellIndex,
    required BankCalendarMonthData calendar,
    required double darkDiameter,
  }) {
    final dayIndex = cellIndex - calendar.leadingEmptyCells;
    if (dayIndex < 0 || dayIndex >= calendar.days.length) {
      return const SizedBox.shrink();
    }
    final day = calendar.days[dayIndex];
    if (!day.isDarkDay) {
      return Center(
        key: V3BankAccountPage.calendarDayKey(day.day),
        child: Container(
          width: V3Space.navPadding,
          height: V3Space.navPadding,
          decoration: const ShapeDecoration(
            color: V3Colors.ghost,
            shape: CircleBorder(),
          ),
        ),
      );
    }

    return Center(
      key: V3BankAccountPage.calendarDayKey(day.day),
      child: Container(
        width: darkDiameter,
        height: darkDiameter,
        decoration: const ShapeDecoration(
          color: V3Colors.ink,
          shape: CircleBorder(),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.xxs),
              child: Text(
                '${day.day}',
                style: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.paper,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3BankAutoDebitRow extends StatelessWidget {
  final BankAutoDebitItem item;
  final bool isStopped;
  final bool showSeparator;
  final VoidCallback? onTap;

  const _V3BankAutoDebitRow({
    super.key,
    required this.item,
    required this.isStopped,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isScaled = textScale > 1.35;
    final titleColor = isStopped ? V3Colors.midText : V3Colors.ink;
    final subColor = isStopped ? V3Colors.midText : V3Colors.graphite;
    final monthShort = shortAccountMonthName(item.dueDate.month);

    final dateColumn = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: V3Size.flameGlyph),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${item.dayOfMonth}',
            style: V3Text.monoAmount.copyWith(color: titleColor),
          ),
          const SizedBox(height: V3Space.xxs),
          Text(
            monthShort.toUpperCase(),
            style: V3Text.monoCaps.copyWith(color: subColor),
          ),
        ],
      ),
    );

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: item.title,
          proseStyle: V3Text.rowTitle.copyWith(color: titleColor),
          monoStyle: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w600,
            color: titleColor,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: item.subtitle,
          proseStyle: V3Text.secondary.copyWith(color: subColor),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: subColor,
          ),
        ),
      ],
    );

    final amountWidget = CoveAmount(
      amount: item.amount,
      compact: false,
      style: V3Text.monoAmount,
      color: titleColor,
    );

    final Widget rowLayout = isScaled
        ? CoveReflowRow(
            leading: dateColumn,
            leadingGap: V3Space.gridGap,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: bodyColumn,
            trailing: amountWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              dateColumn,
              const SizedBox(width: V3Space.gridGap),
              Expanded(child: bodyColumn),
              const SizedBox(width: V3Space.gridGap),
              amountWidget,
            ],
          );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Align(
              alignment: Alignment.centerLeft,
              child: rowLayout,
            ),
          ),
        ),
        if (showSeparator)
          Container(
            height: V3Size.hairline,
            color: V3Colors.line,
          ),
      ],
    );

    final semanticText =
        '${item.dayOfMonth} $monthShort, ${item.title}, '
        '${item.subtitle}, ${formatAccountRupees(item.amount, compact: false)}';

    if (onTap == null) {
      return Semantics(
        container: true,
        label: semanticText,
        excludeSemantics: true,
        child: content,
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticText,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class _V3StoppedBankBanner extends StatelessWidget {
  final String displayLabel;
  final VoidCallback onResume;

  const _V3StoppedBankBanner({
    required this.displayLabel,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      key: V3BankAccountPage.stoppedCardKey,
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
                'Cove stopped tracking $displayLabel. Past auto-debits and transfers stay as they were.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.secondary(
            key: V3BankAccountPage.startTrackingAgainButtonKey,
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
