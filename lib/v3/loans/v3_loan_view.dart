import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../add/v3_add.dart';
import '../bills/v3_bill_item_sheet.dart' show resolveCommitmentForSheet;
import '../bills/v3_bill_sheets.dart' show skipBillMonthWithToast;
import '../charts/v3_chart_motion.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../commitments/v3_did_you_pay_sheet.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../spends/spend_maths.dart' show fullSpendMonthName;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'loan_page_helpers.dart';
import 'v3_close_early_page.dart';
import 'v3_loan_detail_sheets.dart';
import 'v3_loan_sheet.dart';

/// A loan as a tall item sheet (V3.14d, changes 27, 44; Figma `692:22609`
/// "Wedding loan (by you)", `692:22860` "iPhone EMI (card EMI)", `692:23088`
/// "Car loan (auto-debit)", `692:25270` "Wedding loan, missed"; `692:23352`
/// Edit loan; prototype `wave8.js` `IV.emi`, `wave6.js` `addSub` edit mode).
///
/// Replaces the Loan page (`V3.4g`). Pages stay pages (Loans,
/// All loans, Close early, All EMIs); the loan itself opens over the page it
/// was tapped on and the pencil turns the same sheet into Edit loan.
abstract final class V3LoanItem {
  static const String editTitle = 'Edit loan';

  static String _name(LocalSubscription s) =>
      s.name.trim().isEmpty ? 'Loan' : s.name.trim();

  /// The loan as a tall sheet page.
  static V3ItemPage page(LocalSubscription subscription) => pageById(
        subscription.id,
        fallback: subscription,
        name: _name(subscription),
      );

  /// The loan by id ([fallback] shows it until the list loads). The pencil
  /// is left off a closed loan, live (it was on the page before, V3.4g).
  static V3ItemPage pageById(
    String subscriptionId, {
    LocalSubscription? fallback,
    String name = 'Loan',
  }) {
    return V3ItemPage(
      id: 'loan:$subscriptionId',
      name: name,
      tall: true,
      editTitle: editTitle,
      editKey: V3LoanView.editButtonKey,
      editGate: (_, pencil) => _V3LoanEditGate(
        subscriptionId: subscriptionId,
        fallback: fallback,
        child: pencil,
      ),
      view: (_) => V3LoanView(
        subscriptionId: subscriptionId,
        fallbackSubscription: fallback,
      ),
      edit: (_, form) => _V3LoanEditForm(
        subscriptionId: subscriptionId,
        fallback: fallback,
        form: form,
      ),
    );
  }

  /// Opens the loan over the page [context] is on (PROPOSED 1: Loans, All
  /// loans, Home's missed stack, an account, a notification), or in place
  /// inside an item sheet.
  static Future<void> open(
    BuildContext context,
    String subscriptionId, {
    LocalSubscription? fallback,
  }) async {
    final target =
        fallback ?? await resolveCommitmentForSheet(context, subscriptionId);
    if (target == null || !context.mounted) return;
    await V3ItemSheet.open(context, page(target));
  }
}

LocalSubscription? _watchLoan(
  WidgetRef ref,
  String id,
  LocalSubscription? fallback,
) {
  final subs = ref.watch(v3FilteredSubscriptionsProvider);
  for (final s in subs) {
    if (s.id == id) return s;
  }
  return subs.isEmpty ? fallback : null;
}

bool _isClosedLoan(LocalSubscription s) =>
    !s.isActive ||
    s.closedAt != null ||
    CommitmentClosedHow.tryFromWire(s.closedHow) != null;

/// Shows the pencil only while the loan is open and still there.
class _V3LoanEditGate extends ConsumerWidget {
  final String subscriptionId;
  final LocalSubscription? fallback;
  final Widget child;

  const _V3LoanEditGate({
    required this.subscriptionId,
    required this.fallback,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = _watchLoan(ref, subscriptionId, fallback);
    if (sub == null || _isClosedLoan(sub)) return const SizedBox.shrink();
    return child;
  }
}

/// Edit loan inside the loan's sheet: the New loan form filled in.
class _V3LoanEditForm extends ConsumerWidget {
  final String subscriptionId;
  final LocalSubscription? fallback;
  final V3ItemForm form;

  const _V3LoanEditForm({
    required this.subscriptionId,
    required this.fallback,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = _watchLoan(ref, subscriptionId, fallback);
    if (sub == null) return const SizedBox.shrink();
    return V3LoanSheet(
      existingSubscription: sub,
      isPrivate: sub.isPrivate,
      toastHost: form.pageToastHost,
      form: form,
    );
  }
}

/// The read-only loan view (was the Loan page, `V3.4g`):
///
/// 1. **Header**: the loan's name ([V3Text.pageTitle]) and
///    `"<Lender> · <Kind>"`. The ‹ back row and the Edit pill are gone: the
///    sheet's pencil and close sit above (change 44).
/// 2. **Missed card** (action): `Mark it paid` and `Remind me tonight`.
/// 3. **Hero** (view): `"EVERY MONTH"`, `"15 OF 60 PAID"`, the EMI, the style
///    line, the tick bar and the two stats.
/// 4. **`"Next EMI"`** (view) with `"Paid already? Mark it paid →"` (action).
/// 5. **`"Paid"`** (view): newest three; a missed row opens Did you pay it
///    (action); `"All 15 EMIs →"` pushes the All EMIs page.
/// 6. **`"Details"`** (view): read only, no chevrons, no `"Edit anytime"`,
///    "Not added" when empty (change 27). `"Close it early →"` (action)
///    pushes Close early; a closed loan's `"Reopen"` (action).
class V3LoanView extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_loan_page');

  /// The pencil (was the Edit pill).
  static const ValueKey<String> editButtonKey = ValueKey<String>(
    'v3_loan_edit_button',
  );
  static const ValueKey<String> subtitleKey = ValueKey<String>(
    'v3_loan_subtitle',
  );
  static const ValueKey<String> missedCardKey = ValueKey<String>(
    'v3_loan_missed_card',
  );
  static const ValueKey<String> missedMarkPaidButtonKey = ValueKey<String>(
    'v3_loan_missed_mark_paid',
  );
  static const ValueKey<String> missedRemindTonightButtonKey = ValueKey<String>(
    'v3_loan_missed_remind_tonight',
  );
  static const ValueKey<String> heroSectionKey = ValueKey<String>(
    'v3_loan_hero_section',
  );
  static const ValueKey<String> paidProgressCapsKey = ValueKey<String>(
    'v3_loan_paid_progress_caps',
  );
  static const ValueKey<String> heroAmountKey = ValueKey<String>(
    'v3_loan_hero_amount',
  );
  static const ValueKey<String> heroSublineKey = ValueKey<String>(
    'v3_loan_hero_subline',
  );
  static const ValueKey<String> tickBarKey = ValueKey<String>(
    'v3_loan_tick_bar',
  );
  static const ValueKey<String> startMonthLabelKey = ValueKey<String>(
    'v3_loan_start_month',
  );
  static const ValueKey<String> endMonthLabelKey = ValueKey<String>(
    'v3_loan_end_month',
  );
  static const ValueKey<String> statLeftToPayKey = ValueKey<String>(
    'v3_loan_stat_left_to_pay',
  );
  static const ValueKey<String> statPaidSoFarKey = ValueKey<String>(
    'v3_loan_stat_paid_so_far',
  );
  static const ValueKey<String> nextEmiSectionKey = ValueKey<String>(
    'v3_loan_next_emi_section',
  );
  static const ValueKey<String> nextEmiCountdownKey = ValueKey<String>(
    'v3_loan_next_emi_countdown',
  );
  static const ValueKey<String> nextEmiDateKey = ValueKey<String>(
    'v3_loan_next_emi_date',
  );
  static const ValueKey<String> nextEmiReminderKey = ValueKey<String>(
    'v3_loan_next_emi_reminder',
  );
  static const ValueKey<String> nextEmiStyleLineKey = ValueKey<String>(
    'v3_loan_next_emi_style_line',
  );
  static const ValueKey<String> markPaidEarlyLinkKey = ValueKey<String>(
    'v3_loan_mark_paid_early_link',
  );
  static const ValueKey<String> paidSectionKey = ValueKey<String>(
    'v3_loan_paid_section',
  );
  static const ValueKey<String> allEmisLinkKey = ValueKey<String>(
    'v3_loan_all_emis_link',
  );
  static const ValueKey<String> detailsSectionKey = ValueKey<String>(
    'v3_loan_details_section',
  );
  static const ValueKey<String> closeEarlyLinkKey = ValueKey<String>(
    'v3_loan_close_early_link',
  );
  static const ValueKey<String> reopenButtonKey = ValueKey<String>(
    'v3_loan_reopen_button',
  );

  /// Mark as paid and Skip this month at the foot (`V3.16b`, NO-FRAME: built
  /// from the bill sheet, V3.16a).
  static const ValueKey<String> markPaidKey = ValueKey<String>(
    'v3_loan_mark_paid',
  );
  static const ValueKey<String> skipKey = ValueKey<String>('v3_loan_skip');

  /// The missed card's Skip this month (`V3.16b`).
  static const ValueKey<String> missedSkipButtonKey = ValueKey<String>(
    'v3_loan_missed_skip',
  );

  /// `Skipped for <Month>. The last EMI moves out a month.` (`V3.16b`).
  static const ValueKey<String> skippedLineKey = ValueKey<String>(
    'v3_loan_skipped_line',
  );

  static ValueKey<String> historyRowKey(String dueOn) =>
      ValueKey<String>('v3_loan_history_row_$dueOn');

  static ValueKey<String> detailRowKey(V3LoanDetailRowId id) =>
      ValueKey<String>('v3_loan_detail_row_${id.name}');

  final String subscriptionId;
  final LocalSubscription? fallbackSubscription;
  final Future<void> Function(LoanSummaryItem loan, String dueOn)?
  onOpenDidYouPay;
  final ValueChanged<LoanSummaryItem>? onOpenCloseEarly;
  final ValueChanged<CommitmentEvaluatedItem>? onRemindMissedTonight;

  const V3LoanView({
    super.key,
    required this.subscriptionId,
    this.fallbackSubscription,
    this.onOpenDidYouPay,
    this.onOpenCloseEarly,
    this.onRemindMissedTonight,
  });

  @override
  ConsumerState<V3LoanView> createState() => _V3LoanViewState();
}

class _V3LoanViewState extends ConsumerState<V3LoanView> {
  static const double _kLinkHitOverhang =
      (V3Size.minTapTarget - V3Space.pickerGap) / 2;

  bool _deletedInSession = false;

  void _showToast(
    BuildContext context, {
    required String message,
    FutureOr<void> Function()? onUndo,
  }) {
    final host = V3ToastHost.maybeOf(context);
    if (host != null) {
      host.show(
        CoveToastEntry(
          message: message,
          undoLabel: 'Undo',
          onUndo: onUndo == null
              ? null
              : () {
                  unawaited(Future<void>.sync(onUndo));
                },
        ),
      );
      return;
    }
    showV3OrLegacyUndoToast(context, message: message, onUndo: onUndo);
  }

  /// The page under the sheet: a mark-paid toast stays there when the sheet
  /// is closed.
  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ItemSheet.maybeOf(context)?.toastHost ?? V3ToastHost.maybeOf(context);

  Future<void> _handleMarkPaid(
    BuildContext context, {
    required LoanSummaryItem loan,
    required String dueOn,
  }) async {
    if (widget.onOpenDidYouPay != null) {
      await widget.onOpenDidYouPay!(loan, dueOn);
      return;
    }
    await openDidYouPaySheet(
      context,
      subscription: loan.subscription,
      dueOn: dueOn,
      toastHost: _toastHost(context),
    );
  }

  /// Skip this month (`V3.16b`): the same skip, toast and Undo as a bill,
  /// and the sheet closes as the bill's does.
  Future<void> _handleSkip(
    BuildContext context, {
    required LoanSummaryItem loan,
    required String dueOn,
  }) async {
    final sheet = V3ItemSheet.maybeOf(context);
    await skipBillMonthWithToast(
      context,
      ref,
      subscription: loan.subscription,
      now: ref.homeNow(),
      dueOn: dueOn,
      // The page's host: the toast outlives the sheet it closes.
      toastHost: sheet?.widget.pageToastHost ?? V3ToastHost.maybeOf(context),
      close: sheet == null ? null : () => unawaited(sheet.close()),
    );
  }

  Future<void> _handleRemindMissedTonight(
    BuildContext context, {
    required CommitmentEvaluatedItem missedItem,
    required int additionalCount,
  }) async {
    if (widget.onRemindMissedTonight != null) {
      widget.onRemindMissedTonight!(missedItem);
      return;
    }
    await remindV3MissedPaymentTonight(
      context,
      ref,
      missedItem.subscription,
      additionalCount: additionalCount,
    );
  }

  Future<void> _handleOpenAllEmis(
    BuildContext context,
    V3LoanPageViewData data,
  ) async {
    await V3LoanAllEmisPage.push(
      context,
      subscriptionId: data.loan.subscription.id,
      hasBottomNav: false,
      onTapMissedRow: data.isClosed
          ? null
          : (row) {
              unawaited(
                _handleMarkPaid(context, loan: data.loan, dueOn: row.dueOn),
              );
            },
    );
  }

  Future<void> _handleOpenCloseEarly(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    ref.read(v3CloseEarlyPickedIdsProvider.notifier).setPicked(<String>[
      loan.subscription.id,
    ]);
    if (widget.onOpenCloseEarly != null) {
      widget.onOpenCloseEarly!(loan);
      return;
    }
    // Close early stays a page (a list and a flow, not an item); it opens
    // over the sheet and Back lands on the loan again.
    await V3CloseEarlyPage.push(
      context,
      initialPickedIds: <String>{loan.subscription.id},
      hasBottomNav: false,
      toastHost: V3ItemSheet.maybeOf(context)?.widget.pageToastHost,
    );
  }

  Future<void> _handleReopenClosedLoan(
    BuildContext context,
    LocalSubscription sub,
  ) async {
    final now = ref.homeNow();
    final controller = ref.read(commitmentsControllerProvider);
    final mut = await controller.reopenClosedLoan(id: sub.id, nowOverride: now);
    await ref.read(v3LoanEarlyPayoffAmountsProvider.notifier).removeIds(
      <String>[sub.id],
    );
    ref
        .read(v3JustClosedLoansNoticeProvider.notifier)
        .clearIfLoanReopened(sub.id);
    if (!context.mounted) return;
    _showToast(context, message: 'Reopened ${sub.name}', onUndo: mut.undo);
  }

  Widget _buildDetailRow({
    required BuildContext context,
    required V3LoanPageViewData data,
    required V3LoanDetailRowSpec spec,
    required bool showSeparator,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasValue = spec.hasValue;
    // Change 27: an empty field reads "Not added" in mid.
    final displayValue = hasValue ? spec.displayValue : 'Not added';

    final Widget valueWidget;
    if (hasValue && spec.useInlineMono) {
      valueWidget = V3InlineMonoText(
        text: displayValue,
        proseStyle: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.graphite,
        ),
        monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
      );
    } else {
      valueWidget = Text(
        displayValue,
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
        style: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: hasValue ? V3Colors.graphite : V3Colors.midText,
        ),
      );
    }

    final isScaled = textScale > 1.0;
    final titleLabelWidget = Text(
      spec.label,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );

    final Widget rowLayout = isScaled
        ? CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: titleLabelWidget,
            trailing: valueWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleLabelWidget),
              const SizedBox(width: V3Space.gridGap),
              Flexible(child: valueWidget),
            ],
          );

    final rowContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.keypadKeyHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Align(alignment: Alignment.centerLeft, child: rowLayout),
          ),
        ),
        if (showSeparator)
          Container(height: V3Size.hairline, color: V3Colors.line),
      ],
    );

    // The linked account still opens (it is a page, not an edit).
    final canOpenLinkedAccount =
        data.linkedAccount != null &&
        (spec.id == V3LoanDetailRowId.paysFrom ||
            spec.id == V3LoanDetailRowId.card);
    if (canOpenLinkedAccount) {
      final linked = data.linkedAccount!;
      void openLinked() {
        unawaited(
          openAccountPage(
            context,
            linked.id,
            fallbackKind: AccountKind.tryFromWire(linked.kind),
            fallbackAccount: linked,
            hasBottomNav: false,
          ),
        );
      }

      return Semantics(
        key: V3LoanView.detailRowKey(spec.id),
        container: true,
        button: true,
        enabled: true,
        onTap: openLinked,
        label: '${spec.label}, $displayValue',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: openLinked,
          child: rowContent,
        ),
      );
    }

    return Semantics(
      key: V3LoanView.detailRowKey(spec.id),
      container: true,
      label: '${spec.label}, $displayValue',
      excludeSemantics: true,
      child: rowContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hostContext = context;
    final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
    final accounts = ref.watch(v3FilteredAccountsProvider);
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : 'Ancy';
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

    LocalSubscription? resolvedSub;
    for (final s in subscriptions) {
      if (s.id == widget.subscriptionId) {
        resolvedSub = s;
        break;
      }
    }
    if (resolvedSub != null) {
      _deletedInSession = false;
    } else if (subscriptions.isNotEmpty) {
      _deletedInSession = true;
    } else if (!_deletedInSession) {
      resolvedSub = widget.fallbackSubscription;
    }

    if (resolvedSub == null) {
      return Column(
        key: V3LoanView.pageKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Deleted',
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            'This loan is gone.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ],
      );
    }

    final data = computeLoanPageViewData(
      subscription: resolvedSub,
      payments: payments,
      accounts: accounts,
      now: now,
      viewerRole: viewerRole,
      partnerName: partnerName,
      hasPartner: hasPartner,
      timeZoneOffset: tzOffset,
      homeCreatorId: homeCreatorId,
    );

    if (data == null) {
      return const SizedBox.shrink(key: V3LoanView.pageKey);
    }

    final headerGap = data.hasMissedCard
        ? V3Space.md
        : V3Space.pickerSectionTop;

    return Column(
      key: V3LoanView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: V3InlineMonoText(
                  text: data.loan.subscription.name,
                  proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoWidget.copyWith(
                    fontWeight: FontWeight.w700,
                    color: V3Colors.ink,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xxs),
              V3InlineMonoText(
                key: V3LoanView.subtitleKey,
                text: data.headerSubtitle,
                proseStyle: V3Text.cardTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.graphite,
                ),
                monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
              ),
            ],
          ),
        ),
        SizedBox(height: headerGap),
        if (data.hasMissedCard && data.missedItem != null) ...[
          Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LoanMissedCard(
                key: V3LoanView.missedCardKey,
                title: data.missedCardTitle!,
                subline: data.missedCardSubline!,
                additionalCount: data.additionalMissedCount,
                loanName: data.loan.subscription.name,
                onMarkPaid: () => _handleMarkPaid(
                  hostContext,
                  loan: data.loan,
                  dueOn: data.missedItem!.dueOn,
                ),
                onSkip: () => _handleSkip(
                  hostContext,
                  loan: data.loan,
                  dueOn: data.missedItem!.dueOn,
                ),
                skipMonthName: fullSpendMonthName(
                  data.missedItem!.dueDate.month,
                ),
                onRemindTonight: () => _handleRemindMissedTonight(
                  hostContext,
                  missedItem: data.missedItem!,
                  additionalCount: data.additionalMissedCount,
                ),
              ),
            ),
          ),
          const SizedBox(height: V3Space.pickerSectionTop),
        ],
        Semantics(
          sortKey: const OrdinalSortKey(3.0),
          container: true,
          explicitChildNodes: true,
          child: RepaintBoundary(
            child: _V3LoanHeroBlock(key: V3LoanView.heroSectionKey, data: data),
          ),
        ),
        if (!data.isClosed && data.nextEmi != null) ...[
          const SizedBox(height: V3Space.xl + V3Space.xs),
          Semantics(
            sortKey: const OrdinalSortKey(4.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LoanNextEmiSection(
                key: V3LoanView.nextEmiSectionKey,
                nextEmi: data.nextEmi!,
                onMarkPaidEarly: () => _handleMarkPaid(
                  hostContext,
                  loan: data.loan,
                  dueOn: data.missedItem?.dueOn ?? data.nextEmi!.dueOn,
                ),
              ),
            ),
          ),
          const SizedBox(height: V3Space.xl + V3Space.xs - _kLinkHitOverhang),
        ] else
          const SizedBox(height: V3Space.xl + V3Space.xs),
        Semantics(
          sortKey: const OrdinalSortKey(5.0),
          container: true,
          explicitChildNodes: true,
          child: RepaintBoundary(
            child: _V3LoanPaidSection(
              key: V3LoanView.paidSectionKey,
              data: data,
              onTapAllEmis: data.allEmisLinkLabel == null
                  ? null
                  : () => _handleOpenAllEmis(hostContext, data),
              onTapMissedRow: data.isClosed
                  ? null
                  : (row) => _handleMarkPaid(
                      hostContext,
                      loan: data.loan,
                      dueOn: row.dueOn,
                    ),
            ),
          ),
        ),
        SizedBox(
          height: data.allEmisLinkLabel != null
              ? V3Space.xl + V3Space.xs - _kLinkHitOverhang
              : V3Space.xl + V3Space.xs,
        ),
        Semantics(
          sortKey: const OrdinalSortKey(6.0),
          container: true,
          explicitChildNodes: true,
          child: Column(
            key: V3LoanView.detailsSectionKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const V3Section(label: 'Details'),
              for (var i = 0; i < data.detailRows.length; i++)
                _buildDetailRow(
                  context: hostContext,
                  data: data,
                  spec: data.detailRows[i],
                  showSeparator: i < data.detailRows.length - 1,
                ),
              if (!data.isClosed) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: _V3LoanQuietArrowLink(
                    key: V3LoanView.closeEarlyLinkKey,
                    label: 'Close it early',
                    monoFigures: false,
                    onTap: () => _handleOpenCloseEarly(hostContext, data.loan),
                  ),
                ),
              ] else if (canReopenLoanClosedEarlyOnSameDay(
                subscription: resolvedSub,
                now: now,
                timeZoneOffset: tzOffset,
              )) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: _V3LoanQuietArrowLink(
                    key: V3LoanView.reopenButtonKey,
                    label: 'Reopen',
                    monoFigures: false,
                    onTap: () =>
                        _handleReopenClosedLoan(hostContext, resolvedSub!),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (data.actionDueOn != null) ...[
          const SizedBox(height: V3Space.pageMargin),
          // NO-FRAME: Mark as paid and Skip this month on a loan (V3.16b),
          // built from the bill sheet (V3.16a); side by side, stacked at
          // large text.
          Semantics(
            sortKey: const OrdinalSortKey(7.0),
            container: true,
            explicitChildNodes: true,
            child: _LoanActionPair(
              markPaid: V3Button.primary(
                key: V3LoanView.markPaidKey,
                label: 'Mark as paid',
                semanticLabel: 'Mark ${data.loan.subscription.name} as paid',
                expand: true,
                onPressed: () => unawaited(
                  _handleMarkPaid(
                    hostContext,
                    loan: data.loan,
                    dueOn: data.actionDueOn!,
                  ),
                ),
              ),
              skip: V3Button.secondary(
                key: V3LoanView.skipKey,
                label: 'Skip this month',
                semanticLabel:
                    'Skip ${data.loan.subscription.name} for '
                    '${fullSpendMonthName(parseCommitmentDateKey(data.actionDueOn!).month)}',
                expand: true,
                onPressed: () => unawaited(
                  _handleSkip(
                    hostContext,
                    loan: data.loan,
                    dueOn: data.actionDueOn!,
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

class _LoanActionPair extends StatelessWidget {
  final Widget markPaid;
  final Widget skip;

  const _LoanActionPair({required this.markPaid, required this.skip});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [markPaid, const SizedBox(height: V3Space.sm), skip],
      );
    }
    return Row(
      children: [
        Expanded(child: markPaid),
        const SizedBox(width: V3Space.sm),
        Expanded(child: skip),
      ],
    );
  }
}

// =============================================================================
// 2. MISSED-EMI CARD ON TOP (`486:21230`, `V3.4g` item 5)
// =============================================================================

class _V3LoanMissedCard extends StatelessWidget {
  static const double _kButtonHitOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final String title;
  final String subline;
  final int additionalCount;
  final String loanName;
  final VoidCallback onMarkPaid;
  final VoidCallback onSkip;
  final String skipMonthName;
  final VoidCallback onRemindTonight;

  const _V3LoanMissedCard({
    super.key,
    required this.title,
    required this.subline,
    required this.additionalCount,
    required this.loanName,
    required this.onMarkPaid,
    required this.onSkip,
    required this.skipMonthName,
    required this.onRemindTonight,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final boldText = MediaQuery.boldTextOf(context);
    final indentButtons = textScale <= 1.2 && viewportWidth >= 360.0;

    final fullTitle = additionalCount > 0
        ? '$title · +$additionalCount more'
        : title;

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
              label: '$fullTitle. $subline',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: V3Space.xxs),
                    child: CustomPaint(
                      size: Size.square(V3Size.avatarSmall),
                      painter: _DashedBurntCirclePainter(),
                    ),
                  ),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        V3InlineMonoText(
                          text: fullTitle,
                          proseStyle: V3Text.rowTitle
                              .copyWith(color: V3Colors.ink)
                              .withBoldText(boldText),
                          monoStyle: V3Text.monoAmount
                              .copyWith(color: V3Colors.ink)
                              .withBoldText(boldText),
                        ),
                        const SizedBox(height: V3Space.xxs),
                        V3InlineMonoText(
                          text: subline,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: V3Text.secondary.copyWith(
                            fontFamily: V3Text.monoFamily,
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
            const SizedBox(height: V3Space.cardPadding - _kButtonHitOverhang),
            Padding(
              padding: EdgeInsets.only(
                left: indentButtons
                    ? V3Size.avatarSmall + V3Space.gridGap
                    : 0.0,
              ),
              child: Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  V3Button.primary(
                    key: V3LoanView.missedMarkPaidButtonKey,
                    label: 'Mark it paid',
                    semanticLabel: 'Mark $loanName paid',
                    size: V3ButtonSize.small,
                    onPressed: onMarkPaid,
                  ),
                  // NO-FRAME: a third button on the missed EMI card (V3.16b).
                  // V3.16b: Skip this month beside Mark it paid.
                  V3Button.secondary(
                    key: V3LoanView.missedSkipButtonKey,
                    label: 'Skip this month',
                    semanticLabel: 'Skip $loanName for $skipMonthName',
                    size: V3ButtonSize.small,
                    outlined: true,
                    onPressed: onSkip,
                  ),
                  V3Button.secondary(
                    key: V3LoanView.missedRemindTonightButtonKey,
                    label: 'Remind me tonight',
                    semanticLabel: 'Remind me tonight about $loanName',
                    size: V3ButtonSize.small,
                    outlined: true,
                    onPressed: onRemindTonight,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBurntCirclePainter extends CustomPainter {
  const _DashedBurntCirclePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (math.min(size.width, size.height) - V3Size.iconStroke) / 2;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = V3Colors.burnt
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3Size.iconStroke
      ..strokeCap = StrokeCap.round;

    const segments = 12;
    const sweep = (2 * math.pi / segments) * 0.52;
    final step = 2 * math.pi / segments;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < segments; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBurntCirclePainter oldDelegate) => false;
}

// =============================================================================
// 3. HERO EMI BLOCK & PROGRESS BAR (`486:19282` .. `486:19366`)
// =============================================================================

class _V3LoanHeroBlock extends StatelessWidget {
  final V3LoanPageViewData data;

  const _V3LoanHeroBlock({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);
    final capsStyle = V3Text.tinyCaps
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final monoCapsNumStyle = V3Text.monoCaps
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
        .withBoldText(boldText);

    final paidProgressWidget = Text.rich(
      key: V3LoanView.paidProgressCapsKey,
      TextSpan(
        children: [
          TextSpan(
            text: '${data.loan.paidInstallments}',
            style: monoCapsNumStyle,
          ),
          TextSpan(text: ' OF ', style: capsStyle),
          TextSpan(
            text: '${data.loan.totalInstallments}',
            style: monoCapsNumStyle,
          ),
          TextSpan(text: ' PAID', style: capsStyle),
        ],
      ),
    );

    final Widget sublineWidget;
    if (data.isClosed) {
      sublineWidget = Row(
        key: V3LoanView.heroSublineKey,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Icons.of(
            V3IconKey.tick,
            size: V3Size.chevron,
            color: V3Colors.goodTextOnBg,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.navPadding),
          Flexible(
            child: Text(
              data.heroSubline,
              style: V3Text.cardTitle.copyWith(
                fontWeight: FontWeight.w600,
                color: V3Colors.goodTextOnBg,
              ),
            ),
          ),
        ],
      );
    } else {
      sublineWidget = V3InlineMonoText(
        key: V3LoanView.heroSublineKey,
        text: data.heroSubline,
        proseStyle: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.graphite,
        ),
        monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
      );
    }

    final emiSpoken = formatCoveCurrency(
      data.loan.installmentAmount,
      data.currencySymbol,
      compact: false,
    );
    final heroSummaryLabel =
        'Every month $emiSpoken, ${data.loan.paidInstallments} of '
        '${data.loan.totalInstallments} paid. ${data.heroSubline}'
        '${data.skippedLine == null ? '' : ' ${data.skippedLine}'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: heroSummaryLabel,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoveReflowRow(
                allowStack: textScale > 1.35,
                trailingGap: V3Space.sm,
                stackGap: V3Space.xxs,
                body: Text('EVERY MONTH', style: capsStyle),
                trailing: paidProgressWidget,
              ),
              const SizedBox(height: V3Space.sheetTopPadding),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: V3MonoFloorBox.figureOnly(
                  child: CoveAmount(
                    key: V3LoanView.heroAmountKey,
                    amount: data.loan.installmentAmount,
                    symbol: data.currencySymbol,
                    compact: false,
                    style: V3Text.monoAmountInput,
                    color: V3Colors.ink,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.navPadding),
              sublineWidget,
              // NO-FRAME: the skipped line (V3.16b, words PROPOSED).
              if (data.skippedLine != null) ...[
                const SizedBox(height: V3Space.xxs),
                Text(
                  data.skippedLine!,
                  key: V3LoanView.skippedLineKey,
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: V3Space.lg),
        V3LoanEmiTickBar(
          key: V3LoanView.tickBarKey,
          totalCount: data.totalTicks,
          paidCount: data.paidTicks,
          missedCount: data.missedTicks,
          startLabel: data.startMonthCaps,
          endLabel: data.endMonthCaps,
        ),
        const SizedBox(height: V3Space.sm),
        CoveReflowRow(
          allowStack: textScale > 1.35,
          trailingGap: V3Space.sm,
          stackGap: V3Space.xxs,
          body: Text(
            data.startMonthCaps,
            key: V3LoanView.startMonthLabelKey,
            style: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          trailing: Text(
            data.endMonthCaps,
            key: V3LoanView.endMonthLabelKey,
            style: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final stackStats = textScale > 1.3 || constraints.maxWidth < 280.0;
            final leftStat = _V3LoanDebtStatTile(
              key: V3LoanView.statLeftToPayKey,
              label: 'LEFT TO PAY',
              uppercaseLabel: true,
              amount: data.loan.leftToPay,
              currencySymbol: data.currencySymbol,
            );
            final paidStat = _V3LoanDebtStatTile(
              key: V3LoanView.statPaidSoFarKey,
              label: 'Paid so far',
              uppercaseLabel: false,
              amount: data.loan.paidSoFar,
              currencySymbol: data.currencySymbol,
            );
            if (stackStats) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftStat,
                  const SizedBox(height: V3Space.gridGap),
                  paidStat,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: leftStat),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: paidStat),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _V3LoanDebtStatTile extends StatelessWidget {
  final String label;
  final bool uppercaseLabel;
  final double amount;
  final String currencySymbol;

  const _V3LoanDebtStatTile({
    super.key,
    required this.label,
    required this.uppercaseLabel,
    required this.amount,
    required this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    final spokenAmount = formatCoveCurrency(
      amount,
      currencySymbol,
      compact: false,
    );
    final labelStyle = uppercaseLabel
        ? V3Text.tinyCaps.copyWith(color: V3Colors.graphite)
        : V3Text.small.copyWith(
            fontWeight: FontWeight.w700,
            color: V3Colors.graphite,
          );

    return Semantics(
      container: true,
      label: '$label $spokenAmount',
      excludeSemantics: true,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
          ),
        ),
        padding: const EdgeInsets.only(top: V3Space.gridGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: V3Space.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CoveAmount(
                amount: amount,
                symbol: currencySymbol,
                compact: false,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `28dp` full-width one-line-per-EMI progress bar (`486:19291`, `486:21250`):
/// - Paid ticks in [V3Colors.good] (`#56933A`).
/// - Missed ticks in [V3Colors.burnt] (`#B3430F`).
/// - Remaining ticks in [V3Colors.ghost] (`#BEBEBB`).
class V3LoanEmiTickBar extends StatelessWidget {
  final int totalCount;
  final int paidCount;
  final int missedCount;
  final String startLabel;
  final String endLabel;

  const V3LoanEmiTickBar({
    super.key,
    required this.totalCount,
    required this.paidCount,
    required this.missedCount,
    required this.startLabel,
    required this.endLabel,
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = math.max(1, totalCount);
    final safePaid = paidCount.clamp(0, safeTotal);
    final safeMissed = missedCount.clamp(0, safeTotal - safePaid);
    final leftCount = safeTotal - safePaid - safeMissed;
    final targetShare = safePaid / safeTotal;

    final missedPhrase = safeMissed > 0 ? ', $safeMissed missed' : '';
    final semanticSummary =
        '$safePaid of $safeTotal EMIs paid$missedPhrase, $leftCount left, '
        'from $startLabel to $endLabel';

    return Semantics(
      container: true,
      label: semanticSummary,
      excludeSemantics: true,
      child: V3ChartTween(
        target: targetShare,
        builder: (context, animatedShare) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              // Keep at least `2.5dp` clear gap between `1.5dp` strokes so
              // long 180-360 month tenures never merge into a solid block,
              // while `<= 88` EMIs (`24`, `48`, `60`) draw 1-line-per-EMI.
              final maxReadable = math.max(
                12,
                ((width + 2.5) / (V3Size.iconStroke + 2.5)).floor(),
              );
              final displayTotal = math.min(safeTotal, maxReadable);
              final int displayPaid;
              final int displayMissed;
              if (displayTotal == safeTotal) {
                displayPaid = safePaid;
                displayMissed = safeMissed;
              } else {
                displayPaid = (displayTotal * (safePaid / safeTotal)).round();
                displayMissed = safeMissed > 0
                    ? math
                          .max(
                            1,
                            (displayTotal * (safeMissed / safeTotal)).round(),
                          )
                          .clamp(0, math.max(0, displayTotal - displayPaid))
                    : 0;
              }

              return CustomPaint(
                size: Size(width, V3Size.avatar),
                painter: _V3LoanEmiTickBarPainter(
                  totalTicks: displayTotal,
                  paidTicks: displayPaid,
                  missedTicks: displayMissed,
                  animatedPaidShare: animatedShare,
                  targetPaidShare: targetShare,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _V3LoanEmiTickBarPainter extends CustomPainter {
  final int totalTicks;
  final int paidTicks;
  final int missedTicks;
  final double animatedPaidShare;
  final double targetPaidShare;

  const _V3LoanEmiTickBarPainter({
    required this.totalTicks,
    required this.paidTicks,
    required this.missedTicks,
    required this.animatedPaidShare,
    required this.targetPaidShare,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (totalTicks <= 0 || size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.iconStroke;
    final pitch = totalTicks > 1
        ? (size.width - strokeW) / (totalTicks - 1)
        : 0.0;

    final paidPaint = Paint()
      ..color = V3Colors.good
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;
    final missedPaint = Paint()
      ..color = V3Colors.burnt
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;
    final leftPaint = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;

    final isSettled = (animatedPaidShare - targetPaidShare).abs() < 1e-4;
    final animPaidCount = isSettled
        ? paidTicks
        : (totalTicks * animatedPaidShare).round().clamp(0, paidTicks);

    for (var i = 0; i < totalTicks; i++) {
      final x = totalTicks == 1 ? size.width / 2 : strokeW / 2 + i * pitch;
      final Paint paint;
      if (i < animPaidCount) {
        paint = paidPaint;
      } else if (i >= paidTicks && i < paidTicks + missedTicks) {
        paint = missedPaint;
      } else {
        paint = leftPaint;
      }
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _V3LoanEmiTickBarPainter oldDelegate) {
    return oldDelegate.totalTicks != totalTicks ||
        oldDelegate.paidTicks != paidTicks ||
        oldDelegate.missedTicks != missedTicks ||
        oldDelegate.animatedPaidShare != animatedPaidShare ||
        oldDelegate.targetPaidShare != targetPaidShare;
  }
}

// =============================================================================
// 4. NEXT EMI SECTION (`486:19367`, `V3.4g` item 2)
// =============================================================================

class _V3LoanNextEmiSection extends StatelessWidget {
  final V3LoanNextEmiData nextEmi;
  final VoidCallback onMarkPaidEarly;

  const _V3LoanNextEmiSection({
    super.key,
    required this.nextEmi,
    required this.onMarkPaidEarly,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Next EMI',
          trailing: V3InlineMonoText(
            key: V3LoanView.nextEmiCountdownKey,
            text: nextEmi.countdownLabel,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Semantics(
          container: true,
          label: '${nextEmi.dateLabel}. ${nextEmi.reminderLabel}',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                V3InlineMonoText(
                  key: V3LoanView.nextEmiDateKey,
                  text: nextEmi.dateLabel,
                  proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
                const SizedBox(height: V3Space.xxs),
                V3InlineMonoText(
                  key: V3LoanView.nextEmiReminderKey,
                  text: nextEmi.reminderLabel,
                  proseStyle: V3Text.secondary.copyWith(
                    color: V3Colors.graphite,
                  ),
                  monoStyle: V3Text.secondary.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (nextEmi.styleLine != null) ...[
          V3InlineMonoText(
            key: V3LoanView.nextEmiStyleLineKey,
            text: nextEmi.styleLine!,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: _V3LoanQuietArrowLink(
            key: V3LoanView.markPaidEarlyLinkKey,
            label: 'Paid already? Mark it paid',
            monoFigures: false,
            onTap: onMarkPaidEarly,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 5. PAID SECTION (`486:19378`, `486:21324`, `V3.4g` items 3 & 5)
// =============================================================================

class _V3LoanPaidSection extends StatelessWidget {
  final V3LoanPageViewData data;
  final VoidCallback? onTapAllEmis;
  final ValueChanged<V3LoanHistoryRow>? onTapMissedRow;

  const _V3LoanPaidSection({
    super.key,
    required this.data,
    required this.onTapAllEmis,
    required this.onTapMissedRow,
  });

  @override
  Widget build(BuildContext context) {
    final rows = data.previewHistoryRows;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Paid',
          trailing: Text(
            'Newest first',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Text(
              'No EMIs paid yet.',
              style: V3Text.secondary.copyWith(color: V3Colors.midText),
            ),
          )
        else
          for (var i = 0; i < rows.length; i++)
            _buildHistoryRow(context, rows[i], isLast: i == rows.length - 1),
        if (data.allEmisLinkLabel != null && onTapAllEmis != null)
          Align(
            alignment: Alignment.centerRight,
            child: _V3LoanQuietArrowLink(
              key: V3LoanView.allEmisLinkKey,
              label: data.allEmisLinkLabel!,
              monoFigures: true,
              onTap: onTapAllEmis!,
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryRow(
    BuildContext context,
    V3LoanHistoryRow row, {
    required bool isLast,
  }) {
    final isScaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.0;
    final dateLabel = row.formatDateLabel();
    final statusColor = row.isMissed ? V3Colors.burnt : V3Colors.goodTextOnBg;
    final tapCallback = (row.isMissed && onTapMissedRow != null)
        ? () => onTapMissedRow!(row)
        : null;

    final leftWidget = V3InlineMonoText(
      text: dateLabel,
      proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
    );
    final rightWidget = Text(
      row.statusLabel,
      style: V3Text.secondary.copyWith(color: statusColor),
    );

    final rowLayout = isScaled
        ? CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: leftWidget,
            trailing: rightWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: leftWidget),
              const SizedBox(width: V3Space.gridGap),
              rightWidget,
            ],
          );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Align(alignment: Alignment.centerLeft, child: rowLayout),
          ),
        ),
        if (!isLast) Container(height: V3Size.hairline, color: V3Colors.line),
      ],
    );

    if (tapCallback == null) {
      return Semantics(
        key: V3LoanView.historyRowKey(row.dueOn),
        container: true,
        label: '$dateLabel, ${row.statusLabel}',
        excludeSemantics: true,
        child: content,
      );
    }

    return Semantics(
      key: V3LoanView.historyRowKey(row.dueOn),
      container: true,
      button: true,
      enabled: true,
      onTap: tapCallback,
      label: '$dateLabel, ${row.statusLabel}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tapCallback,
        child: content,
      ),
    );
  }
}

// =============================================================================
// 6. QUIET IN-APP ARROW LINK (`486:8135` `CTA / Link`)
// =============================================================================

class _V3LoanQuietArrowLink extends StatelessWidget {
  final String label;
  final bool monoFigures;
  final VoidCallback onTap;

  const _V3LoanQuietArrowLink({
    super.key,
    required this.label,
    required this.monoFigures,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    final textStyle = V3Text.pill.copyWith(color: V3Colors.midText);

    return Transform.translate(
      offset: const Offset(V3Space.xs, 0),
      child: Semantics(
        container: true,
        button: true,
        enabled: true,
        label: label,
        onTap: onTap,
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
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: monoFigures
                          ? V3InlineMonoText(
                              text: label,
                              proseStyle: textStyle,
                              monoStyle: textStyle.copyWith(
                                fontFamily: V3Text.monoFamily,
                                fontWeight: FontWeight.w400,
                              ),
                            )
                          : Text(label, style: textStyle),
                    ),
                    const SizedBox(width: V3Space.xs),
                    V3Icons.of(
                      V3IconKey.arrowRight,
                      size: V3Size.linkArrow,
                      color: V3Colors.midText,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
