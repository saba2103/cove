import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_account_chips.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/bills_celebration_maths.dart';
import '../commitments/bills_maths.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/v3_did_you_pay_sheet.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../spends/spend_maths.dart';
import '../income/v3_income_pickers.dart'
    show
        V3IncomeActionRow,
        V3IncomeAmountField,
        V3IncomeUnderlineTextField;
import '../time/time_bought/time_bought_providers.dart';
import '../time/time_bought/time_bought_words.dart';
import '../time/routines/v3_routines_page.dart';
import '../time/time_bought/v3_time_bought_card.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import '../commitments/v3_who_pays_tiles.dart';
import 'bill_sheet_helpers.dart';
import 'v3_all_bills_paid_celebration.dart';
import '../pickers/v3_day_picker.dart';
import '../pickers/v3_row_pickers.dart';
import 'v3_bill_pickers.dart';
import '../view/partner_words.dart';

/// Optional pre-populated draft for [V3BillSheet] in Add mode (used by golden
/// fixtures and deterministic widget tests; [openAddBill] leaves [rawAmount]
/// and [name] empty by default so an untouched sheet closes without prompting
/// `"Discard this?"`).
@immutable
class V3AddBillDraft {
  final String name;
  final String rawAmount;
  final String? category;
  final V3BillCycle cycle;
  final int dueDay;
  final bool lastDay;
  final int annualMonth;
  final CommitmentMarkedHow markedHow;
  final String? accountRef;
  final CommitmentWhoPays? whoPays;
  final CommitmentCustomSplit? customSplit;
  final int remindDaysBefore;
  final bool isPrivate;

  const V3AddBillDraft({
    this.name = '',
    this.rawAmount = '',
    this.category,
    this.cycle = V3BillCycle.monthly,
    this.dueDay = 5,
    this.lastDay = false,
    this.annualMonth = 3,
    this.markedHow = CommitmentMarkedHow.manual,
    this.accountRef,
    this.whoPays,
    this.customSplit,
    this.remindDaysBefore = 2,
    this.isPrivate = false,
  });
}

extension _FindBillShellState on BuildContext {
  V3BillSheetShellState? findBillShellState() {
    V3BillSheetShellState? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is V3BillSheetShellState) {
        found = element.state as V3BillSheetShellState;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

Widget _buildBillModalBackdrop({
  required BuildContext dialogContext,
  required Widget sheet,
  required String scrimKeyName,
}) {
  return Stack(
    fit: StackFit.expand,
    children: [
      GestureDetector(
        key: ValueKey<String>(scrimKeyName),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final shellState = dialogContext.findBillShellState();
          if (shellState != null) {
            shellState.requestClose();
          } else {
            Navigator.of(dialogContext).pop();
          }
        },
        child: const SizedBox.expand(),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: sheet,
      ),
    ],
  );
}

({
  bool hasPartner,
  String partnerName,
  String currencyCode,
  String currencySymbol,
}) _resolveBillHouseholdContext(WidgetRef ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner =
      ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
  final partnerProfile = ref.watch(partnerProfileProvider);
  final headerPartner = header.partner?.name.trim() ?? '';
  final profilePartner = partnerNameOf(partnerProfile.displayName);
  final partnerName = headerPartner.isNotEmpty
      ? headerPartner
      : (profilePartner.isNotEmpty ? profilePartner : kYourPartner);

  final prefCurrency = ref.watch(currencyPreferenceProvider);
  final homeCurrency = ref.watch(activeHomeProvider).value?.currency;
  final currencyCode =
      (homeCurrency != null && homeCurrency.trim().isNotEmpty)
          ? homeCurrency.trim()
          : prefCurrency.code;

  return (
    hasPartner: hasPartner,
    partnerName: partnerName,
    currencyCode: currencyCode,
    currencySymbol: prefCurrency.symbol,
  );
}

// =============================================================================
// ENTRY POINTS (`V3.4d` item 6 — called by Bills page, Money Day-one & Home)
// =============================================================================

/// Opens the Cove v3 **New monthly bill / New subscription** sheet (`V3.4d`
/// item 6).
///
/// Do **not** add Bills or Subscriptions to the `+` picker (`Spend / Saving /
/// Plan / To-do`); `V3BillsPage`, `V3MoneyPage` Day-one (`"Add your bills"`),
/// and Home's `V3BillsWidget` empty state invoke [openAddBill] directly.
///
/// Resolves to the created `subscriptionId` when saved, or `null` when
/// dismissed.
Future<String?> openAddBill(
  BuildContext context, {
  CommitmentKind kind = CommitmentKind.bill,
  V3AddBillDraft? initialDraft,
  bool isPrivate = false,
  V3ToastHostState? toastHost,
}) {
  final resolvedKind = kind == CommitmentKind.subscription
      ? CommitmentKind.subscription
      : CommitmentKind.bill;
  return V3BillSheet.showAdd(
    context: context,
    initialKind: resolvedKind,
    initialDraft: initialDraft,
    isPrivate: isPrivate,
    toastHost: toastHost,
  );
}

/// Opens the Cove v3 **Edit monthly bill / Edit subscription** sheet for [id]
/// (`V3.4d` items 4 & 6).
///
/// Resolves to `true` when changes are saved, the commitment is marked paid,
/// or the commitment is stopped/cancelled; `false` when dismissed or not found.
Future<bool> openEditBill(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);

  LocalSubscription? target;
  final filtered = container.read(v3FilteredSubscriptionsProvider);
  for (final item in filtered) {
    if (item.id == id) {
      target = item;
      break;
    }
  }
  if (target == null) {
    final streamSubs = container.read(activeHomeSubscriptionsProvider).value;
    if (streamSubs != null) {
      for (final item in streamSubs) {
        if (item.id == id) {
          target = item;
          break;
        }
      }
    }
  }
  if (target == null) {
    try {
      final db = container.read(appDatabaseProvider);
      target = await db.getSubscriptionById(id);
    } catch (_) {
      // Isolated provider-override fixtures without an open SQLite database
      // resolve through `v3FilteredSubscriptionsProvider`.
    }
  }

  if (target == null || !context.mounted) {
    return false;
  }

  return V3BillSheet.showEdit(
    context: context,
    subscription: target,
    toastHost: resolvedHost,
  );
}

/// Mark it paid / Mark as paid for a bill or subscription: marks the cycle
/// (the missed one first), cancels its reminders, shows the toast with Undo,
/// runs [close], then the month's "Every bill is paid" celebration once
/// (`V3.4k`). Used by the bill's view (V3.14d) and the old Edit form.
Future<void> markBillPaidWithToast(
  BuildContext context,
  WidgetRef ref, {
  required LocalSubscription subscription,
  required DateTime now,
  required Duration? timeZoneOffset,
  required String currencySymbol,
  required VoidCallback close,
  double? amount,
  V3ToastHostState? toastHost,
}) async {
  final existing = subscription;
  final ctrl = ref.read(commitmentsControllerProvider);
  final payments = ref.read(v3FilteredCommitmentPaymentsProvider);
  final homeCreatorId = ref.read(v3SafeActiveHomeCreatorIdProvider);
  final evaluated = evaluateSingleCommitmentDue(
    subscription: existing,
    now: now,
    payments: payments,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );
  final targetDueOn = evaluated.where((i) => i.isMissed).firstOrNull?.dueOn ??
      evaluated.firstOrNull?.dueOn;
  final effectiveAmount = amount ?? existing.amount;
  final result = await ctrl.markCommitmentPaid(
    id: existing.id,
    dueOn: targetDueOn,
    amount: effectiveAmount,
    nowOverride: now,
  );

  if (result.dueOn != null) {
    try {
      await ref
          .read(notificationServiceProvider)
          .cancelCommitmentRemindersForCycle(
            subscriptionId: existing.id,
            dueOn: result.dueOn!,
          );
    } catch (_) {}
  }

  final toastMessage = await computePostMarkCommitmentToastMessage(
    ref: ref,
    now: now,
    timeZoneOffset: timeZoneOffset,
    markedSubscription: existing,
    mutation: result,
    paidAmount: effectiveAmount,
    currencySymbol: currencySymbol,
  );

  if (!context.mounted) return;
  showV3BillToast(
    context: context,
    toastHost: toastHost,
    message: toastMessage,
    onUndo: () {
      unawaited(result.undo());
    },
  );
  final rootContext = Navigator.of(context).context;
  final container = ProviderScope.containerOf(context, listen: false);
  close();

  // The month's last bill: "Every bill is paid", once, one celebration at
  // a time (`V3.4k` item 1). The Saved toast was hidden behind the page, so
  // it is shown again (with its Undo) once the page is dismissed.
  if (rootContext.mounted) {
    unawaited(() async {
      final celebrated =
          await V3BillsCelebrationPresenter.presentAfterBillsPaid(
        context: rootContext,
        container: container,
        marks: <BillPaidMark>[
          (
            subscriptionId: existing.id,
            dueOn: result.dueOn ?? targetDueOn,
          ),
        ],
      );
      if (!celebrated || !rootContext.mounted) return;
      showV3BillToast(
        context: rootContext,
        toastHost: toastHost,
        message: toastMessage,
        onUndo: () {
          unawaited(result.undo());
        },
      );
    }());
  }
}


/// "Skipped for October" (prototype `wave6.js` `ACT.skipBill`).
String formatBillSkipToast(String dueOn) =>
    'Skipped for ${fullSpendMonthName(parseCommitmentDateKey(dueOn).month)}';

/// The month Skip this month acts on: [dueOn] when given, else the oldest
/// missed one, else the one due next (the same pick as Mark as paid).
String? resolveBillActionDueOn(
  WidgetRef ref, {
  required LocalSubscription subscription,
  required DateTime now,
  String? dueOn,
}) {
  if (dueOn != null) return dueOn;
  final evaluated = evaluateSingleCommitmentDue(
    subscription: subscription,
    now: now,
    payments: ref.read(v3FilteredCommitmentPaymentsProvider),
    timeZoneOffset: ref.read(homeTimeZoneOffsetProvider),
    homeCreatorId: ref.read(v3SafeActiveHomeCreatorIdProvider),
  );
  return evaluated.where((i) => i.isMissed).firstOrNull?.dueOn ??
      evaluated.firstOrNull?.dueOn;
}

/// Skip this month for a bill or subscription (`V3.16a`, change 21): writes
/// the skipped month (the next due date moves on), cancels that month's
/// reminders, shows `Skipped for <Month>` with Undo, then runs [close]. No
/// confirm: it is undoable.
Future<void> skipBillMonthWithToast(
  BuildContext context,
  WidgetRef ref, {
  required LocalSubscription subscription,
  required DateTime now,
  String? dueOn,
  VoidCallback? close,
  V3ToastHostState? toastHost,
}) async {
  final target = resolveBillActionDueOn(
    ref,
    subscription: subscription,
    now: now,
    dueOn: dueOn,
  );
  final notifications = ref.read(notificationServiceProvider);
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final result = await ref
      .read(commitmentsControllerProvider)
      .skipCommitmentMonth(id: subscription.id, dueOn: target, nowOverride: now);
  final skippedOn = result.dueOn ?? target;
  if (skippedOn != null) {
    try {
      await notifications.cancelCommitmentRemindersForCycle(
        subscriptionId: subscription.id,
        dueOn: skippedOn,
      );
    } catch (_) {}
    showV3BillToast(
      context: context.mounted ? context : null,
      toastHost: host,
      message: formatBillSkipToast(skippedOn),
      onUndo: () => unawaited(result.undo()),
    );
  }
  if (context.mounted) close?.call();
}

// =============================================================================
// ADD & EDIT BILL / SUBSCRIPTION SHEET (`V3.4d` items 1–5)
// =============================================================================

/// Cove v3 **Add / Edit monthly bill & subscription** bottom sheet (`V3.4d`;
/// Figma `486:16384`, `486:16481`, `486:16577`, `486:16630`):
///
/// - **Add Monthly bill (`486:16384`)**: top-right `"Monthly bill / Subscription"`
///   switch, `"New monthly bill"`, `"Add it once. Cove reminds you before it’s due."`,
///   `NAME` (optional, defaults to category), `EVERY MONTH` amount, `CATEGORY`
///   (`Rent`, `Home`, `Internet`, `Phone`, `Car`, `Insurance`, `+ New`; never
///   seeding `"Lyla & Cabo"`), `Due on` (`1..31` / `Last day`), `HOW IT’S PAID`
///   (`Autopay` / `I pay it`), `Who pays` (`You` / `<Partner>` / `Both, ₹750 each`
///   or custom split), `Remind me` (`0..7`), live `"First due ..."` helper,
///   `"Save bill"`.
/// - **Add Subscription (`486:16481` & `486:16630`)**: `"New subscription"`,
///   `AMOUNT`, `CATEGORY` (`Streaming`, `Music`, `Cloud`, `Software`,
///   `Shopping`, `Fitness`, `+ New`), `Repeats` (`Every month` .. `Every year`
///   via [V3HowOftenSheet]), `Due on`, `HOW IT’S PAID`, `Who pays`, `Remind me`,
///   live helper (including yearly monthly set-aside `"Renews Mon 15 Mar 2027.
///   Put aside ₹125 a month and it’s ready."`), `"Save subscription"`.
/// - **`"PAID WITH"` (`V3.5d` item 1)**: [V3AccountChips] writing to
///   `LocalSubscriptions.accountRef` (`AccountChipPlace.autoBill` showing bank
///   accounts only when `Autopay` is selected; `AccountChipPlace.manualBill`
///   showing cards and bank accounts when `I pay it` is selected, plus trailing
///   `"+ Add account"`).
/// - **Edit (`V3.4d` item 4 & `V3.5d` item 1)**: prefilled fields (including
///   `accountRef`, editable and clearable) with `"Save changes"`,
///   `"Mark it paid"` (`CommitmentsController.markCommitmentPaid` + `"Saved.
///   ₹X left this month · Undo"`), `"Stop this bill"` or `"Cancel subscription"`
///   (Rule 6 confirmation + Undo toast), and a `Price` readout when
///   [computeSubscriptionPriceChange] is active.
class V3BillSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_bill_sheet');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_bill_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_bill_subtitle');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_bill_name_input');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_bill_amount_input');
  static const ValueKey<String> repeatsRowKey =
      ValueKey<String>('v3_bill_repeats_row');
  static const ValueKey<String> dueOnRowKey =
      ValueKey<String>('v3_bill_due_on_row');
  static const ValueKey<String> autopayChipKey =
      ValueKey<String>('v3_bill_how_autopay');
  static const ValueKey<String> manualPayChipKey =
      ValueKey<String>('v3_bill_how_manual');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_bill_account_chips');
  static const ValueKey<String> openLinkedAccountRowKey =
      ValueKey<String>('v3_bill_open_linked_account_row');
  /// The WHO PAYS section (`V3.15c`).
  static const ValueKey<String> whoPaysRowKey = V3WhoPaysKeys.section;
  static const ValueKey<String> remindMeRowKey =
      ValueKey<String>('v3_bill_remind_me_row');
  static const ValueKey<String> priceChangeRowKey =
      ValueKey<String>('v3_bill_price_change_row');
  static const ValueKey<String> helperLineKey =
      ValueKey<String>('v3_bill_helper_line');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_bill_save_button');
  static const ValueKey<String> markPaidButtonKey =
      ValueKey<String>('v3_bill_mark_paid_button');
  static const ValueKey<String> stopButtonKey =
      ValueKey<String>('v3_bill_stop_button');

  /// "Delete this bill" / "Delete this subscription" (Figma 692:20082),
  /// under the ink Stop / Cancel link (change 49).
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_bill_delete_button');

  final CommitmentKind initialKind;
  final V3AddBillDraft? initialDraft;
  final LocalSubscription? existingSubscription;
  final bool isPrivate;
  final V3ToastHostState? toastHost;
  final ValueChanged<String?>? onAddCompleted;
  final ValueChanged<bool>? onEditCompleted;

  /// Set when the Edit form lives inside the bill's item sheet (V3.14d): the
  /// shell, the big title, the kind label and the bottom Save go; the bar's
  /// Save saves and lands on the view. Mark it paid lives on the view.
  final V3ItemForm? form;

  const V3BillSheet({
    super.key,
    this.initialKind = CommitmentKind.bill,
    this.initialDraft,
    this.existingSubscription,
    this.isPrivate = false,
    this.toastHost,
    this.onAddCompleted,
    this.onEditCompleted,
    this.form,
  });

  bool get isEdit => existingSubscription != null;

  static Future<String?> showAdd({
    required BuildContext context,
    CommitmentKind initialKind = CommitmentKind.bill,
    V3AddBillDraft? initialDraft,
    bool isPrivate = false,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close new bill',
      builder: (dialogContext) => _buildBillModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_add_bill_scrim',
        sheet: V3BillSheet(
          initialKind: initialKind,
          initialDraft: initialDraft,
          isPrivate: isPrivate,
          toastHost: resolvedHost,
          onAddCompleted: (createdId) =>
              Navigator.of(dialogContext).pop(createdId),
        ),
      ),
    );
  }

  static Future<bool> showEdit({
    required BuildContext context,
    required LocalSubscription subscription,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close edit bill',
      builder: (dialogContext) => _buildBillModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_bill_scrim',
        sheet: V3BillSheet(
          existingSubscription: subscription,
          isPrivate: subscription.isPrivate,
          toastHost: resolvedHost,
          onEditCompleted: (changed) =>
              Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3BillSheet> createState() => _V3BillSheetState();
}

class _V3BillSheetState extends ConsumerState<V3BillSheet> {
  late CommitmentKind _kind;
  late String _billCategory;
  late String _subCategory;
  late V3BillCycle _cycle;
  late int _dueDay;
  late bool _lastDay;
  late int _annualMonth;
  late CommitmentMarkedHow _markedHow;
  String? _accountRef;
  CommitmentWhoPays? _whoPays;
  CommitmentCustomSplit? _customSplit;
  late int _remindDaysBefore;
  late bool _isPrivate;
  // V3.7j: "Buys time" and the typed hours a month.
  late bool _buysTime;
  late final TextEditingController _hoursController;
  late final FocusNode _hoursFocusNode;
  late bool _initialBuysTimeSnap;
  late String _initialHoursSnap;
  String _customCategoryTyping = '';
  bool _busy = false;

  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final FocusNode _nameFocusNode;
  late final FocusNode _amountFocusNode;

  // Baseline values captured at open time to determine `hasUnsavedInput`.
  late CommitmentKind _initialKindSnap;
  late String _initialNameSnap;
  late String _initialAmountSnap;
  late String _initialCategorySnap;
  late V3BillCycle _initialCycleSnap;
  late int _initialDueDaySnap;
  late bool _initialLastDaySnap;
  late int _initialAnnualMonthSnap;
  late CommitmentMarkedHow _initialMarkedHowSnap;
  String? _initialAccountRefSnap;
  CommitmentWhoPays? _initialWhoPaysSnap;
  CommitmentCustomSplit? _initialCustomSplitSnap;
  late int _initialRemindSnap;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _amountController = TextEditingController();
    _hoursController = TextEditingController();
    _hoursFocusNode = FocusNode();
    _applyInitialWidgetState();
    _nameFocusNode = FocusNode()..addListener(_onFocusChanged);
    _amountFocusNode = FocusNode()..addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant V3BillSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.existingSubscription?.id !=
            widget.existingSubscription?.id ||
        oldWidget.initialKind != widget.initialKind ||
        oldWidget.initialDraft != widget.initialDraft) {
      _applyInitialWidgetState();
    }
  }

  void _applyInitialWidgetState() {
    final existing = widget.existingSubscription;
    final draft = widget.initialDraft;

    if (existing != null) {
      final homeCreatorId = ref.read(v3SafeActiveHomeCreatorIdProvider);
      final resolvedKind = resolveEffectiveCommitmentKind(
            existing,
            homeCreatorId: homeCreatorId,
          ) ??
          CommitmentKind.bill;
      _kind = resolvedKind == CommitmentKind.subscription
          ? CommitmentKind.subscription
          : CommitmentKind.bill;

      final existingCat = existing.category?.trim() ?? '';
      if (_kind == CommitmentKind.subscription) {
        _subCategory = existingCat.isNotEmpty
            ? existingCat
            : kCanonicalSubscriptionCategories.first;
        _billCategory = kCanonicalBillCategories.first;
      } else {
        _billCategory =
            existingCat.isNotEmpty ? existingCat : kCanonicalBillCategories.first;
        _subCategory = kCanonicalSubscriptionCategories.first;
      }

      _cycle = V3BillCycle.fromWire(existing.billingCycle);
      final nextLocal = existing.nextBillingDate.toLocal();
      _dueDay = (existing.dueDay ?? nextLocal.day).clamp(1, 31);
      _lastDay = false;
      _annualMonth = nextLocal.month.clamp(1, 12);
      _markedHow = resolveEffectiveMarkedHow(existing);
      final rawAcc = existing.accountRef?.trim();
      _accountRef = (rawAcc != null && rawAcc.isNotEmpty) ? rawAcc : null;
      // The form speaks from the phone's side: "You" is the person holding
      // it (`V3.15a`).
      final viewerRole = ref.read(v3ViewerCommitmentRoleProvider);
      _whoPays = whoPaysForViewerRole(
        resolveEffectiveWhoPays(existing, homeCreatorId: homeCreatorId),
        viewerRole,
      );
      _customSplit = customSplitForViewerRole(
        CommitmentCustomSplit.tryDecode(existing.splitJson),
        viewerRole,
      );
      _remindDaysBefore = (existing.remindDaysBefore ?? 2).clamp(0, 7);
      _isPrivate = existing.isPrivate;

      _nameController.text = existing.name;
      _amountController.text = formatBillAmountForField(existing.amount);
      final minutes = cleanTimeBoughtMinutes(existing.timeBoughtMinutesPerMonth);
      _buysTime = minutes != null;
      _hoursController.text = minutes == null ? '' : '${(minutes / 60).round()}';
    } else {
      _kind = widget.initialKind == CommitmentKind.subscription
          ? CommitmentKind.subscription
          : CommitmentKind.bill;
      final draftCat = draft?.category?.trim() ?? '';
      _billCategory = (_kind == CommitmentKind.bill && draftCat.isNotEmpty)
          ? draftCat
          : kCanonicalBillCategories.first;
      _subCategory =
          (_kind == CommitmentKind.subscription && draftCat.isNotEmpty)
              ? draftCat
              : kCanonicalSubscriptionCategories.first;
      _cycle = draft?.cycle ?? V3BillCycle.monthly;
      _dueDay = (draft?.dueDay ?? 5).clamp(1, 31);
      _lastDay = draft?.lastDay ?? false;
      _annualMonth = (draft?.annualMonth ?? 3).clamp(1, 12);
      _markedHow = draft?.markedHow ?? CommitmentMarkedHow.manual;
      final draftAcc = draft?.accountRef?.trim();
      _accountRef = (draftAcc != null && draftAcc.isNotEmpty) ? draftAcc : null;
      _whoPays = draft?.whoPays;
      _customSplit = null;
      _remindDaysBefore = (draft?.remindDaysBefore ?? 2).clamp(0, 7);
      _isPrivate = draft?.isPrivate ?? widget.isPrivate;

      _nameController.text = draft?.name ?? '';
      _amountController.text =
          draft != null && draft.rawAmount.trim().isNotEmpty
              ? formatBillPrefillAmount(draft.rawAmount)
              : '';
      _buysTime = false;
      _hoursController.text = '';
    }
    _initialBuysTimeSnap = _buysTime;
    _initialHoursSnap = _hoursController.text.trim();

    _initialKindSnap = _kind;
    _initialNameSnap = _nameController.text.trim();
    _initialAmountSnap = _amountController.text.trim();
    _initialCategorySnap = _activeCategory;
    _initialCycleSnap = _effectiveCycle;
    _initialDueDaySnap = _dueDay;
    _initialLastDaySnap = _lastDay;
    _initialAnnualMonthSnap = _annualMonth;
    _initialMarkedHowSnap = _markedHow;
    _initialAccountRefSnap = _accountRef;
    _initialWhoPaysSnap = _whoPays;
    _initialCustomSplitSnap = _customSplit;
    _initialRemindSnap = _remindDaysBefore;
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _hoursController.dispose();
    _hoursFocusNode.dispose();
    _nameFocusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _amountFocusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  String get _activeCategory =>
      _kind == CommitmentKind.subscription ? _subCategory : _billCategory;

  bool get _showsRepeatsRow =>
      _kind == CommitmentKind.subscription ||
      (widget.isEdit && _cycle != V3BillCycle.monthly);

  V3BillCycle get _effectiveCycle =>
      _showsRepeatsRow ? _cycle : V3BillCycle.monthly;

  CommitmentWhoPays _effectiveWhoPays(bool hasPartner) {
    if (!hasPartner) return CommitmentWhoPays.you;
    return _whoPays ?? CommitmentWhoPays.both;
  }

  double? get _parsedAmount {
    final raw =
        _amountController.text.replaceAll(',', '').replaceAll('₹', '').trim();
    if (raw.isEmpty) return null;
    final val = double.tryParse(raw);
    if (val == null || !val.isFinite || val <= 0) return null;
    return val;
  }

  bool _computeHasUnsavedInput(bool hasPartner) {
    if (_customCategoryTyping.trim().isNotEmpty) return true;
    final curName = _nameController.text.trim();
    final curAmt = _amountController.text.trim();
    if (curName != _initialNameSnap) return true;
    if (curAmt != _initialAmountSnap) return true;
    if (_kind != _initialKindSnap) return true;
    if (_activeCategory != _initialCategorySnap) return true;
    if (_effectiveCycle != _initialCycleSnap) return true;
    if (_dueDay != _initialDueDaySnap) return true;
    if (_lastDay != _initialLastDaySnap) return true;
    if (_effectiveCycle.isAnnual && _annualMonth != _initialAnnualMonthSnap) {
      return true;
    }
    if (_markedHow != _initialMarkedHowSnap) return true;
    if (_accountRef != _initialAccountRefSnap) return true;
    final initWho = hasPartner
        ? (_initialWhoPaysSnap ?? CommitmentWhoPays.both)
        : CommitmentWhoPays.you;
    if (_effectiveWhoPays(hasPartner) != initWho) return true;
    if (_customSplit != _initialCustomSplitSnap) return true;
    if (_remindDaysBefore != _initialRemindSnap) return true;
    if (_buysTime != _initialBuysTimeSnap) return true;
    if (_buysTime && _hoursController.text.trim() != _initialHoursSnap) {
      return true;
    }
    return false;
  }

  /// The minutes a month to save: null when the bill buys no time.
  int? get _timeBoughtMinutes => buysTimeMinutes(
    on: _buysTime && canBuyTime(_kind),
    typed: _hoursController.text,
  );

  List<String> _buildCategories(List<String> persistedCustom) {
    final canonical = _kind == CommitmentKind.subscription
        ? kCanonicalSubscriptionCategories
        : kCanonicalBillCategories;
    final seen = <String>{for (final c in canonical) c.toLowerCase()};
    final merged = <String>[...canonical];
    for (final custom in persistedCustom) {
      final clean = custom.trim();
      if (clean.isEmpty) continue;
      // Never seed Figma's `"Lyla & Cabo"` placeholder unless explicitly added
      // by the user in this session.
      if (seen.add(clean.toLowerCase())) {
        merged.add(clean);
      }
    }
    final active = _activeCategory.trim();
    if (active.isNotEmpty && seen.add(active.toLowerCase())) {
      merged.add(active);
    }
    return merged;
  }

  void _handleSelectKind(CommitmentKind nextKind) {
    if (_kind == nextKind) return;
    setState(() {
      _kind = nextKind;
    });
  }

  void _handleSelectCategory(String cat) {
    setState(() {
      if (_kind == CommitmentKind.subscription) {
        _subCategory = cat;
      } else {
        _billCategory = cat;
      }
    });
  }

  Future<void> _handleAddCustomCategory(String label) async {
    final clean = label.trim();
    if (clean.isEmpty) return;
    setState(() {
      if (_kind == CommitmentKind.subscription) {
        _subCategory = clean;
      } else {
        _billCategory = clean;
      }
    });
    if (_kind == CommitmentKind.subscription) {
      await ref
          .read(customSubscriptionCategoriesProvider.notifier)
          .addCategory(clean);
    } else {
      await ref
          .read(customBillCategoriesProvider.notifier)
          .addCategory(clean);
    }
  }

  Future<void> _openRepeatsSheet(String currencySymbol, DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3HowOftenPicker(
      context,
      cycle: _effectiveCycle,
      annualMonth: _annualMonth,
      dueDay: _dueDay,
      lastDay: _lastDay,
      amount: _parsedAmount ?? 0.0,
      today: today,
      currencySymbol: currencySymbol,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _cycle = picked.cycle;
      _annualMonth = picked.annualMonth;
      if (_cycle.isAnnual && !_lastDay) {
        final maxDay = maxSelectableDaysInAnnualMonth(_annualMonth);
        if (_dueDay > maxDay) {
          _dueDay = maxDay;
        }
      }
    });
  }

  Future<void> _openDueOnSheet(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final cycle = _effectiveCycle;
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _dueDay,
      lastDay: _lastDay,
      today: today,
      yearlyMonth: cycle.isAnnual ? _annualMonth : null,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(() {
      _dueDay = picked.lastDay
          ? (cycle.isAnnual
                ? maxSelectableDaysInAnnualMonth(_annualMonth)
                : 31)
          : picked.day;
      _lastDay = picked.lastDay;
    });
  }

  Future<void> _openRemindMeSheet(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final cycle = _effectiveCycle;
    final picked = await showV3RemindDaysPicker(
      context,
      days: _remindDaysBefore,
      options: const [0, 1, 2, 3, 4, 5, 6, 7],
      nextDue: CommitmentsController.computeInitialNextBillingDate(
        anchorLocal: today,
        dueDay: _dueDay.clamp(1, 31),
        billingCycle: cycle.wireValue,
        annualMonth: cycle.isAnnual ? _annualMonth.clamp(1, 12) : null,
        lastDay: _lastDay,
      ),
    );
    if (!mounted || picked == null || picked.days == null) return;
    setState(() => _remindDaysBefore = picked.days!);
  }

  void _closeAdd([String? createdId]) {
    if (widget.onAddCompleted != null) {
      widget.onAddCompleted!(createdId);
    } else {
      Navigator.of(context).pop(createdId);
    }
  }

  void _closeEdit([bool changed = false, bool saved = false]) {
    final form = widget.form;
    if (form != null) {
      if (saved) {
        form.saved();
      } else {
        form.closeSheet();
      }
      return;
    }
    if (widget.onEditCompleted != null) {
      widget.onEditCompleted!(changed);
    } else {
      Navigator.of(context).pop(changed);
    }
  }

  Future<void> _handleSave({
    required DateTime now,
    required DateTime today,
    required bool hasPartner,
    required String currencyCode,
  }) async {
    if (_busy) return;
    final whoPays = _effectiveWhoPays(hasPartner);
    // V3.15c: Both is half each. Save clears a split saved before.
    final validation = validateV3BillForm(
      rawAmount: _amountController.text,
      rawName: _nameController.text,
      selectedCategory: _activeCategory,
      dueDay: _dueDay,
      remindDaysBefore: _remindDaysBefore,
      whoPays: whoPays,
      isCustomSplit: false,
    );
    if (!validation.isValid) return;

    final amount = validation.parsedAmount!;
    final resolvedName = validation.resolvedName;
    final effCycle = _effectiveCycle;
    final dueDay = _lastDay ? kCommitmentLastDayOfMonth : validation.clampedDueDay;

    String? effectiveAccountRef = _accountRef;
    if (effectiveAccountRef != null &&
        _markedHow == CommitmentMarkedHow.auto) {
      final rawAcc = ref.read(v3RawAccountByIdProvider(effectiveAccountRef));
      if (rawAcc != null &&
          AccountKind.tryFromWire(rawAcc.kind) == AccountKind.card) {
        effectiveAccountRef = null;
      }
    }

    setState(() => _busy = true);
    try {
      final ctrl = ref.read(commitmentsControllerProvider);
      if (widget.isEdit) {
        final existing = widget.existingSubscription!;
        DateTime? nextBillingOverride;
        final prevCycle = V3BillCycle.fromWire(existing.billingCycle);
        final prevMonth = existing.nextBillingDate.toLocal().month;
        if (effCycle != prevCycle ||
            (effCycle.isAnnual &&
                (_annualMonth != prevMonth ||
                    dueDay != (existing.dueDay ?? existing.nextBillingDate.toLocal().day)))) {
          nextBillingOverride =
              CommitmentsController.computeInitialNextBillingDate(
                anchorLocal: today,
                dueDay: dueDay,
                billingCycle: effCycle.wireValue,
                annualMonth: effCycle.isAnnual ? _annualMonth : null,
                lastDay: _lastDay,
              );
        }

        final result = await ctrl.editCommitment(
          id: existing.id,
          kind: _kind,
          name: resolvedName,
          amount: amount,
          currency: currencyCode,
          billingCycle: effCycle.wireValue,
          dueDay: dueDay,
          lastDay: _lastDay,
          nextBillingDate: nextBillingOverride,
          category: _activeCategory,
          markedHow: _markedHow,
          accountRef: effectiveAccountRef,
          clearAccountRef:
              effectiveAccountRef == null && existing.accountRef != null,
          whoPays: whoPays,
          clearCustomSplit: true,
          remindDaysBefore: validation.clampedRemindDays,
          isPrivate: _isPrivate,
          timeBoughtMinutesPerMonth: _timeBoughtMinutes,
          clearTimeBought: _timeBoughtMinutes == null,
          nowOverride: now,
        );

        if (!mounted) return;
        final form = widget.form;
        showV3BillToast(
          context: context,
          toastHost: form?.toastHost ?? widget.toastHost,
          // V3.14d: inside the item sheet, Save lands on the view with
          // "Saved changes" (change 44).
          message: form != null
              ? 'Saved changes'
              : formatBillSavedToastMessage(
                  kind: _kind,
                  cycle: effCycle,
                  dueDay: dueDay,
                  lastDay: _lastDay,
                  annualMonth: _annualMonth,
                  isEdit: true,
                ),
          onUndo: () {
            unawaited(result.undo());
          },
        );
        _closeEdit(true, true);
      } else {
        final result = await ctrl.addCommitment(
          kind: _kind,
          name: resolvedName,
          amount: amount,
          currency: currencyCode,
          billingCycle: effCycle.wireValue,
          dueDay: dueDay,
          lastDay: _lastDay,
          annualRenewalMonth: effCycle.isAnnual ? _annualMonth : null,
          category: _activeCategory,
          markedHow: _markedHow,
          accountRef: effectiveAccountRef,
          whoPays: whoPays,
          remindDaysBefore: validation.clampedRemindDays,
          isPrivate: _isPrivate,
          timeBoughtMinutesPerMonth: _timeBoughtMinutes,
          nowOverride: now,
        );

        if (!mounted) return;
        showV3BillToast(
          context: context,
          toastHost: widget.toastHost,
          message: formatBillSavedToastMessage(
            kind: _kind,
            cycle: effCycle,
            dueDay: dueDay,
            lastDay: _lastDay,
            annualMonth: _annualMonth,
            isEdit: false,
          ),
          onUndo: () {
            unawaited(result.undo());
          },
        );
        _closeAdd(result.subscriptionId);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleMarkPaid({
    required DateTime now,
    required Duration? timeZoneOffset,
    required String currencySymbol,
  }) async {
    final existing = widget.existingSubscription;
    if (_busy || existing == null) return;

    setState(() => _busy = true);
    try {
      await markBillPaidWithToast(
        context,
        ref,
        subscription: existing,
        now: now,
        timeZoneOffset: timeZoneOffset,
        currencySymbol: currencySymbol,
        amount: _parsedAmount ?? existing.amount,
        toastHost: widget.toastHost,
        close: () => _closeEdit(true),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleStopOrCancel({required DateTime now}) async {
    final existing = widget.existingSubscription;
    if (_busy || existing == null) return;

    final displayName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : existing.name;
    final confirmed = await V3StopBillConfirmSheet.show(
      context: context,
      kind: _kind,
      name: displayName,
    );
    if (!mounted || !confirmed) return;

    setState(() => _busy = true);
    try {
      final result = await ref
          .read(commitmentsControllerProvider)
          .closeCommitment(
            id: existing.id,
            how: CommitmentClosedHow.early,
            nowOverride: now,
          );

      if (!mounted) return;
      final toastMessage = _kind == CommitmentKind.subscription
          ? 'Subscription cancelled'
          : 'Bill stopped';
      showV3BillToast(
        context: context,
        toastHost: widget.form?.pageToastHost ?? widget.toastHost,
        message: toastMessage,
        onUndo: () {
          unawaited(result.undo());
        },
      );
      _closeEdit(true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// "Delete this bill" (Figma 692:20082): asks once (NO-FRAME confirm,
  /// PROPOSED 2), then `deleteCommitment` with Undo, which restores the bill
  /// and its payments.
  Future<void> _handleDelete({required DateTime now}) async {
    final existing = widget.existingSubscription;
    if (_busy || existing == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final name = existing.name.trim();
    final confirmed = await V3DeleteConfirm.ask(
      context,
      kind: _kind == CommitmentKind.subscription
          ? V3DeleteKind.subscription
          : V3DeleteKind.bill,
      name: name,
    );
    if (!mounted || !confirmed) return;

    setState(() => _busy = true);
    try {
      final result = await ref
          .read(commitmentsControllerProvider)
          .deleteCommitment(id: existing.id, nowOverride: now);
      if (!mounted) return;
      showV3BillToast(
        context: context,
        toastHost: widget.form?.pageToastHost ?? widget.toastHost,
        message: '$name deleted',
        onUndo: () => unawaited(result.undo()),
      );
      _closeEdit(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildEditTopCapsLabel() {
    final cat = _activeCategory.trim().toUpperCase();
    final cadence = _effectiveCycle.label.toUpperCase();
    return Text(
      '$cat · $cadence',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
  }

  Widget _buildPriceChangeRow(
    BuildContext context,
    SubscriptionPriceChange priceChange,
    String currencySymbol,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final allowStack = textScale > 1.0 || viewportWidth < 360.0;
    final labelStyle = V3Text.rowTitle
        .copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink)
        .resolveBold(context);
    final detailText =
        priceChange.formatDetailLabel(currencySymbol: currencySymbol);
    final proseStyle = V3Text.rowTitle
        .copyWith(fontWeight: FontWeight.w600, color: V3Colors.burnt)
        .resolveBold(context);
    final monoStyle = V3Text.monoAmount
        .copyWith(fontWeight: FontWeight.w600, color: V3Colors.burnt)
        .resolveBold(context);

    return DecoratedBox(
      key: V3BillSheet.priceChangeRowKey,
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
          child: CoveReflowRow(
            allowStack: allowStack,
            maxInlineTrailingFraction: 0.68,
            minInlineBodyWidth: 80.0,
            trailingGap: V3Space.sm,
            stackGap: V3Space.xxs,
            body: Text('Price', style: labelStyle),
            trailing: V3InlineMonoText(
              text: detailText,
              proseStyle: proseStyle,
              monoStyle: monoStyle,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
    final household = _resolveBillHouseholdContext(ref);

    final customCategories = _kind == CommitmentKind.subscription
        ? ref.watch(customSubscriptionCategoriesProvider)
        : ref.watch(customBillCategoriesProvider);
    final categories = _buildCategories(customCategories);

    final effCycle = _effectiveCycle;
    final whoPays = _effectiveWhoPays(household.hasPartner);
    final validation = validateV3BillForm(
      rawAmount: _amountController.text,
      rawName: _nameController.text,
      selectedCategory: _activeCategory,
      dueDay: _dueDay,
      remindDaysBefore: _remindDaysBefore,
      whoPays: whoPays,
      isCustomSplit: false,
    );

    final isSub = _kind == CommitmentKind.subscription;
    final String sheetTitle;
    final String sheetSubtitle;
    if (widget.isEdit) {
      sheetTitle = isSub
          ? 'Edit subscription'
          : (effCycle.isAnnual ? 'Edit bill' : 'Edit monthly bill');
      sheetSubtitle = 'Either of you can take this over. It’s all here.';
    } else {
      sheetTitle = isSub ? 'New subscription' : 'New monthly bill';
      sheetSubtitle = 'Add it once. Cove reminds you before it’s due.';
    }

    final amountCapsLabel = isSub ? 'AMOUNT' : 'EVERY MONTH';
    final nameHint = isSub ? 'Netflix' : 'Rent';

    final dueOnDisplay = formatBillDueOnValue(
      cycle: effCycle,
      dueDay: _dueDay,
      lastDay: _lastDay,
      annualMonth: _annualMonth,
    );

    final helperLine = formatBillScheduleHelperLine(
      cycle: effCycle,
      dueDay: _dueDay,
      lastDay: _lastDay,
      annualMonth: _annualMonth,
      amount: validation.parsedAmount ?? 0.0,
      today: today,
      isEdit: widget.isEdit,
      currencySymbol: household.currencySymbol,
    );

    final existing = widget.existingSubscription;
    final priceChange = existing != null
        ? computeSubscriptionPriceChange(
            existing,
            homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
          )
        : null;

    // V3.7j: the TIME BOUGHT card for a saved bill that buys time.
    final timeCard = existing == null
        ? null
        : timeBoughtCardWords(
            bill: existing,
            all: ref.watch(v3TimeBoughtProvider),
            homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
          );

    final saveLabel = widget.isEdit
        ? 'Save changes'
        : (isSub ? 'Save subscription' : 'Save bill');
    final stopLabel = isSub ? 'Cancel this subscription' : 'Stop this bill';

    final embedded = widget.form;
    final canSave = !_busy && validation.isValid;
    void save() => _handleSave(
          now: now,
          today: today,
          hasPartner: household.hasPartner,
          currencyCode: household.currencyCode,
        );
    if (embedded != null) {
      embedded.isChanged = () => _computeHasUnsavedInput(household.hasPartner);
      embedded.setSave(canSave ? save : null);
    }

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (embedded == null) ...[
          const SizedBox(height: V3Space.xs),
          Semantics(
            header: true,
            child: Text(
              sheetTitle,
              key: V3BillSheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
        ],
        Text(
          // Figma 692:20082: the line under the Cancel · Edit bill · Save
          // bar (change 21).
          embedded != null ? 'Changes count from the next one.' : sheetSubtitle,
          key: V3BillSheet.subtitleKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        // V3.14d: the TIME BOUGHT card is on the bill's view, not its form.
        if (timeCard != null && embedded == null) ...[
          const SizedBox(height: V3Space.md),
          V3TimeBoughtCard(
            words: timeCard,
            // V3.7m: the card opens Routines, over the sheet.
            onTap: () => unawaited(V3RoutinesPage.push(context)),
          ),
        ],
        const SizedBox(height: V3Space.xl),
        V3IncomeUnderlineTextField(
          fieldKey: V3BillSheet.nameInputKey,
          capsLabel: 'NAME',
          semanticLabel: isSub ? 'Subscription name' : 'Bill name',
          hintText: nameHint,
          controller: _nameController,
          focusNode: _nameFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3IncomeAmountField(
          fieldKey: V3BillSheet.amountInputKey,
          capsLabel: amountCapsLabel,
          semanticLabel: isSub ? 'Subscription amount' : 'Monthly bill amount',
          controller: _amountController,
          focusNode: _amountFocusNode,
          largeFigure: !widget.isEdit && !effCycle.isAnnual,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.pickerGap),
        V3BillCategoryChips(
          categories: categories,
          selectedCategory: _activeCategory,
          onSelectCategory: _handleSelectCategory,
          onAddCustomCategory: _handleAddCustomCategory,
          onCustomDraftChanged: (draft) {
            if (_customCategoryTyping != draft) {
              setState(() => _customCategoryTyping = draft);
            }
          },
        ),
        const SizedBox(height: V3Space.pickerGap),
        if (_showsRepeatsRow)
          V3IncomeActionRow(
            rowKey: V3BillSheet.repeatsRowKey,
            label: 'Repeats',
            valueText: effCycle.label,
            showTopBorder: false,
            onTap: () => _openRepeatsSheet(household.currencySymbol, today),
          ),
        V3IncomeActionRow(
          rowKey: V3BillSheet.dueOnRowKey,
          label: 'Due on',
          valueText: dueOnDisplay,
          showTopBorder: true,
          onTap: () => _openDueOnSheet(today),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'HOW IT’S PAID',
          style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            V3Chip(
              key: V3BillSheet.autopayChipKey,
              label: 'Autopay',
              selected: _markedHow == CommitmentMarkedHow.auto,
              onSelected: (_) => setState(() {
                _markedHow = CommitmentMarkedHow.auto;
                if (_accountRef != null) {
                  final acc =
                      ref.read(v3RawAccountByIdProvider(_accountRef!));
                  if (acc != null &&
                      AccountKind.tryFromWire(acc.kind) == AccountKind.card) {
                    _accountRef = null;
                  }
                }
              }),
            ),
            V3Chip(
              key: V3BillSheet.manualPayChipKey,
              label: 'I pay it',
              selected: _markedHow == CommitmentMarkedHow.manual,
              onSelected: (_) =>
                  setState(() => _markedHow = CommitmentMarkedHow.manual),
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        V3AccountChips(
          key: V3BillSheet.accountChipsKey,
          place: _markedHow == CommitmentMarkedHow.auto
              ? AccountChipPlace.autoBill
              : AccountChipPlace.manualBill,
          selectedAccountId: _accountRef,
          toastHost: widget.toastHost,
          onSelected: (nextAccountId) {
            setState(() => _accountRef = nextAccountId);
          },
        ),
        if (widget.existingSubscription != null && _accountRef != null)
          Builder(
            builder: (rowContext) {
              final acc = ref.watch(v3RawAccountByIdProvider(_accountRef!));
              if (acc == null) return const SizedBox.shrink();
              final accLabel = formatAccountDisplayLabel(
                nickname: acc.nickname,
                last4: acc.last4,
              );
              return Padding(
                padding: const EdgeInsets.only(top: V3Space.gridGap),
                child: V3IncomeActionRow(
                  rowKey: V3BillSheet.openLinkedAccountRowKey,
                  label: _markedHow == CommitmentMarkedHow.auto
                      ? 'Pays from'
                      : 'Paid with',
                  valueText: accLabel,
                  showTopBorder: true,
                  onTap: () {
                    final rootContext = Navigator.of(rowContext).context;
                    final targetId = acc.id;
                    final targetKind = AccountKind.tryFromWire(acc.kind);
                    if (widget.form != null) {
                      widget.form!.closeSheet();
                    } else if (widget.onEditCompleted != null) {
                      widget.onEditCompleted!(false);
                    } else if (Navigator.of(rowContext).canPop()) {
                      Navigator.of(rowContext).pop(false);
                    }
                    if (rootContext.mounted) {
                      unawaited(
                        openAccountPage(
                          rootContext,
                          targetId,
                          fallbackKind: targetKind,
                          fallbackAccount: acc,
                        ),
                      );
                    }
                  },
                ),
              );
            },
          ),
        const SizedBox(height: V3Space.gridGap),
        // V3.15c: WHO PAYS, three photo tiles (692:19633, 692:20156).
        // Without a partner it is not shown and the bill is yours.
        if (household.hasPartner) ...[
          const SizedBox(height: V3Space.sm),
          V3WhoPaysSection(
            value: whoPays,
            onChanged: (who) => setState(() => _whoPays = who),
            partnerName: household.partnerName,
            amount: validation.parsedAmount,
            currencySymbol: household.currencySymbol,
            legacySplit: _customSplit,
          ),
          const SizedBox(height: V3Space.md),
        ],
        V3IncomeActionRow(
          rowKey: V3BillSheet.remindMeRowKey,
          label: 'Remind me',
          valueText: formatBillRemindMeLabel(_remindDaysBefore),
          showTopBorder: true,
          onTap: () => _openRemindMeSheet(today),
        ),
        if (priceChange != null)
          _buildPriceChangeRow(context, priceChange, household.currencySymbol),
        if (canBuyTime(_kind))
          V3BuysTimeField(
            on: _buysTime,
            onToggle: (on) => setState(() => _buysTime = on),
            hours: _hoursController,
            focusNode: _hoursFocusNode,
            billName: _nameController.text.trim().isNotEmpty
                ? _nameController.text
                : _activeCategory,
            onChanged: () => setState(() {}),
          ),
        const SizedBox(height: V3Space.lg),
        V3InlineMonoText(
          key: V3BillSheet.helperLineKey,
          text: helperLine,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.secondary.copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: V3Colors.graphite,
          ),
        ),
        if (embedded == null) ...[
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3BillSheet.saveButtonKey,
            label: saveLabel,
            expand: true,
            onPressed: canSave ? save : null,
          ),
        ],
        if (widget.isEdit && embedded == null) ...[
          const SizedBox(height: V3Space.md),
          DecoratedBox(
            decoration: CoveShape.decoration(
              V3Radius.button,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: V3Button.secondary(
              key: V3BillSheet.markPaidButtonKey,
              label: 'Mark it paid',
              outlined: true,
              expand: true,
              onPressed: _busy
                  ? null
                  : () => _handleMarkPaid(
                        now: now,
                        timeZoneOffset: tzOffset,
                        currencySymbol: household.currencySymbol,
                      ),
            ),
          ),
          // Change 49: the ink link above the burnt Delete.
          const SizedBox(height: V3Space.sm),
          V3ConfirmLink(
            buttonKey: V3BillSheet.stopButtonKey,
            label: stopLabel,
            onPressed: _busy ? null : () => _handleStopOrCancel(now: now),
          ),
          V3DeleteLink(
            buttonKey: V3BillSheet.deleteButtonKey,
            label: isSub ? 'Delete this subscription' : 'Delete this bill',
            onPressed: _busy ? null : () => _handleDelete(now: now),
          ),
        ],
        if (embedded != null) ...[
          // Changes 49 and 34: the ink Stop / Cancel link above the burnt
          // Delete at the end of the form; Mark as paid is on the view.
          const SizedBox(height: V3Space.md),
          V3ConfirmLink(
            buttonKey: V3BillSheet.stopButtonKey,
            label: stopLabel,
            onPressed: _busy ? null : () => _handleStopOrCancel(now: now),
          ),
          V3DeleteLink(
            buttonKey: V3BillSheet.deleteButtonKey,
            label: isSub ? 'Delete this subscription' : 'Delete this bill',
            onPressed: _busy ? null : () => _handleDelete(now: now),
          ),
        ],
      ],
    );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3BillSheet.sheetKey,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.pageMargin,
            0,
            V3Space.pageMargin,
            V3Space.pageMargin,
          ),
          child: column,
        ),
      );
    }

    return V3BillSheetShell(
      key: V3BillSheet.sheetKey,
      kind: _kind,
      topTrailing: widget.isEdit
          ? _buildEditTopCapsLabel()
          : V3BillKindSwitch(
              selected: _kind,
              onChanged: _handleSelectKind,
            ),
      hasUnsavedInput: _computeHasUnsavedInput(household.hasPartner),
      onCloseConfirmed: () => widget.isEdit ? _closeEdit(false) : _closeAdd(),
      child: column,
    );
  }
}
