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
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart' show V3DayOnePicture;
import '../widgets/v3_widgets.dart';
import 'account_maths.dart';
import 'account_page_helpers.dart';
import 'account_providers.dart';
import 'v3_account_sheets.dart';
import 'v3_bank_account_page.dart';
import 'v3_card_page.dart';

// =============================================================================
// NAVIGATION ENTRY POINTS (`V3.5e` item 5)
// =============================================================================

/// Opens the Cove v3 **Accounts and cards** list (or Day one) page (`V3.5e`
/// items 1 & 4).
Future<void> openAccountsAndCardsPage(
  BuildContext context, {
  bool hasBottomNav = true,
  ValueChanged<V3NavPlace>? onSelectNavPlace,
}) {
  return V3AccountsAndCardsPage.push(
    context,
    hasBottomNav: hasBottomNav,
    onSelectNavPlace: onSelectNavPlace,
  );
}

/// Opens the appropriate detail page ([V3CardPage] or [V3BankAccountPage]) for
/// [accountId] (`V3.5e` item 5: called from `Accounts and cards` rows, `+ Add
/// account` standalone chips, `Bills`, `Loans`, `Income`, and notifications).
///
/// Falls back to [V3AccountsAndCardsPage] when [accountId] is empty or cannot
/// be resolved.
Future<void> openAccountPage(
  BuildContext context,
  String accountId, {
  AccountKind? fallbackKind,
  LocalAccount? fallbackAccount,
  bool hasBottomNav = true,
  ValueChanged<V3NavPlace>? onSelectNavPlace,
}) async {
  final cleanId = accountId.trim();
  if (cleanId.isEmpty) {
    await V3AccountsAndCardsPage.push(
      context,
      hasBottomNav: hasBottomNav,
      onSelectNavPlace: onSelectNavPlace,
    );
    return;
  }

  final container = ProviderScope.containerOf(context, listen: false);
  LocalAccount? resolved =
      container.read(v3RawAccountByIdProvider(cleanId)) ?? fallbackAccount;

  if (resolved == null) {
    final streamAccounts = container.read(activeHomeAccountsProvider).value;
    if (streamAccounts != null) {
      for (final acc in streamAccounts) {
        if (acc.id == cleanId) {
          resolved = acc;
          break;
        }
      }
    }
  }
  if (resolved == null) {
    try {
      final db = container.read(appDatabaseProvider);
      resolved = await db.getAccountById(cleanId);
    } catch (_) {
      // Isolated provider-override tests without an open SQLite database
      // resolve through `v3RawAccountByIdProvider`.
    }
  }

  if (!context.mounted) return;

  final kind = (resolved == null
          ? null
          : AccountKind.tryFromWire(resolved.kind)) ??
      fallbackKind;

  if (kind == AccountKind.card) {
    await V3CardPage.push(
      context,
      accountId: cleanId,
      fallbackAccount: resolved,
      hasBottomNav: hasBottomNav,
      onSelectNavPlace: onSelectNavPlace,
    );
    return;
  }
  if (kind == AccountKind.bank) {
    await V3BankAccountPage.push(
      context,
      accountId: cleanId,
      fallbackAccount: resolved,
      hasBottomNav: hasBottomNav,
      onSelectNavPlace: onSelectNavPlace,
    );
    return;
  }

  await V3AccountsAndCardsPage.push(
    context,
    hasBottomNav: hasBottomNav,
    onSelectNavPlace: onSelectNavPlace,
  );
}

/// Notification deep-link entry point (`V3.5e` item 5 & `V3.5f`): opens the
/// targeted card/bank page when [accountId] is supplied, or the `Accounts and
/// cards` overview otherwise.
Future<void> openAccountsFromNotification(
  BuildContext context, {
  String? accountId,
  AccountKind? fallbackKind,
  bool hasBottomNav = true,
  ValueChanged<V3NavPlace>? onSelectNavPlace,
}) {
  final clean = accountId?.trim() ?? '';
  if (clean.isEmpty) {
    return V3AccountsAndCardsPage.push(
      context,
      hasBottomNav: hasBottomNav,
      onSelectNavPlace: onSelectNavPlace,
    );
  }
  return openAccountPage(
    context,
    clean,
    fallbackKind: fallbackKind,
    hasBottomNav: hasBottomNav,
    onSelectNavPlace: onSelectNavPlace,
  );
}

// =============================================================================
// ACCOUNTS AND CARDS PAGE (`486:33983` & Day One `486:36226`)
// =============================================================================

/// Cove v3 **Accounts and cards** list and Day-one page (`V3.5e` items 1, 4,
/// 6, 7; Figma `486:33983` `Cove · More · Accounts and cards`, `486:36226`
/// `Cove · Accounts and cards · Day one`, and `03-prototype/src/{wave2.js,wave4.js}`):
///
/// - **Populated (`486:33983`)**:
///   - Header: `<` back button, round `+` button ([openAddAccount]),
///     `"Accounts and cards"`, `"Only what Cove needs. Never your bank login."`.
///   - Top hero block (`"KEEP IN BANK ··7781"` / `"FOR NOVEMBER"`): shown for
///     the active bank account with the most auto-debits (`> 0`), with full
///     hero amount and `"19 auto-debits. Your salary lands on 1 Nov, so you’re
///     covered."` (or neutral `"19 auto-debits. First one on 1 Nov."` when no
///     covering income lands into it; omitted entirely when no bank has
///     auto-debits).
///   - `"Accounts"` section with count and [SliverList.builder] rows
///     (`V3IconKey.bank`, `"Bank ··7781"`, `"Yours · 19 auto-debits"`,
///     `"Bank ··2290"`, `"Ancy’s · 1 auto-debit · ₹16,511"`).
///   - `"Cards"` section with count, [SliverList.builder] rows (owner
///     [V3AvatarStack], nickname, `"Statement 12 Nov"`, cycle total in mono or
///     `"Nothing yet"`), and footnote `"Amounts so far this cycle, from the
///     spends and EMIs in Cove."`.
///   - `"Stopped"` section (`V3.5e` item 6) below active sections when stopped
///     accounts exist: greyed (`V3Colors.midText`), `"Stopped"`, no totals.
///   - Privacy footnote: `"Nickname and last 4 only. Cove never connects to
///     your bank."`
/// - **Day one (`486:36226`)**: `"Accounts and cards"`, the `V3Art.accounts`
///   picture, `"Know what goes out"`,
///   `"Add the cards with a statement and the account your auto-debits come
///   from."`, `"START HERE"` (`01` `"Add a card"` with `V3IconKey.card`, `02`
///   `"Add a bank account"` with `V3IconKey.bank`), and
///   `"Nickname and last 4 only. Cove never connects to your bank."`.
class V3AccountsAndCardsPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_accounts_and_cards_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_accounts_back_button');
  static const ValueKey<String> headerAddButtonKey =
      ValueKey<String>('v3_accounts_header_add_button');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_accounts_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_accounts_subtitle');
  static const ValueKey<String> heroSectionKey =
      ValueKey<String>('v3_accounts_hero_section');
  static const ValueKey<String> heroKeepInCapsKey =
      ValueKey<String>('v3_accounts_hero_keep_in_caps');
  static const ValueKey<String> heroMonthCapsKey =
      ValueKey<String>('v3_accounts_hero_month_caps');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_accounts_hero_amount');
  static const ValueKey<String> heroSublineKey =
      ValueKey<String>('v3_accounts_hero_subline');
  static const ValueKey<String> accountsSectionKey =
      ValueKey<String>('v3_accounts_banks_section');
  static const ValueKey<String> cardsSectionKey =
      ValueKey<String>('v3_accounts_cards_section');
  static const ValueKey<String> stoppedSectionKey =
      ValueKey<String>('v3_accounts_stopped_section');
  static const ValueKey<String> cardsFootnoteKey =
      ValueKey<String>('v3_accounts_cards_footnote');
  static const ValueKey<String> privacyFootnoteKey =
      ValueKey<String>('v3_accounts_privacy_footnote');
  static const ValueKey<String> dayOneBodyKey =
      ValueKey<String>('v3_accounts_day_one_body');

  static ValueKey<String> bankRowKey(String accountId) =>
      ValueKey<String>('v3_accounts_bank_row_$accountId');

  static ValueKey<String> cardRowKey(String accountId) =>
      ValueKey<String>('v3_accounts_card_row_$accountId');

  static ValueKey<String> stoppedRowKey(String accountId) =>
      ValueKey<String>('v3_accounts_stopped_row_$accountId');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_accounts_day_one_step_$stepNumber');

  static const String routeName = '/v3/accounts';

  final ScrollController? scrollController;
  final bool hasBottomNav;

  /// Overrides whether the `<` back button is shown on Day one (`null` defaults
  /// to `ModalRoute.of(context)?.canPop == true`, so pushed routes from `More`
  /// show `<` back while standalone Day-one renders match `486:36226` directly).
  final bool? showDayOneBackButton;

  final ValueChanged<AccountKind?>? onOpenAddAccount;
  final ValueChanged<V3AccountListEntry>? onOpenEntry;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3AccountsAndCardsPage({
    super.key,
    this.scrollController,
    this.hasBottomNav = true,
    this.showDayOneBackButton,
    this.onOpenAddAccount,
    this.onOpenEntry,
    this.onSelectNavPlace,
  });

  /// Pushes [V3AccountsAndCardsPage] via [CupertinoPageRoute].
  static Future<void> push(
    BuildContext context, {
    String? routeName,
    bool hasBottomNav = true,
    bool? showDayOneBackButton,
    ValueChanged<AccountKind?>? onOpenAddAccount,
    ValueChanged<V3AccountListEntry>? onOpenEntry,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: RouteSettings(
          name: routeName ?? V3AccountsAndCardsPage.routeName,
        ),
        builder: (_) => V3AccountsAndCardsPage(
          hasBottomNav: hasBottomNav,
          showDayOneBackButton: showDayOneBackButton,
          onOpenAddAccount: onOpenAddAccount,
          onOpenEntry: onOpenEntry,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3AccountsAndCardsPage> createState() =>
      _V3AccountsAndCardsPageState();
}

class _V3AccountsAndCardsPageState
    extends ConsumerState<V3AccountsAndCardsPage> {
  static const double _kTopBarHitOverhang =
      (V3Size.minTapTarget - V3Size.iconPlate) / 2;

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
    if (place == V3NavPlace.more) {
      final controller = _effectiveScrollController;
      if (controller.hasClients && controller.offset > 0.0) {
        _scrollToTop(context);
        return;
      }
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      } else {
        widget.onSelectNavPlace?.call(place);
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

  Future<void> _handleOpenAddAccount(
    BuildContext context, {
    AccountKind? kind,
  }) async {
    if (widget.onOpenAddAccount != null) {
      widget.onOpenAddAccount!(kind);
      return;
    }
    final host =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddAccount(
      context,
      kind: kind,
      toastHost: host,
    );
  }

  Future<void> _handleOpenEntry(
    BuildContext context,
    V3AccountListEntry entry,
  ) async {
    if (widget.onOpenEntry != null) {
      widget.onOpenEntry!(entry);
      return;
    }
    if (entry.isCard) {
      await V3CardPage.push(
        context,
        accountId: entry.id,
        fallbackAccount: entry.account,
        hasBottomNav: widget.hasBottomNav,
        onSelectNavPlace: widget.onSelectNavPlace,
      );
    } else {
      await V3BankAccountPage.push(
        context,
        accountId: entry.id,
        fallbackAccount: entry.account,
        hasBottomNav: widget.hasBottomNav,
        onSelectNavPlace: widget.onSelectNavPlace,
      );
    }
  }

  Widget _buildScaffold(BuildContext hostContext) {
    final overview = ref.watch(v3AccountsOverviewProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);
    final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

    final headerPartner = header.partner?.name.trim() ?? '';
    final profilePartner = partnerProfile.displayName.trim();
    final partnerName = headerPartner.isNotEmpty
        ? headerPartner
        : (profilePartner.isNotEmpty ? profilePartner : 'Ancy');

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final populatedTopPad = math.max(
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

    // -------------------------------------------------------------------------
    // DAY ONE (`overview.isEmpty`, Figma `486:36226` & `V3.5e` item 4)
    // -------------------------------------------------------------------------
    if (overview.isEmpty) {
      final canPop = ModalRoute.of(hostContext)?.canPop == true;
      final showBack = widget.showDayOneBackButton ?? canPop;
      final dayOneTopPad = showBack
          ? populatedTopPad
          : math.max(V3Space.headerTop, topInset + V3Space.md);

      return V3Scaffold(
        key: V3AccountsAndCardsPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: dayOneTopPad,
        headerGap: V3Space.pickerSectionTop + V3Space.xxs,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: _V3AccountsDayOneHeader(
            showBack: showBack,
            onBack: () => Navigator.of(hostContext).maybePop(),
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: _V3AccountsDayOneBody(
            key: V3AccountsAndCardsPage.dayOneBodyKey,
            onTapAddCard: () =>
                _handleOpenAddAccount(hostContext, kind: AccountKind.card),
            onTapAddBank: () =>
                _handleOpenAddAccount(hostContext, kind: AccountKind.bank),
          ),
        ),
      );
    }

    // -------------------------------------------------------------------------
    // POPULATED (`!overview.isEmpty`, Figma `486:33983` & `V3.5e` items 1, 6, 7)
    // -------------------------------------------------------------------------
    final activeBanks = overview.activeBankEntries;
    final activeCards = overview.activeCardEntries;
    final stoppedEntries = overview.stoppedEntries;
    final topBank = V3AccountPageHelpers.pickTopAutoDebitBankEntry(activeBanks);
    final topSummary = topBank?.bankAutoDebits;

    final hasPrecedingAboveCards = activeBanks.isNotEmpty;
    final hasPrecedingAboveStopped =
        activeBanks.isNotEmpty || activeCards.isNotEmpty;

    return V3Scaffold.slivers(
      key: V3AccountsAndCardsPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: populatedTopPad,
      headerGap: V3Space.pickerGap,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: _V3AccountsPopulatedHeader(
          onBack: () => Navigator.of(hostContext).maybePop(),
          onAdd: () => _handleOpenAddAccount(hostContext),
        ),
      ),
      bodySlivers: [
        // 1. Optional "KEEP IN <BANK>" hero block (`486:33993`..`486:33997`)
        if (topBank != null && topSummary != null) ...[
          SliverToBoxAdapter(
            child: Semantics(
              sortKey: const OrdinalSortKey(2.0),
              container: true,
              explicitChildNodes: true,
              child: _V3AccountsKeepInHeroBlock(
                bankEntry: topBank,
                summary: topSummary,
                subline: V3AccountPageHelpers.formatAccountsHeroSubline(
                  summary: topSummary,
                  partnerName: partnerName,
                  currentUserId: header.currentUserId ?? currentUserId,
                  partnerUserId: header.partnerUserId ?? partnerProfile.userId,
                  homeCreatorId: homeCreatorId,
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: V3Space.pickerSectionTop),
          ),
        ],

        // 2. Active "Accounts" section (`486:33998`..`486:34018`)
        if (activeBanks.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Semantics(
              sortKey: const OrdinalSortKey(3.0),
              container: true,
              explicitChildNodes: true,
              child: V3Section(
                key: V3AccountsAndCardsPage.accountsSectionKey,
                label: 'Accounts',
                readout: '${activeBanks.length}',
              ),
            ),
          ),
          SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: activeBanks.length,
            itemBuilder: (itemContext, index) {
              final entry = activeBanks[index];
              final subtitle = V3AccountPageHelpers.formatBankListRowSubtitle(
                entry: entry,
                isTopHeroBank: entry.id == topBank?.id,
              );
              return V3Row(
                key: V3AccountsAndCardsPage.bankRowKey(entry.id),
                title: entry.displayLabel,
                titleWidget: V3InlineMonoText(
                  text: entry.displayLabel,
                  proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.ink,
                  ),
                ),
                subLine: subtitle,
                subLineWidget: V3InlineMonoText(
                  text: subtitle,
                  proseStyle:
                      V3Text.secondary.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
                leading: V3Icons.of(
                  V3IconKey.bank,
                  size: V3Size.navIcon,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
                trailing: V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.midMark,
                  excludeFromSemantics: true,
                ),
                showSeparator: index < activeBanks.length - 1,
                onTap: () => _handleOpenEntry(itemContext, entry),
              );
            },
          ),
        ],

        // 3. Active "Cards" section (`486:34019`..`486:34070`)
        if (activeCards.isNotEmpty) ...[
          if (hasPrecedingAboveCards)
            const SliverToBoxAdapter(
              child: SizedBox(height: V3Space.lg + V3Space.xxs),
            ),
          SliverToBoxAdapter(
            child: Semantics(
              sortKey: const OrdinalSortKey(4.0),
              container: true,
              explicitChildNodes: true,
              child: V3Section(
                key: V3AccountsAndCardsPage.cardsSectionKey,
                label: 'Cards',
                readout: '${activeCards.length}',
              ),
            ),
          ),
          SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: activeCards.length,
            itemBuilder: (itemContext, index) {
              final entry = activeCards[index];
              final cardTitle = V3AccountPageHelpers.resolveCardListRowTitle(
                entry: entry,
                peerCards: activeCards,
              );
              final statementSubtitle =
                  entry.cardSchedule?.listRowStatementLabel ?? '';
              final ownerPerson = entry.isPartnerOwned
                  ? (header.partner ?? V3AvatarPerson(name: partnerName))
                  : header.viewer;
              final cycleSummary = entry.currentCycleSummary;
              final isNothingYet = cycleSummary?.isNothingYet ?? true;

              return V3Row(
                key: V3AccountsAndCardsPage.cardRowKey(entry.id),
                title: cardTitle,
                titleWidget: V3InlineMonoText(
                  text: cardTitle,
                  proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.ink,
                  ),
                ),
                subLine: statementSubtitle,
                subLineWidget: V3InlineMonoText(
                  text: statementSubtitle,
                  proseStyle:
                      V3Text.secondary.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
                leading: V3AvatarStack(
                  people: <V3AvatarPerson>[ownerPerson],
                  size: V3AvatarSize.s28,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isNothingYet)
                      Text(
                        'Nothing yet',
                        style: V3Text.secondary.copyWith(
                          color: V3Colors.graphite,
                        ),
                      )
                    else
                      CoveAmount(
                        amount: cycleSummary!.total,
                        compact: false,
                        style: V3Text.monoAmount,
                        color: V3Colors.ink,
                      ),
                    const SizedBox(width: V3Space.gridGap),
                    V3Icons.of(
                      V3IconKey.chevronRight,
                      size: V3Size.addHeaderChevron,
                      color: V3Colors.midMark,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
                showSeparator: index < activeCards.length - 1,
                onTap: () => _handleOpenEntry(itemContext, entry),
              );
            },
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: V3Space.sheetTopPadding),
              child: Text(
                'Amounts so far this cycle, from the spends and EMIs in Cove.',
                key: V3AccountsAndCardsPage.cardsFootnoteKey,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            ),
          ),
        ],

        // 4. Stopped accounts & cards (`V3.5e` item 6: greyed, "Stopped", no totals)
        if (stoppedEntries.isNotEmpty) ...[
          if (hasPrecedingAboveStopped)
            const SliverToBoxAdapter(
              child: SizedBox(height: V3Space.lg + V3Space.xxs),
            ),
          SliverToBoxAdapter(
            child: Semantics(
              sortKey: const OrdinalSortKey(5.0),
              container: true,
              explicitChildNodes: true,
              child: V3Section(
                key: V3AccountsAndCardsPage.stoppedSectionKey,
                label: 'Stopped',
                readout: '${stoppedEntries.length}',
              ),
            ),
          ),
          SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: stoppedEntries.length,
            itemBuilder: (itemContext, index) {
              final entry = stoppedEntries[index];
              return V3Row(
                key: V3AccountsAndCardsPage.stoppedRowKey(entry.id),
                title: entry.displayLabel,
                titleWidget: V3InlineMonoText(
                  text: entry.displayLabel,
                  proseStyle:
                      V3Text.rowTitle.copyWith(color: V3Colors.midText),
                  monoStyle: V3Text.monoAmount.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.midText,
                  ),
                ),
                subLine: 'Stopped',
                subLineWidget: Text(
                  'Stopped',
                  style: V3Text.secondary.copyWith(color: V3Colors.midText),
                ),
                leading: V3Icons.of(
                  entry.isCard ? V3IconKey.card : V3IconKey.bank,
                  size: V3Size.navIcon,
                  color: V3Colors.midText,
                  excludeFromSemantics: true,
                ),
                trailing: V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.midMark,
                  excludeFromSemantics: true,
                ),
                showSeparator: index < stoppedEntries.length - 1,
                onTap: () => _handleOpenEntry(itemContext, entry),
              );
            },
          ),
        ],

        // 5. Bottom privacy footnote (`486:34071`)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.pickerGap),
            child: Semantics(
              sortKey: const OrdinalSortKey(6.0),
              child: V3InlineMonoText(
                key: V3AccountsAndCardsPage.privacyFootnoteKey,
                text:
                    'Nickname and last 4 only. Cove never connects to your bank.',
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

class _V3AccountsPopulatedHeader extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onAdd;

  const _V3AccountsPopulatedHeader({
    required this.onBack,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _V3AccountsBackButton(onTap: onBack),
            _V3AccountsHeaderAddButton(onTap: onAdd),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: Text(
            'Accounts and cards',
            key: V3AccountsAndCardsPage.titleKey,
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        Text(
          'Only what Cove needs. Never your bank login.',
          key: V3AccountsAndCardsPage.subtitleKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

class _V3AccountsBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3AccountsBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3AccountsAndCardsPage.backButtonKey,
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

/// Round `40×40dp` white `+` button (`486:33988`) inside a `48×48dp` target.
class _V3AccountsHeaderAddButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3AccountsHeaderAddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hitShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3AccountsAndCardsPage.headerAddButtonKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Add account',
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
                            color: V3Colors.burnt,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                        Container(
                          width: V3Size.avatarRing,
                          height: V3Size.linkArrow,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.burnt,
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

class _V3AccountsKeepInHeroBlock extends StatelessWidget {
  final V3AccountListEntry bankEntry;
  final BankMonthAutoDebitsSummary summary;
  final String subline;

  const _V3AccountsKeepInHeroBlock({
    required this.bankEntry,
    required this.summary,
    required this.subline,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final keepInText = 'KEEP IN ${bankEntry.displayLabel.toUpperCase()}';
    final forMonthText = 'FOR ${summary.monthName.toUpperCase()}';

    final leftCaps = V3InlineMonoText(
      key: V3AccountsAndCardsPage.heroKeepInCapsKey,
      text: keepInText,
      proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w600,
        color: V3Colors.graphite,
      ),
    );
    final rightCaps = Text(
      forMonthText,
      key: V3AccountsAndCardsPage.heroMonthCapsKey,
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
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
      key: V3AccountsAndCardsPage.heroSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        capsRow,
        const SizedBox(height: V3Space.xs),
        CoveAmount(
          key: V3AccountsAndCardsPage.heroAmountKey,
          amount: summary.keepInHere,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.navPadding),
        V3InlineMonoText(
          key: V3AccountsAndCardsPage.heroSublineKey,
          text: subline,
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

class _V3AccountsDayOneHeader extends StatelessWidget {
  final bool showBack;
  final VoidCallback onBack;

  const _V3AccountsDayOneHeader({
    required this.showBack,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[
          _V3AccountsBackButton(onTap: onBack),
          const SizedBox(height: V3Space.gridGap),
        ],
        Semantics(
          header: true,
          child: Text(
            'Accounts and cards',
            key: V3AccountsAndCardsPage.titleKey,
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
      ],
    );
  }
}

class _V3AccountsDayOneBody extends StatelessWidget {
  final VoidCallback onTapAddCard;
  final VoidCallback onTapAddBank;

  const _V3AccountsDayOneBody({
    super.key,
    required this.onTapAddCard,
    required this.onTapAddBank,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const V3DayOnePicture(V3Art.accounts),
        Text(
          'Know what goes out',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'Add the cards with a statement and the account your auto-debits come from.',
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
        _V3AccountsDayOneStepCard(
          key: V3AccountsAndCardsPage.dayOneStepKey(1),
          icon: V3IconKey.card,
          title: 'Add a card',
          subtitle: 'Cove checks each statement with you.',
          stepNumber: '01',
          onTap: onTapAddCard,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3AccountsDayOneStepCard(
          key: V3AccountsAndCardsPage.dayOneStepKey(2),
          icon: V3IconKey.bank,
          title: 'Add a bank account',
          subtitle: 'So EMIs and bills find money waiting.',
          stepNumber: '02',
          onTap: onTapAddBank,
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3InlineMonoText(
          key: V3AccountsAndCardsPage.privacyFootnoteKey,
          text: 'Nickname and last 4 only. Cove never connects to your bank.',
          proseStyle: V3Text.small.copyWith(color: V3Colors.midText),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.midText,
          ),
        ),
      ],
    );
  }
}

class _V3AccountsDayOneStepCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final String stepNumber;
  final VoidCallback onTap;

  const _V3AccountsDayOneStepCard({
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
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $stepNumber: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(child: inner),
    );
  }
}
