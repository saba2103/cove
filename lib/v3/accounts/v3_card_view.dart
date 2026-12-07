import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../loans/v3_loan_view.dart';
import '../spends/v3_spend_sheet.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_data.dart';
import 'account_maths.dart';
import 'account_page_helpers.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';
import 'v3_account_pickers.dart';
import 'v3_account_item_sheet.dart';
import 'v3_statement_check_sheet.dart';

/// Builder signature for the Statement Check card slot on [V3CardView]
/// (`486:34087`; hidden slot in `V3.5e`, wired in `V3.5f`).
typedef V3CardStatementCheckSlotBuilder =
    Widget Function(BuildContext context, V3CardCycleDetails details);

/// A credit card as a tall item sheet (V3.14e, changes 27 and 44; Figma
/// `692:44807` "More · Card · HDFC Regalia · sheet", `692:32715` Edit card;
/// prototype `wave8.js` `IV`, `wave6.js` `SHEETS.editFields`). Was the Card
/// page (`V3.5e`).
///
/// - **Header**: the card's nickname and `"Your card · statement on the
///   12th"`. The ‹ back row and the Edit pill are gone: the sheet's pencil
///   and close sit above (44).
/// - **Next statement**: `"NEXT STATEMENT"`, `"PAY BY 2 DEC"`, the big date
///   and `"In 22 days."`; or the stopped card with `"Start tracking again"`
///   (read only, no pencil).
/// - **Statement check** card or the small `"Checked"` line (`V3.5f`).
/// - **`"On it so far"`**: the cycle's card EMIs and spends. A spend or an
///   EMI opens its own sheet in place.
/// - **Footer**: `"Card EMIs are paid with the card bill. Pay the bill, then
///   tick it."`
class V3CardView extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_card_page');

  /// The pencil (was the Edit pill).
  static const ValueKey<String> editButtonKey = ValueKey<String>(
    'v3_card_edit_button',
  );
  static const ValueKey<String> titleKey = ValueKey<String>('v3_card_title');
  static const ValueKey<String> subtitleKey = ValueKey<String>(
    'v3_card_subtitle',
  );
  static const ValueKey<String> nextStatementSectionKey = ValueKey<String>(
    'v3_card_next_statement_section',
  );
  static const ValueKey<String> payByCapsKey = ValueKey<String>(
    'v3_card_pay_by_caps',
  );
  static const ValueKey<String> nextStatementDateKey = ValueKey<String>(
    'v3_card_next_statement_date',
  );
  static const ValueKey<String> nextStatementCountdownKey = ValueKey<String>(
    'v3_card_next_statement_countdown',
  );
  static const ValueKey<String> statementCheckSlotKey = ValueKey<String>(
    'v3_card_statement_check_slot',
  );
  static const ValueKey<String> stoppedCardKey = ValueKey<String>(
    'v3_card_stopped_card',
  );
  static const ValueKey<String> startTrackingAgainButtonKey = ValueKey<String>(
    'v3_card_start_tracking_again',
  );
  static const ValueKey<String> onItSoFarSectionKey = ValueKey<String>(
    'v3_card_on_it_so_far_section',
  );
  static const ValueKey<String> cycleTotalKey = ValueKey<String>(
    'v3_card_cycle_total',
  );
  static const ValueKey<String> emptyCycleKey = ValueKey<String>(
    'v3_card_empty_cycle',
  );
  static const ValueKey<String> footerKey = ValueKey<String>('v3_card_footer');

  static ValueKey<String> emiRowKey(String subscriptionId) =>
      ValueKey<String>('v3_card_emi_row_$subscriptionId');

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_card_spend_row_$expenseId');

  final String accountId;
  final LocalAccount? fallbackAccount;
  final V3CardStatementCheckSlotBuilder? statementCheckSlotBuilder;

  /// Test hooks; `null` opens the row's own sheet.
  final ValueChanged<String>? onOpenSpendDetail;
  final ValueChanged<String>? onOpenLoanDetail;

  const V3CardView({
    super.key,
    required this.accountId,
    this.fallbackAccount,
    this.statementCheckSlotBuilder,
    this.onOpenSpendDetail,
    this.onOpenLoanDetail,
  });

  @override
  ConsumerState<V3CardView> createState() => _V3CardViewState();
}

class _V3CardViewState extends ConsumerState<V3CardView> {
  /// The sheet's own toast host (a resume toast shows over the view).
  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ItemSheet.maybeOf(context)?.toastHost ?? V3ToastHost.maybeOf(context);

  Future<void> _handleResumeTracking(
    BuildContext context,
    LocalAccount card,
  ) async {
    final now = ref.homeNow();
    final result = await ref
        .read(accountsControllerProvider)
        .resumeTrackingAccount(id: card.id, nowOverride: now);
    if (!context.mounted) return;
    showV3AccountToast(
      context: context,
      toastHost: _toastHost(context),
      message: formatAccountResumedToastMessage(card),
      onUndo: () => unawaited(result.undo()),
    );
  }

  Future<void> _handleTapEmi(BuildContext context, CardCycleEmiItem emi) async {
    if (widget.onOpenLoanDetail != null) {
      widget.onOpenLoanDetail!(emi.subscription.id);
      return;
    }
    await V3LoanItem.open(
      context,
      emi.subscription.id,
      fallback: emi.subscription,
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
    // A spend swaps in place over the card (‹ HDFC Regalia goes back).
    await V3SpendSheet.show(context, spend.expense);
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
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

    final card = resolveAccountForView(
      cycleDetails?.card ?? rawCard,
      widget.fallbackAccount,
    );

    if (card == null || card.kind != AccountKind.card.wireValue) {
      return V3AccountGoneView(
        key: V3CardView.pageKey,
        line: 'This card is gone.',
      );
    }

    final isStopped = card.closedAt != null;
    final isPartnerOwned = isPartnerOwnedAccount(
      account: card,
      currentUserId: currentUserId,
      partnerUserId: partnerProfile.userId,
      homeCreatorId: homeCreatorId,
    );

    final resolvedSchedule =
        cycleDetails?.schedule ??
        computeCardNextStatement(
          statementDay: (card.statementDay ?? 1).clamp(0, 31),
          dueDay: card.dueDay,
          today: now,
        );
    final resolvedCycle =
        cycleDetails?.currentCycle ??
        CardCycleSummary(
          accountId: card.id,
          cycle: resolvedSchedule.currentCycle,
          spends: const <CardCycleSpendItem>[],
          emis: const <CardCycleEmiItem>[],
          spendTotalPaise: 0,
          emiTotalPaise: 0,
          totalPaise: 0,
        );
    final resolvedDetails =
        cycleDetails ??
        V3CardCycleDetails(
          card: card,
          schedule: resolvedSchedule,
          currentCycle: resolvedCycle,
          statementInStatus: CardStatementInStatus.notApplicable,
          lastPassedCycle: resolvedCycle,
          checks: const <LocalStatementCheck>[],
        );

    final cardTitle = v3AccountSheetName(card);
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
            ? widget.statementCheckSlotBuilder!(context, resolvedDetails)
            : V3StatementCheckCard(details: resolvedDetails);
      } else if (checkedLine != null) {
        statementSlotTopPadding = V3Space.cardPadding;
        statementSlotWidget = V3StatementCheckedLine(text: checkedLine);
      }
    }

    Widget rowAt(BuildContext itemContext, int index) {
      final isLast = index == totalRows - 1;
      final titleColor = isStopped ? V3Colors.midText : V3Colors.ink;
      final subColor = isStopped ? V3Colors.midText : V3Colors.graphite;
      if (index < emis.length) {
        final emi = emis[index];
        return V3Row(
          key: V3CardView.emiRowKey(emi.subscription.id),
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
          onTap: isStopped ? null : () => _handleTapEmi(itemContext, emi),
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
      final displayTitle = rawTitle.isNotEmpty ? rawTitle : spend.cleanCategory;
      final subtitle = V3AccountPageHelpers.formatCardSpendRowSubtitle(
        item: spend,
        payerLabel: payerLabel,
      );

      return V3Row(
        key: V3CardView.spendRowKey(spend.expense.id),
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
        onTap: isStopped ? null : () => _handleTapSpend(itemContext, spend),
      );
    }

    return Column(
      key: V3CardView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sorted(1.0, _V3CardHeader(title: cardTitle, subtitle: cardSubtitle)),
        const SizedBox(height: V3Space.lg),

        // 1. Next statement block OR the stopped card
        _sorted(
          2.0,
          isStopped
              ? _V3StoppedCardBanner(
                  displayLabel: formatAccountDisplayLabel(
                    nickname: card.nickname,
                    last4: card.last4,
                  ),
                  onResume: () => _handleResumeTracking(context, card),
                )
              : _V3CardNextStatementBlock(schedule: resolvedSchedule),
        ),

        // 2. Statement check card OR the small "Checked" line (`V3.5f`)
        KeyedSubtree(
          key: V3CardView.statementCheckSlotKey,
          child: statementSlotWidget == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: EdgeInsets.only(top: statementSlotTopPadding),
                  child: _sorted(3.0, statementSlotWidget),
                ),
        ),
        const SizedBox(height: V3Space.lg + V3Space.xxs),

        // 3. "On it so far"
        _sorted(
          4.0,
          V3Section(
            key: V3CardView.onItSoFarSectionKey,
            label: 'On it so far',
            trailing: isStopped
                ? null
                : CoveAmount(
                    key: V3CardView.cycleTotalKey,
                    amount: resolvedCycle.total,
                    compact: false,
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                    ),
                    color: V3Colors.graphite,
                  ),
          ),
        ),

        // 4. The cycle's card EMIs and spends (a cycle is short; no lazy list
        //    inside the sheet)
        if (totalRows == 0)
          Padding(
            key: V3CardView.emptyCycleKey,
            padding: const EdgeInsets.symmetric(vertical: V3Space.md),
            child: Text(
              'Nothing yet',
              style: V3Text.secondary.copyWith(
                color: isStopped ? V3Colors.midText : V3Colors.graphite,
              ),
            ),
          )
        else
          for (var i = 0; i < totalRows; i++)
            Builder(builder: (itemContext) => rowAt(itemContext, i)),

        // 5. Footer
        Padding(
          padding: const EdgeInsets.only(
            top: V3Space.cardPadding,
            bottom: V3Space.pageMargin,
          ),
          child: Semantics(
            sortKey: const OrdinalSortKey(6.0),
            child: Text(
              'Card EMIs are paid with the card bill. Pay the bill, then tick it.',
              key: V3CardView.footerKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
      ],
    );
  }
}

class _V3CardHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _V3CardHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3CardView.titleKey,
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
          key: V3CardView.subtitleKey,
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
      key: V3CardView.payByCapsKey,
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
      key: V3CardView.nextStatementSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        capsRow,
        const SizedBox(height: V3Space.xxs),
        Text(
          schedule.nextStatementShortLabel,
          key: V3CardView.nextStatementDateKey,
          style: V3Text.monoHero.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          key: V3CardView.nextStatementCountdownKey,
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
      key: V3CardView.stoppedCardKey,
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
            key: V3CardView.startTrackingAgainButtonKey,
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
