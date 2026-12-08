import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_account_chips.dart';
import '../add/v3_inline_mono_text.dart';
import '../bills/bill_sheet_helpers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/v3_income_pickers.dart'
    show
        V3IncomeActionRow,
        V3IncomeAmountField,
        V3IncomeUnderlineTextField;
import '../money/money_providers.dart';
import '../pickers/picker_maths.dart' show pickerNextMonthly;
import '../pickers/v3_day_picker.dart';
import '../pickers/v3_row_pickers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'loan_page_helpers.dart';
import 'loan_sheet_helpers.dart';
import 'v3_close_early_page.dart';
import 'v3_loan_detail_sheets.dart';
import 'v3_loan_pickers.dart';

/// Optional pre-populated draft for [V3LoanSheet] in Add mode (used by golden
/// fixtures and deterministic widget tests; [openAddLoan] leaves [name],
/// [rawAmount], and [lender] empty by default so an untouched sheet closes
/// without prompting `"Discard this?"`).
@immutable
class V3AddLoanDraft {
  final String name;
  final String rawAmount;
  final CommitmentLoanType? loanType;
  final String lender;
  final int dueDay;
  final bool lastDay;
  final CommitmentMarkedHow? markedHow;
  final String? accountRef;
  final CommitmentWhoPays? whoPays;
  final CommitmentCustomSplit? customSplit;
  final int remindDaysBefore;
  final int tenure;
  final bool isCustomTenure;
  final int paidInstallments;
  final bool isCustomPaid;
  final String? firstEmiMonth;
  final double? loanAmount;
  final CommitmentInterestKind? interestKind;
  final double? interestRate;
  final String? loanAccountLast4;
  final double? boughtFor;
  final String? orderNumber;
  final bool isPrivate;

  const V3AddLoanDraft({
    this.name = '',
    this.rawAmount = '',
    this.loanType,
    this.lender = '',
    this.dueDay = 5,
    this.lastDay = false,
    this.markedHow,
    this.accountRef,
    this.whoPays,
    this.customSplit,
    this.remindDaysBefore = 2,
    this.tenure = 24,
    this.isCustomTenure = false,
    this.paidInstallments = 0,
    this.isCustomPaid = false,
    this.firstEmiMonth,
    this.loanAmount,
    this.interestKind,
    this.interestRate,
    this.loanAccountLast4,
    this.boughtFor,
    this.orderNumber,
    this.isPrivate = false,
  });
}

/// Outcome tag returned internally when [V3LoanSheet] closes in Edit mode.
enum V3EditLoanAction {
  dismissed,
  saved,
  closeEarly,
  deleted,
}

extension _FindLoanShellState on BuildContext {
  V3LoanSheetShellState? findLoanShellState() {
    V3LoanSheetShellState? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is V3LoanSheetShellState) {
        found = element.state as V3LoanSheetShellState;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

Widget _buildLoanModalBackdrop({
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
          final shellState = dialogContext.findLoanShellState();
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
}) _resolveLoanHouseholdContext(WidgetRef ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner =
      ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
  final partnerProfile = ref.watch(partnerProfileProvider);
  final headerPartner = header.partner?.name.trim() ?? '';
  final profilePartner = partnerProfile.displayName.trim();
  final partnerName = headerPartner.isNotEmpty
      ? headerPartner
      : (profilePartner.isNotEmpty ? profilePartner : 'Ancy');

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
// ENTRY POINTS (`V3.4h` item 5 — Loans `+`, All loans, Money Day-one & Loan Edit)
// =============================================================================

/// Opens the Cove v3 **New loan** sheet (`V3.4h` item 5; Figma `486:21484`,
/// `486:23450`).
///
/// Resolves to the created `subscriptionId` when saved, or `null` when
/// dismissed.
Future<String?> openAddLoan(
  BuildContext context, {
  CommitmentLoanType loanType = CommitmentLoanType.bank,
  V3AddLoanDraft? initialDraft,
  bool isPrivate = false,
  V3ToastHostState? toastHost,
}) {
  return V3LoanSheet.showAdd(
    context: context,
    initialLoanType: loanType,
    initialDraft: initialDraft,
    isPrivate: isPrivate,
    toastHost: toastHost,
  );
}

/// Opens the Cove v3 **Edit loan** sheet for [id] (`V3.4h` items 3 & 5).
///
/// Resolves to `true` when changes are saved, `"Close it early"` is triggered,
/// or the loan is deleted; `false` when dismissed or when [id] is not found.
Future<bool> openEditLoan(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
  ValueChanged<String>? onOpenCloseEarly,
  VoidCallback? onDeleted,
  bool? isDebugBuildOverride,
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

  final action = await V3LoanSheet.showEdit(
    context: context,
    subscription: target,
    toastHost: resolvedHost,
  );

  if (action == V3EditLoanAction.deleted) {
    onDeleted?.call();
    return true;
  }
  if (action == V3EditLoanAction.closeEarly) {
    if (onOpenCloseEarly != null) {
      onOpenCloseEarly(target.id);
    } else if (context.mounted) {
      await V3CloseEarlyPage.push(
        context,
        initialPickedIds: <String>{target.id},
        toastHost: resolvedHost,
      );
    }
    return true;
  }
  return action == V3EditLoanAction.saved;
}

// =============================================================================
// ADD & EDIT LOAN SHEET (`V3.4h` items 1–6)
// =============================================================================

/// Cove v3 **Add / Edit loan** bottom sheet (`V3.4h`; Figma `486:21484` &
/// `486:23450`):
///
/// Merges the top field order of `486:23450` with `Remind me`, `First EMI`,
/// the live `"LAST EMI / LEFT TO PAY"` card + `"Loan-free in ..."` shift line,
/// `"LOANS, SHARE OF YOUR PAY"` (`486:23626`), and the `OPTIONAL` block from
/// `486:21484` (`Loan amount`, `Interest rate` / `No-cost`, `Loan account`
/// last-4 digits for bank/merchant; `Bought for`, `Interest rate` / `No-cost`,
/// `Order number` for Card EMIs).
///
/// Includes [V3AccountChips] (`V3.5d` item 2: `"PAID FROM"` with bank accounts
/// for bank/merchant loans — auto-debit or optional bank when paid by you — and
/// `"CARD"` with cards only for Card EMIs, written to `accountRef`).
class V3LoanSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_loan_sheet');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_loan_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_loan_subtitle');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_loan_name_input');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_loan_amount_input');
  static const ValueKey<String> lenderInputKey =
      ValueKey<String>('v3_loan_lender_input');
  static const ValueKey<String> dueOnRowKey =
      ValueKey<String>('v3_loan_due_on_row');
  static const ValueKey<String> howAutoDebitChipKey =
      ValueKey<String>('v3_loan_how_auto_debit');
  static const ValueKey<String> howManualChipKey =
      ValueKey<String>('v3_loan_how_manual');
  static const ValueKey<String> cardEmiHowNoteKey =
      ValueKey<String>('v3_loan_card_emi_how_note');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_loan_account_chips');
  static const ValueKey<String> remindMeRowKey =
      ValueKey<String>('v3_loan_remind_me_row');
  static const ValueKey<String> tenureOtherChipKey =
      ValueKey<String>('v3_loan_tenure_other_chip');
  static const ValueKey<String> tenureCustomInputKey =
      ValueKey<String>('v3_loan_tenure_custom_input');
  static const ValueKey<String> tenureErrorKey =
      ValueKey<String>('v3_loan_tenure_error');
  static const ValueKey<String> paidOtherChipKey =
      ValueKey<String>('v3_loan_paid_other_chip');
  static const ValueKey<String> paidCustomInputKey =
      ValueKey<String>('v3_loan_paid_custom_input');
  static const ValueKey<String> paidErrorKey =
      ValueKey<String>('v3_loan_paid_error');
  static const ValueKey<String> firstEmiRowKey =
      ValueKey<String>('v3_loan_first_emi_row');
  static const ValueKey<String> summaryCardKey =
      ValueKey<String>('v3_loan_summary_card');
  static const ValueKey<String> lastEmiValueKey =
      ValueKey<String>('v3_loan_last_emi_value');
  static const ValueKey<String> leftToPayValueKey =
      ValueKey<String>('v3_loan_left_to_pay_value');
  static const ValueKey<String> progressLineKey =
      ValueKey<String>('v3_loan_progress_line');
  static const ValueKey<String> loanFreeShiftKey =
      ValueKey<String>('v3_loan_free_shift_line');
  static const ValueKey<String> shareOfPaySectionKey =
      ValueKey<String>('v3_loan_share_of_pay_section');
  static const ValueKey<String> shareOfPayReadoutKey =
      ValueKey<String>('v3_loan_share_of_pay_readout');
  static const ValueKey<String> shareOfPayBarKey =
      ValueKey<String>('v3_loan_share_of_pay_bar');
  static const ValueKey<String> shareOfPayHelperKey =
      ValueKey<String>('v3_loan_share_of_pay_helper');
  static const ValueKey<String> optionalLoanAmountRowKey =
      ValueKey<String>('v3_loan_opt_loan_amount');
  static const ValueKey<String> optionalInterestRowKey =
      ValueKey<String>('v3_loan_opt_interest');
  static const ValueKey<String> optionalLoanAccountRowKey =
      ValueKey<String>('v3_loan_opt_loan_account');
  static const ValueKey<String> optionalBoughtForRowKey =
      ValueKey<String>('v3_loan_opt_bought_for');
  static const ValueKey<String> optionalOrderNumberRowKey =
      ValueKey<String>('v3_loan_opt_order_number');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_loan_save_button');
  static const ValueKey<String> closeEarlyButtonKey =
      ValueKey<String>('v3_loan_close_early_button');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_loan_delete_button');
  static const ValueKey<String> closeEarlyDebugStubSheetKey =
      ValueKey<String>('v3_loan_sheet_close_early_debug_stub');

  static ValueKey<String> typeChipKey(CommitmentLoanType type) =>
      ValueKey<String>('v3_loan_type_${type.wireValue}');

  static ValueKey<String> whoPaysChipKey(CommitmentWhoPays who) =>
      ValueKey<String>('v3_loan_who_${who.wireValue}');

  static ValueKey<String> tenureChipKey(int months) =>
      ValueKey<String>('v3_loan_tenure_$months');

  static ValueKey<String> paidChipKey(int count) =>
      ValueKey<String>('v3_loan_paid_$count');

  final CommitmentLoanType initialLoanType;
  final V3AddLoanDraft? initialDraft;
  final LocalSubscription? existingSubscription;
  final bool isPrivate;
  final V3ToastHostState? toastHost;
  final ValueChanged<String?>? onAddCompleted;
  final ValueChanged<V3EditLoanAction>? onEditCompleted;

  /// Set when Edit loan lives inside the loan's item sheet (V3.14d): the
  /// shell, the big title, the kind label, Close it early (on the view) and
  /// the bottom Save go; the bar's Save saves and lands on the view.
  final V3ItemForm? form;

  const V3LoanSheet({
    super.key,
    this.initialLoanType = CommitmentLoanType.bank,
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
    CommitmentLoanType initialLoanType = CommitmentLoanType.bank,
    V3AddLoanDraft? initialDraft,
    bool isPrivate = false,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss New loan sheet',
      builder: (dialogContext) => _buildLoanModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_loan_add_scrim',
        sheet: V3LoanSheet(
          initialLoanType: initialLoanType,
          initialDraft: initialDraft,
          isPrivate: isPrivate,
          toastHost: resolvedHost,
          onAddCompleted: (subId) => Navigator.of(dialogContext).pop(subId),
        ),
      ),
    );
  }

  static Future<V3EditLoanAction> showEdit({
    required BuildContext context,
    required LocalSubscription subscription,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<V3EditLoanAction>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss Edit loan sheet',
      builder: (dialogContext) => _buildLoanModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_loan_edit_scrim',
        sheet: V3LoanSheet(
          existingSubscription: subscription,
          isPrivate: subscription.isPrivate,
          toastHost: resolvedHost,
          onEditCompleted: (action) => Navigator.of(dialogContext).pop(action),
        ),
      ),
    );
    return result ?? V3EditLoanAction.dismissed;
  }

  @override
  ConsumerState<V3LoanSheet> createState() => _V3LoanSheetState();
}

class _V3LoanSheetState extends ConsumerState<V3LoanSheet> {
  late final TextEditingController _nameController;
  late final FocusNode _nameFocusNode;
  late final TextEditingController _amountController;
  late final FocusNode _amountFocusNode;
  late final TextEditingController _lenderController;
  late final FocusNode _lenderFocusNode;
  late final TextEditingController _customTenureController;
  late final FocusNode _customTenureFocusNode;
  late final TextEditingController _customPaidController;
  late final FocusNode _customPaidFocusNode;

  late CommitmentLoanType _loanType;
  late int _dueDay;
  late bool _lastDay;
  late CommitmentMarkedHow _markedHow;
  String? _accountRef;
  late CommitmentWhoPays _whoPays;
  bool _whoPaysAutoInitialized = false;
  CommitmentCustomSplit? _customSplit;
  late int _remindDaysBefore;

  late int _presetTenure;
  late bool _isCustomTenure;
  late int _presetPaid;
  late bool _isCustomPaid;
  late String _firstEmiMonth;
  late V3LoanScheduleAuthority _scheduleAuthority;

  double? _loanAmount;
  CommitmentInterestKind? _interestKind;
  double? _interestRate;
  String? _loanAccountLast4;
  double? _boughtFor;
  String? _orderNumber;

  bool _saving = false;

  // Baseline snapshot on open to evaluate Rule 6 (`hasUnsavedInput`):
  late final String _initialName;
  late final String _initialAmount;
  late final CommitmentLoanType _initialLoanType;
  late final String _initialLender;
  late final int _initialDueDay;
  late final bool _initialLastDay;
  late final CommitmentMarkedHow _initialMarkedHow;
  late final String? _initialAccountRef;
  late CommitmentWhoPays _initialWhoPays;
  late final int _initialRemindDays;
  late final int _initialTenure;
  late final bool _initialCustomTenure;
  late final String _initialCustomTenureText;
  late final int _initialPaid;
  late final bool _initialCustomPaid;
  late final String _initialCustomPaidText;
  late final String _initialFirstEmiMonth;
  late final double? _initialLoanAmount;
  late final CommitmentInterestKind? _initialInterestKind;
  late final double? _initialInterestRate;
  late final String? _initialLoanAccountLast4;
  late final double? _initialBoughtFor;
  late final String? _initialOrderNumber;

  DateTime _currentToday() {
    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    return resolveCommitmentToday(now, timeZoneOffset: tzOffset);
  }

  @override
  void initState() {
    super.initState();
    final today = _currentToday();
    final existing = widget.existingSubscription;
    final draft = widget.initialDraft;

    if (existing != null) {
      _loanType =
          CommitmentLoanType.tryFromWire(existing.loanType) ??
          CommitmentLoanType.bank;
      final rawLender = existing.lender ?? existing.financedThrough ?? '';
      _nameController = TextEditingController(text: existing.name);
      _amountController = TextEditingController(
        text: formatBillAmountForField(existing.amount),
      );
      _lenderController = TextEditingController(text: rawLender);

      final billingLocal = existing.nextBillingDate.toLocal();
      _dueDay = (existing.dueDay ?? billingLocal.day).clamp(1, 31);
      _lastDay = false;
      _markedHow = _loanType == CommitmentLoanType.cardEmi
          ? CommitmentMarkedHow.manual
          : resolveEffectiveMarkedHow(existing);
      final rawAcc = existing.accountRef?.trim();
      _accountRef = (rawAcc != null && rawAcc.isNotEmpty) ? rawAcc : null;
      // The form speaks from the phone's side: "You" is the person holding
      // it (`V3.15a`).
      final viewerRole = ref.read(v3ViewerCommitmentRoleProvider);
      _whoPays = whoPaysForViewerRole(
        resolveEffectiveWhoPays(
          existing,
          homeCreatorId: ref.read(v3SafeActiveHomeCreatorIdProvider),
        ),
        viewerRole,
      );
      _whoPaysAutoInitialized = true;
      _customSplit = customSplitForViewerRole(
        CommitmentCustomSplit.tryDecode(existing.splitJson),
        viewerRole,
      );
      _remindDaysBefore = (existing.remindDaysBefore ?? 2).clamp(0, 7);

      final schedule = resolveSubscriptionLoanSchedule(
        existing,
        today: today,
        payments: ref.read(v3FilteredCommitmentPaymentsProvider),
      );
      final resolvedTenure =
          (schedule?.totalInstallments ?? existing.totalInstallments ?? 24)
              .clamp(1, 360);
      final resolvedPaid =
          (schedule?.paidInstallments ?? existing.paidInstallments ?? 0)
              .clamp(0, resolvedTenure);

      if (kV3LoanTenurePresets.contains(resolvedTenure)) {
        _presetTenure = resolvedTenure;
        _isCustomTenure = false;
        _customTenureController = TextEditingController();
      } else {
        _presetTenure = 24;
        _isCustomTenure = true;
        _customTenureController = TextEditingController(
          text: '$resolvedTenure',
        );
      }

      if (kV3LoanPaidPresets.contains(resolvedPaid)) {
        _presetPaid = resolvedPaid;
        _isCustomPaid = false;
        _customPaidController = TextEditingController();
      } else {
        _presetPaid = 0;
        _isCustomPaid = true;
        _customPaidController = TextEditingController(text: '$resolvedPaid');
      }

      _firstEmiMonth =
          schedule?.firstEmiMonth ??
          deriveFirstEmiMonthFromPaidCount(
            paidCount: resolvedPaid,
            dueDay: _dueDay,
            lastDay: _lastDay,
            today: today,
          );
      _scheduleAuthority = V3LoanScheduleAuthority.emisAlreadyPaid;

      _loanAmount = existing.loanAmount;
      _interestKind = CommitmentInterestKind.tryFromWire(existing.interestKind);
      _interestRate = existing.interestRate;
      _loanAccountLast4 = existing.loanAccountLast4;
      _boughtFor = existing.boughtFor;
      _orderNumber = existing.orderNumber;
    } else {
      _loanType = draft?.loanType ?? widget.initialLoanType;
      _nameController = TextEditingController(text: draft?.name ?? '');
      _amountController = TextEditingController(
        text: draft != null && draft.rawAmount.isNotEmpty
            ? formatBillPrefillAmount(draft.rawAmount)
            : '',
      );
      _lenderController = TextEditingController(text: draft?.lender ?? '');
      _dueDay = (draft?.dueDay ?? 5).clamp(1, 31);
      _lastDay = draft?.lastDay ?? false;
      _markedHow = _loanType == CommitmentLoanType.cardEmi
          ? CommitmentMarkedHow.manual
          : (draft?.markedHow ?? CommitmentMarkedHow.manual);
      final draftAcc = draft?.accountRef?.trim();
      _accountRef = (draftAcc != null && draftAcc.isNotEmpty) ? draftAcc : null;
      _whoPays = draft?.whoPays ?? CommitmentWhoPays.both;
      _whoPaysAutoInitialized = draft?.whoPays != null;
      _customSplit = draft?.customSplit;
      _remindDaysBefore = (draft?.remindDaysBefore ?? 2).clamp(0, 7);

      final draftTenure = (draft?.tenure ?? 24).clamp(1, 360);
      if ((draft?.isCustomTenure ?? false) ||
          !kV3LoanTenurePresets.contains(draftTenure)) {
        _presetTenure = 24;
        _isCustomTenure = true;
        _customTenureController = TextEditingController(text: '$draftTenure');
      } else {
        _presetTenure = draftTenure;
        _isCustomTenure = false;
        _customTenureController = TextEditingController();
      }

      final draftPaid = (draft?.paidInstallments ?? 0).clamp(0, draftTenure);
      if ((draft?.isCustomPaid ?? false) ||
          !kV3LoanPaidPresets.contains(draftPaid)) {
        _presetPaid = 0;
        _isCustomPaid = true;
        _customPaidController = TextEditingController(text: '$draftPaid');
      } else {
        _presetPaid = draftPaid;
        _isCustomPaid = false;
        _customPaidController = TextEditingController();
      }

      if (draft?.firstEmiMonth != null &&
          isValidCommitmentMonthKey(draft!.firstEmiMonth!)) {
        _firstEmiMonth = draft.firstEmiMonth!;
        _scheduleAuthority = V3LoanScheduleAuthority.firstEmiMonth;
      } else {
        _firstEmiMonth = deriveFirstEmiMonthFromPaidCount(
          paidCount: draftPaid,
          dueDay: _dueDay,
          lastDay: _lastDay,
          today: today,
        );
        _scheduleAuthority = V3LoanScheduleAuthority.emisAlreadyPaid;
      }

      _loanAmount = draft?.loanAmount;
      _interestKind = draft?.interestKind;
      _interestRate = draft?.interestRate;
      _loanAccountLast4 = draft?.loanAccountLast4;
      _boughtFor = draft?.boughtFor;
      _orderNumber = draft?.orderNumber;
    }

    _nameFocusNode = FocusNode()..addListener(_onFocusChange);
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);
    _lenderFocusNode = FocusNode()..addListener(_onFocusChange);
    _customTenureFocusNode = FocusNode()..addListener(_onFocusChange);
    _customPaidFocusNode = FocusNode()..addListener(_onFocusChange);

    _initialName = _nameController.text;
    _initialAmount = _amountController.text;
    _initialLoanType = _loanType;
    _initialLender = _lenderController.text;
    _initialDueDay = _dueDay;
    _initialLastDay = _lastDay;
    _initialMarkedHow = _markedHow;
    _initialAccountRef = _accountRef;
    _initialWhoPays = _whoPays;
    _initialRemindDays = _remindDaysBefore;
    _initialTenure = _presetTenure;
    _initialCustomTenure = _isCustomTenure;
    _initialCustomTenureText = _customTenureController.text;
    _initialPaid = _presetPaid;
    _initialCustomPaid = _isCustomPaid;
    _initialCustomPaidText = _customPaidController.text;
    _initialFirstEmiMonth = _firstEmiMonth;
    _initialLoanAmount = _loanAmount;
    _initialInterestKind = _interestKind;
    _initialInterestRate = _interestRate;
    _initialLoanAccountLast4 = _loanAccountLast4;
    _initialBoughtFor = _boughtFor;
    _initialOrderNumber = _orderNumber;
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _amountController.dispose();
    _amountFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _lenderController.dispose();
    _lenderFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _customTenureController.dispose();
    _customTenureFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _customPaidController.dispose();
    _customPaidFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  int get _effectiveTenureForPreview {
    if (_isCustomTenure) {
      final parsed = int.tryParse(_customTenureController.text.trim());
      if (parsed != null && parsed >= 1 && parsed <= 360) return parsed;
    }
    return _presetTenure.clamp(1, 360);
  }

  int get _effectivePaidForPreview {
    final maxT = _effectiveTenureForPreview;
    if (_isCustomPaid) {
      final parsed = int.tryParse(_customPaidController.text.trim());
      if (parsed != null && parsed >= 0) return parsed.clamp(0, maxT);
    }
    return _presetPaid.clamp(0, maxT);
  }

  void _reconcileSchedule(DateTime today) {
    if (_scheduleAuthority == V3LoanScheduleAuthority.emisAlreadyPaid) {
      _firstEmiMonth = deriveFirstEmiMonthFromPaidCount(
        paidCount: _effectivePaidForPreview,
        dueDay: _dueDay,
        lastDay: _lastDay,
        today: today,
      );
    } else {
      final derivedPaid = derivePaidCountFromFirstEmiMonth(
        firstEmiMonth: _firstEmiMonth,
        totalInstallments: _effectiveTenureForPreview,
        dueDay: _dueDay,
        lastDay: _lastDay,
        today: today,
      );
      if (kV3LoanPaidPresets.contains(derivedPaid)) {
        _isCustomPaid = false;
        _presetPaid = derivedPaid;
        _customPaidController.clear();
      } else {
        _isCustomPaid = true;
        _customPaidController.text = '$derivedPaid';
      }
    }
  }

  bool get _hasUnsavedInput {
    return _nameController.text != _initialName ||
        _amountController.text != _initialAmount ||
        _loanType != _initialLoanType ||
        _lenderController.text != _initialLender ||
        _dueDay != _initialDueDay ||
        _lastDay != _initialLastDay ||
        _markedHow != _initialMarkedHow ||
        _accountRef != _initialAccountRef ||
        _whoPays != _initialWhoPays ||
        _remindDaysBefore != _initialRemindDays ||
        _presetTenure != _initialTenure ||
        _isCustomTenure != _initialCustomTenure ||
        _customTenureController.text != _initialCustomTenureText ||
        _presetPaid != _initialPaid ||
        _isCustomPaid != _initialCustomPaid ||
        _customPaidController.text != _initialCustomPaidText ||
        _firstEmiMonth != _initialFirstEmiMonth ||
        _loanAmount != _initialLoanAmount ||
        _interestKind != _initialInterestKind ||
        _interestRate != _initialInterestRate ||
        _loanAccountLast4 != _initialLoanAccountLast4 ||
        _boughtFor != _initialBoughtFor ||
        _orderNumber != _initialOrderNumber;
  }

  void _handleCloseConfirmed() {
    if (widget.isEdit) {
      widget.onEditCompleted?.call(V3EditLoanAction.dismissed);
    } else {
      widget.onAddCompleted?.call(null);
    }
  }

  void _selectLoanType(CommitmentLoanType nextType) {
    if (_loanType == nextType) return;
    setState(() {
      _loanType = nextType;
      if (nextType == CommitmentLoanType.cardEmi) {
        _markedHow = CommitmentMarkedHow.manual;
      }
      if (_accountRef != null) {
        final nextPlace = nextType == CommitmentLoanType.cardEmi
            ? AccountChipPlace.cardEmi
            : AccountChipPlace.bankLoan;
        final acc = ref.read(v3RawAccountByIdProvider(_accountRef!));
        final accKind = acc == null ? null : AccountKind.tryFromWire(acc.kind);
        if (accKind != null && !nextPlace.acceptsKind(accKind)) {
          _accountRef = null;
        }
      }
    });
  }

  Future<void> _openDueOnPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _dueDay,
      lastDay: _lastDay,
      today: today,
    );
    if (picked == null || picked.cleared || !mounted) return;
    setState(() {
      _dueDay = picked.day;
      _lastDay = picked.lastDay;
      _reconcileSchedule(today);
    });
  }

  Future<void> _openRemindMePicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3RemindDaysPicker(
      context,
      days: _remindDaysBefore,
      options: const [0, 1, 2, 3, 4, 5, 6, 7],
      nextDue: pickerNextMonthly(today, _dueDay, lastDay: _lastDay).first,
    );
    if (picked == null || picked.days == null || !mounted) return;
    setState(() => _remindDaysBefore = picked.days!);
  }

  Future<void> _openFirstEmiPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await V3LoanFirstEmiPickerSheet.show(
      context: context,
      initialMonthKey: _firstEmiMonth,
      tenure: _effectiveTenureForPreview,
      dueDay: _dueDay,
      lastDay: _lastDay,
      today: today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _firstEmiMonth = picked;
      _scheduleAuthority = V3LoanScheduleAuthority.firstEmiMonth;
      _reconcileSchedule(today);
    });
  }

  Future<void> _openOptionalLoanAmount() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3LoanAmountFieldSheet.show(
      context: context,
      title: 'Loan amount',
      capsLabel: 'LOAN AMOUNT',
      initialAmount: _loanAmount,
    );
    if (res == null || !mounted) return;
    setState(() => _loanAmount = res.value);
  }

  Future<void> _openOptionalBoughtFor() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3LoanAmountFieldSheet.show(
      context: context,
      title: 'Bought for',
      capsLabel: 'BOUGHT FOR',
      initialAmount: _boughtFor,
    );
    if (res == null || !mounted) return;
    setState(() => _boughtFor = res.value);
  }

  Future<void> _openOptionalInterest() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3LoanInterestSheet.show(
      context: context,
      title: 'Interest rate',
      initialKind: _interestKind,
      initialRate: _interestRate,
    );
    if (res == null || !mounted) return;
    setState(() {
      _interestKind = res.value.interestKind;
      _interestRate = res.value.interestRate;
    });
  }

  Future<void> _openOptionalLoanAccount() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3LoanTextFieldSheet.show(
      context: context,
      title: 'Loan account',
      capsLabel: 'LAST 4 DIGITS',
      initialValue: _loanAccountLast4,
      hintText: '7781',
      helperNote: 'Only the last 4 digits. Never your full account number.',
      last4DigitsOnly: true,
    );
    if (res == null || !mounted) return;
    setState(() => _loanAccountLast4 = res.value);
  }

  Future<void> _openOptionalOrderNumber() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3LoanTextFieldSheet.show(
      context: context,
      title: 'Order number',
      capsLabel: 'ORDER NUMBER',
      initialValue: _orderNumber,
      hintText: '408-9210',
      monoInput: true,
    );
    if (res == null || !mounted) return;
    setState(() => _orderNumber = res.value);
  }

  Future<void> _handleSave({
    required V3LoanFormValidation validation,
    required String currencyCode,
    required bool hasPartner,
  }) async {
    if (_saving || !validation.isValid) return;
    setState(() => _saving = true);

    try {
      final now = ref.homeNow();
      final controller = ref.read(commitmentsControllerProvider);
      final effectiveWho = hasPartner ? _whoPays : CommitmentWhoPays.you;
      final effectiveMarked = _loanType == CommitmentLoanType.cardEmi
          ? CommitmentMarkedHow.manual
          : _markedHow;
      final isCard = _loanType == CommitmentLoanType.cardEmi;
      String? effectiveAccountRef = _accountRef;
      if (effectiveAccountRef != null) {
        final activePlace =
            isCard ? AccountChipPlace.cardEmi : AccountChipPlace.bankLoan;
        final rawAcc = ref.read(v3RawAccountByIdProvider(effectiveAccountRef));
        final accKind =
            rawAcc == null ? null : AccountKind.tryFromWire(rawAcc.kind);
        if (accKind != null && !activePlace.acceptsKind(accKind)) {
          effectiveAccountRef = null;
        }
      }

      if (widget.isEdit) {
        final existing = widget.existingSubscription!;
        final clearCustomSplit = effectiveWho != CommitmentWhoPays.both;
        final result = await controller.editCommitment(
          id: existing.id,
          kind: CommitmentKind.loan,
          name: validation.resolvedName,
          loanType: _loanType,
          lender: validation.cleanLender ?? '',
          clearLender: validation.cleanLender == null,
          amount: validation.parsedAmount!,
          currency: currencyCode,
          billingCycle: 'monthly',
          dueDay: validation.parsedDueDay!,
          lastDay: _lastDay,
          markedHow: effectiveMarked,
          accountRef: effectiveAccountRef,
          clearAccountRef:
              effectiveAccountRef == null && existing.accountRef != null,
          whoPays: effectiveWho,
          customSplit: clearCustomSplit ? null : _customSplit,
          clearCustomSplit: clearCustomSplit,
          remindDaysBefore: validation.clampedRemindDays,
          totalInstallments: validation.parsedTenure!,
          paidInstallments: validation.parsedPaid!,
          firstEmiMonth: _firstEmiMonth,
          loanAmount: isCard ? null : _loanAmount,
          clearLoanAmount: isCard || _loanAmount == null,
          interestKind: _interestKind,
          clearInterestKind: _interestKind == null,
          interestRate: _interestKind == CommitmentInterestKind.rate
              ? _interestRate
              : null,
          clearInterestRate:
              _interestKind != CommitmentInterestKind.rate ||
              _interestRate == null,
          loanAccountLast4: isCard ? null : validation.cleanLast4,
          clearLoanAccountLast4: isCard || validation.cleanLast4 == null,
          boughtFor: isCard ? _boughtFor : null,
          clearBoughtFor: !isCard || _boughtFor == null,
          orderNumber: isCard ? _orderNumber : null,
          clearOrderNumber:
              !isCard || _orderNumber == null || _orderNumber!.trim().isEmpty,
          isPrivate: widget.isPrivate,
          reconcileInferredPayments: true,
          nowOverride: now,
        );

        if (!mounted) return;
        final form = widget.form;
        if (form != null) {
          // V3.14d: Save lands on the view with "Saved changes" (44).
          final host = form.toastHost;
          form.saved();
          showV3LoanToast(
            context: context,
            toastHost: host,
            message: 'Saved changes',
            onUndo: () => unawaited(result.undo()),
          );
          return;
        }
        final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
        widget.onEditCompleted?.call(V3EditLoanAction.saved);
        showV3LoanToast(
          context: mounted ? context : null,
          toastHost: host,
          message: kV3LoanEditedToastMessage,
          onUndo: () => unawaited(result.undo()),
        );
      } else {
        final result = await controller.addLoan(
          name: validation.resolvedName,
          loanType: _loanType,
          lender: validation.cleanLender,
          amount: validation.parsedAmount!,
          currency: currencyCode,
          dueDay: validation.parsedDueDay!,
          lastDay: _lastDay,
          markedHow: effectiveMarked,
          accountRef: effectiveAccountRef,
          whoPays: effectiveWho,
          customSplit: effectiveWho == CommitmentWhoPays.both
              ? _customSplit
              : null,
          remindDaysBefore: validation.clampedRemindDays,
          totalInstallments: validation.parsedTenure!,
          paidInstallments: validation.parsedPaid!,
          firstEmiMonth: _firstEmiMonth,
          loanAmount: isCard ? null : _loanAmount,
          interestKind: _interestKind,
          interestRate: _interestKind == CommitmentInterestKind.rate
              ? _interestRate
              : null,
          loanAccountLast4: isCard ? null : validation.cleanLast4,
          boughtFor: isCard ? _boughtFor : null,
          orderNumber: isCard ? _orderNumber : null,
          isPrivate: widget.isPrivate || (widget.initialDraft?.isPrivate ?? false),
          nowOverride: now,
        );

        final justAddedNotifier = ref.read(v3JustAddedLoanIdProvider.notifier);
        justAddedNotifier.markJustAdded(result.subscriptionId);

        if (!mounted) return;
        final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
        final toastText = formatLoanAddedToastMessage(validation.resolvedName);
        widget.onAddCompleted?.call(result.subscriptionId);
        showV3LoanToast(
          context: mounted ? context : null,
          toastHost: host,
          message: toastText,
          onUndo: () {
            justAddedNotifier.clearIfMatches(result.subscriptionId);
            unawaited(result.undo());
          },
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _handleCloseEarly() {
    final existing = widget.existingSubscription;
    if (existing == null || _saving) return;
    ref
        .read(v3CloseEarlyPickedIdsProvider.notifier)
        .setPicked(<String>[existing.id]);
    widget.onEditCompleted?.call(V3EditLoanAction.closeEarly);
  }

  Future<void> _handleDeleteLoan() async {
    final existing = widget.existingSubscription;
    if (existing == null || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final today = _currentToday();
    final payments = ref.read(v3FilteredCommitmentPaymentsProvider);
    final schedule = resolveSubscriptionLoanSchedule(
      existing,
      today: today,
      payments: payments,
    );
    final explicitPaidRows = payments
        .where(
          (p) =>
              p.subscriptionId == existing.id &&
              p.state == CommitmentPaymentState.paid.wireValue,
        )
        .length;
    final paidHistoryCount = math.max(
      schedule?.paidInstallments ?? existing.paidInstallments ?? 0,
      explicitPaidRows,
    );

    // V3.14b: every loan asks once; one with payments keeps its warning.
    final confirmed = paidHistoryCount > 0
        ? await V3DeleteLoanConfirmSheet.show(
            context: context,
            loanName: existing.name,
            paidCount: paidHistoryCount,
          )
        : await V3DeleteConfirm.ask(
            context,
            kind: V3DeleteKind.loan,
            name: existing.name,
          );
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    try {
      final now = ref.homeNow();
      final result = await ref
          .read(commitmentsControllerProvider)
          .deleteCommitment(
            id: existing.id,
            nowOverride: now,
          );
      ref
          .read(v3JustAddedLoanIdProvider.notifier)
          .clearIfMatches(existing.id);

      if (!mounted) return;
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
      final toastText = formatLoanDeletedToastMessage(existing.name);
      widget.onEditCompleted?.call(V3EditLoanAction.deleted);
      widget.form?.closeSheet();
      showV3LoanToast(
        context: mounted ? context : null,
        toastHost: host,
        message: toastText,
        onUndo: () => unawaited(result.undo()),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildCapsLabel(String text) {
    return Text(
      text,
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    );
  }

  Widget _buildInlineNumericEditor({
    required Key inputKey,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String semanticLabel,
    required String hintText,
    required String suffixText,
    required bool hasError,
    required ValueChanged<String> onChanged,
  }) {
    final isFocused = focusNode.hasFocus;
    final borderColor = hasError
        ? V3Colors.burnt
        : (isFocused ? V3Colors.ink : V3Colors.midMark);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: borderColor,
              width: isFocused ? V3Size.iconStroke : V3Size.hairline,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                label: semanticLabel,
                child: TextField(
                  key: inputKey,
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  textInputAction: TextInputAction.done,
                  style: V3Text.monoCard
                      .copyWith(color: V3Colors.ink)
                      .resolveBold(context),
                  cursorColor: V3Colors.burnt,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: V3Space.sm,
                    ),
                    hintText: hintText,
                    hintStyle: V3Text.monoCard
                        .copyWith(color: V3Colors.midText)
                        .resolveBold(context),
                  ),
                  onChanged: onChanged,
                ),
              ),
            ),
            const SizedBox(width: V3Space.sm),
            Text(
              suffixText,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, V3LoanLivePreview preview) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final stackColumns = textScale > 1.35 || viewportWidth < 340.0;

    final lastEmiCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'LAST EMI',
          style: V3Text.tinyCaps.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: 0.96,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          key: V3LoanSheet.lastEmiValueKey,
          text: preview.lastEmiLabel,
          proseStyle: V3Text.planTitle
              .copyWith(
                fontWeight: FontWeight.w500,
                color: V3Colors.ink,
              )
              .resolveBold(context),
          monoStyle: V3Text.monoCard
              .copyWith(color: V3Colors.ink)
              .resolveBold(context),
        ),
      ],
    );

    final leftToPayCol = Column(
      crossAxisAlignment:
          stackColumns ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'LEFT TO PAY',
          style: V3Text.tinyCaps.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: 0.96,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        CoveAmount(
          key: V3LoanSheet.leftToPayValueKey,
          amount: preview.leftToPay,
          compact: false,
          style: V3Text.monoCard
              .copyWith(fontWeight: FontWeight.w400)
              .resolveBold(context),
          color: V3Colors.ink,
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          key: V3LoanSheet.summaryCardKey,
          decoration: CoveShape.decoration(
            V3Radius.card,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
          ),
          child: Padding(
            padding: const EdgeInsets.all(V3Space.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (stackColumns) ...[
                  lastEmiCol,
                  const SizedBox(height: V3Space.sm),
                  leftToPayCol,
                ] else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(child: lastEmiCol),
                      const SizedBox(width: V3Space.gridGap),
                      Flexible(child: leftToPayCol),
                    ],
                  ),
                const SizedBox(height: V3Space.xs),
                V3InlineMonoText(
                  key: V3LoanSheet.progressLineKey,
                  text: preview.progressLine,
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.small.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (preview.loanFreeShiftLine != null) ...[
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            key: V3LoanSheet.loanFreeShiftKey,
            text: preview.loanFreeShiftLine!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildShareOfPaySection(
    BuildContext context,
    LoanShareOfPayTransition transition,
  ) {
    final beforePct = transition.before.percent ?? 0;
    final afterPct = transition.after.percent ?? 0;
    final isPast40 = transition.after.isPastThreshold;
    final afterColor = isPast40 ? V3Colors.burnt : V3Colors.ink;
    final clampedFill = transition.after.barFillFractionOf60.clamp(0.0, 1.0);
    final helperLine = transition.addLoanHelperLine;
    final duration = V3Motion.resolve(context, V3Motion.chart);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final allowStack = textScale > 1.35 || viewportWidth < 340.0;

    final readoutWidget = Semantics(
      key: V3LoanSheet.shareOfPayReadoutKey,
      label: 'From $beforePct percent to $afterPct percent of pay',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$beforePct%',
              style: V3Text.monoRow
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.ink,
                  )
                  .resolveBold(context),
            ),
            TextSpan(
              text: ' → ',
              style: V3Text.secondary
                  .copyWith(color: V3Colors.ink)
                  .resolveBold(context),
            ),
            TextSpan(
              text: '$afterPct%',
              style: V3Text.monoRow
                  .copyWith(
                    fontWeight: FontWeight.w700,
                    color: afterColor,
                  )
                  .resolveBold(context),
            ),
          ],
        ),
      ),
    );

    return DecoratedBox(
      key: V3LoanSheet.shareOfPaySectionKey,
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: V3Space.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveReflowRow(
              allowStack: allowStack,
              trailingGap: V3Space.sm,
              stackGap: V3Space.xxs,
              body: _buildCapsLabel('LOANS, SHARE OF YOUR PAY'),
              trailing: readoutWidget,
            ),
            const SizedBox(height: V3Space.xs),
            LayoutBuilder(
              builder: (context, constraints) {
                final totalW = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : V3Size.contentDesignWidth;
                final fillW = totalW * clampedFill;
                final markerCenterX = totalW * (40.0 / 60.0);
                final markerLeft =
                    (markerCenterX - V3Size.caretWidth / 2.0)
                        .clamp(0.0, totalW);

                return SizedBox(
                  key: V3LoanSheet.shareOfPayBarKey,
                  height: V3Size.linkArrow,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      SizedBox(
                        height: V3Space.navPadding,
                        width: double.infinity,
                        child: DecoratedBox(
                          decoration: CoveShape.decoration(
                            V3Radius.pill,
                            color: V3Colors.mist,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      ),
                      AnimatedContainer(
                        duration: duration,
                        curve: V3Motion.easing,
                        height: V3Space.navPadding,
                        width: fillW,
                        decoration: CoveShape.decoration(
                          V3Radius.pill,
                          color: afterColor,
                          smoothing: V3Radius.smoothing,
                        ),
                      ),
                      Positioned(
                        left: markerLeft,
                        top: 0,
                        bottom: 0,
                        child: SizedBox(
                          width: V3Size.caretWidth,
                          child: DecoratedBox(
                            decoration: CoveShape.decoration(
                              V3Size.hairline,
                              color: V3Colors.burnt,
                              smoothing: V3Radius.smoothing,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (helperLine != null) ...[
              const SizedBox(height: V3Space.xs),
              V3InlineMonoText(
                key: V3LoanSheet.shareOfPayHelperKey,
                text: helperLine,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.small.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOptionalSection({required String currencySymbol}) {
    final isCard = _loanType == CommitmentLoanType.cardEmi;
    final interestVal = formatLoanInterestValue(
      isNoCost: _interestKind == CommitmentInterestKind.noCost,
      interestRate: _interestRate,
    );

    if (isCard) {
      final boughtVal = formatLoanOptionalCurrencyValue(
        _boughtFor,
        currencySymbol: currencySymbol,
      );
      final cleanOrder = _orderNumber?.trim();
      final orderVal =
          (cleanOrder != null && cleanOrder.isNotEmpty) ? cleanOrder : null;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCapsLabel('OPTIONAL'),
          const SizedBox(height: V3Space.xxs),
          V3IncomeActionRow(
            rowKey: V3LoanSheet.optionalBoughtForRowKey,
            label: 'Bought for',
            valueText: boughtVal ?? 'Add',
            isPlaceholder: boughtVal == null,
            onTap: _openOptionalBoughtFor,
          ),
          V3IncomeActionRow(
            rowKey: V3LoanSheet.optionalInterestRowKey,
            label: 'Interest rate',
            valueText: interestVal ?? 'Add',
            isPlaceholder: interestVal == null,
            showTopBorder: true,
            onTap: _openOptionalInterest,
          ),
          V3IncomeActionRow(
            rowKey: V3LoanSheet.optionalOrderNumberRowKey,
            label: 'Order number',
            valueText: orderVal ?? 'Add',
            isPlaceholder: orderVal == null,
            monoOnlyValue: orderVal != null,
            showTopBorder: true,
            onTap: _openOptionalOrderNumber,
          ),
        ],
      );
    }

    final loanAmtVal = formatLoanOptionalCurrencyValue(
      _loanAmount,
      currencySymbol: currencySymbol,
    );
    final cleanLast4 = _loanAccountLast4?.trim();
    final last4Val =
        (cleanLast4 != null && cleanLast4.isNotEmpty) ? '••$cleanLast4' : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildCapsLabel('OPTIONAL'),
        const SizedBox(height: V3Space.xxs),
        V3IncomeActionRow(
          rowKey: V3LoanSheet.optionalLoanAmountRowKey,
          label: 'Loan amount',
          valueText: loanAmtVal ?? 'Add',
          isPlaceholder: loanAmtVal == null,
          onTap: _openOptionalLoanAmount,
        ),
        V3IncomeActionRow(
          rowKey: V3LoanSheet.optionalInterestRowKey,
          label: 'Interest rate',
          valueText: interestVal ?? 'Add',
          isPlaceholder: interestVal == null,
          showTopBorder: true,
          onTap: _openOptionalInterest,
        ),
        V3IncomeActionRow(
          rowKey: V3LoanSheet.optionalLoanAccountRowKey,
          label: 'Loan account',
          valueText: last4Val ?? 'Add',
          isPlaceholder: last4Val == null,
          showTopBorder: true,
          onTap: _openOptionalLoanAccount,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final household = _resolveLoanHouseholdContext(ref);
    if (!_whoPaysAutoInitialized) {
      _whoPaysAutoInitialized = true;
      _whoPays =
          household.hasPartner ? CommitmentWhoPays.both : CommitmentWhoPays.you;
      _initialWhoPays = _whoPays;
    }

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
    final existingRunningLoans = ref.watch(
      v3LoansOverviewProvider.select((o) => o.runningLoans),
    );
    final regularPay = ref.watch(
      v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
    );

    final validation = validateV3LoanForm(
      rawAmount: _amountController.text,
      rawName: _nameController.text,
      rawLender: _lenderController.text,
      loanType: _loanType,
      isCustomTenure: _isCustomTenure,
      presetTenure: _presetTenure,
      rawCustomTenure: _customTenureController.text,
      isCustomPaid: _isCustomPaid,
      presetPaid: _presetPaid,
      rawCustomPaid: _customPaidController.text,
      dueDay: _dueDay,
      lastDay: _lastDay,
      remindDaysBefore: _remindDaysBefore,
      rawLoanAccountLast4:
          _loanType == CommitmentLoanType.cardEmi ? null : _loanAccountLast4,
    );

    final preview = computeV3LoanLivePreview(
      parsedAmount: validation.parsedAmount,
      effectiveTenure: validation.parsedTenure ?? _effectiveTenureForPreview,
      effectivePaid: validation.parsedPaid ?? _effectivePaidForPreview,
      firstEmiMonth: _firstEmiMonth,
      existingRunningLoans: existingRunningLoans,
      editingLoanId: widget.existingSubscription?.id,
      regularPay: regularPay,
    );

    final isCardEmi = _loanType == CommitmentLoanType.cardEmi;
    final selectedAccount = _accountRef == null
        ? null
        : ref.watch(v3RawAccountByIdProvider(_accountRef!));
    final cardEmiStyleLine = isCardEmi
        ? formatLoanHeroStyleLine(
            style: V3LoanPaymentStyle.cardEmi,
            dueDay: _dueDay,
            lastDay: _lastDay,
            lender: _lenderController.text,
            linkedCard: selectedAccount,
          )
        : null;

    final titleText = widget.isEdit ? 'Edit loan' : 'New loan';
    final subtitleText = widget.isEdit
        ? 'Either of you can take this over. It’s all here.'
        : 'Add it once. Cove tracks every EMI to the last one.';
    final saveLabel = widget.isEdit ? 'Save changes' : 'Save loan';

    final Widget? topTrailing = widget.isEdit
        ? Text(
            formatLoanTypeSingular(_loanType).toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          )
        : null;

    final effectiveTenureMax =
        validation.parsedTenure ?? _effectiveTenureForPreview;

    final isClosedExisting = widget.existingSubscription != null &&
        (!widget.existingSubscription!.isActive ||
            widget.existingSubscription!.closedAt != null ||
            CommitmentClosedHow.tryFromWire(
                  widget.existingSubscription!.closedHow,
                ) !=
                null);

    final embedded = widget.form;
    final canSave = !_saving && validation.isValid;
    void save() => _handleSave(
          validation: validation,
          currencyCode: household.currencyCode,
          hasPartner: household.hasPartner,
        );
    if (embedded != null) {
      embedded.isChanged = () => _hasUnsavedInput;
      embedded.setSave(canSave ? save : null);
    }

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (embedded == null) ...[
          Semantics(
            header: true,
            child: Text(
              titleText,
              key: V3LoanSheet.titleKey,
              style: V3Text.sheetTitle
                  .copyWith(color: V3Colors.ink)
                  .resolveBold(context),
            ),
          ),
          const SizedBox(height: V3Space.xs),
        ],
        Text(
          // Figma 692:23352: the line under the Cancel · Edit loan · Save
          // bar (change 27).
          embedded != null ? 'Changes count from the next EMI.' : subtitleText,
          key: V3LoanSheet.subtitleKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.lg),

        // 1. NAME (`486:23450` & `486:21484`)
        V3IncomeUnderlineTextField(
          fieldKey: V3LoanSheet.nameInputKey,
          capsLabel: 'NAME',
          semanticLabel: 'Loan name',
          hintText: loanNameHintForType(_loanType),
          controller: _nameController,
          focusNode: _nameFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),

        // 2. EVERY MONTH (`486:23450`)
        V3IncomeAmountField(
          fieldKey: V3LoanSheet.amountInputKey,
          capsLabel: 'EVERY MONTH',
          semanticLabel: 'Monthly EMI amount',
          controller: _amountController,
          focusNode: _amountFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),

        // 3. TYPE (`Bank loan`, `Card EMI`, `Merchant EMI`)
        _buildCapsLabel('TYPE'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            for (final t in CommitmentLoanType.values)
              V3Chip(
                key: V3LoanSheet.typeChipKey(t),
                label: formatLoanTypeSingular(t),
                selected: _loanType == t,
                onSelected: (_) => _selectLoanType(t),
              ),
          ],
        ),
        const SizedBox(height: V3Space.sm),

        // 4. LENDER (`SBI` / `HDFC card` / `Bajaj Finserv`)
        V3IncomeUnderlineTextField(
          fieldKey: V3LoanSheet.lenderInputKey,
          capsLabel: 'LENDER',
          semanticLabel: 'Lender',
          hintText: loanLenderHintForType(_loanType),
          controller: _lenderController,
          focusNode: _lenderFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.xs),

        // 5. Due on (`10th of every month` / `Last day of every month`)
        V3IncomeActionRow(
          rowKey: V3LoanSheet.dueOnRowKey,
          label: 'Due on',
          valueText: formatLoanDueOnEveryMonthValue(
            dueDay: _dueDay,
            lastDay: _lastDay,
          ),
          onTap: () => _openDueOnPicker(today),
        ),
        Container(height: V3Size.hairline, color: V3Colors.line),
        const SizedBox(height: V3Space.cardPadding),

        // 6. HOW IT'S PAID (`Auto-debit` / `I pay it`; Card EMI is always `I pay it`)
        _buildCapsLabel('HOW IT’S PAID'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            V3Chip(
              key: V3LoanSheet.howAutoDebitChipKey,
              label: 'Auto-debit',
              selected: !isCardEmi && _markedHow == CommitmentMarkedHow.auto,
              onSelected: isCardEmi
                  ? null
                  : (_) => setState(
                        () => _markedHow = CommitmentMarkedHow.auto,
                      ),
            ),
            V3Chip(
              key: V3LoanSheet.howManualChipKey,
              label: 'I pay it',
              selected:
                  isCardEmi || _markedHow == CommitmentMarkedHow.manual,
              onSelected: (_) => setState(
                () => _markedHow = CommitmentMarkedHow.manual,
              ),
            ),
          ],
        ),
        if (cardEmiStyleLine != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3LoanSheet.cardEmiHowNoteKey,
            text: cardEmiStyleLine,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
        ],
        const SizedBox(height: V3Space.cardPadding),

        // 6b. PAID FROM (banks for bank/merchant loans) or CARD (cards for Card EMI)
        V3AccountChips(
          key: V3LoanSheet.accountChipsKey,
          place: isCardEmi
              ? AccountChipPlace.cardEmi
              : AccountChipPlace.bankLoan,
          selectedAccountId: _accountRef,
          toastHost: widget.toastHost,
          onSelected: (nextAccountId) {
            setState(() => _accountRef = nextAccountId);
          },
        ),
        const SizedBox(height: V3Space.cardPadding),

        // 7. WHO PAYS (`You` / `Ancy` / `Both`; `You` when solo)
        _buildCapsLabel('WHO PAYS'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            V3Chip(
              key: V3LoanSheet.whoPaysChipKey(CommitmentWhoPays.you),
              label: 'You',
              selected:
                  !household.hasPartner || _whoPays == CommitmentWhoPays.you,
              onSelected: (_) =>
                  setState(() => _whoPays = CommitmentWhoPays.you),
            ),
            if (household.hasPartner) ...[
              V3Chip(
                key: V3LoanSheet.whoPaysChipKey(CommitmentWhoPays.ancy),
                label: household.partnerName,
                selected: _whoPays == CommitmentWhoPays.ancy,
                onSelected: (_) =>
                    setState(() => _whoPays = CommitmentWhoPays.ancy),
              ),
              V3Chip(
                key: V3LoanSheet.whoPaysChipKey(CommitmentWhoPays.both),
                label: 'Both',
                selected: _whoPays == CommitmentWhoPays.both,
                onSelected: (_) =>
                    setState(() => _whoPays = CommitmentWhoPays.both),
              ),
            ],
          ],
        ),
        const SizedBox(height: V3Space.xs),

        // 8. Remind me (`2 days before`, `0..7` days)
        V3IncomeActionRow(
          rowKey: V3LoanSheet.remindMeRowKey,
          label: 'Remind me',
          valueText: formatBillRemindMeLabel(_remindDaysBefore),
          showTopBorder: true,
          onTap: () => _openRemindMePicker(today),
        ),
        Container(height: V3Size.hairline, color: V3Colors.line),
        const SizedBox(height: V3Space.cardPadding),

        // 9. TENURE (`12, 24, 36, 48, 60 months`, `Other`)
        _buildCapsLabel('TENURE'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            for (final m in kV3LoanTenurePresets)
              V3Chip(
                key: V3LoanSheet.tenureChipKey(m),
                label: '$m months',
                monoFigures: true,
                selected: !_isCustomTenure && _presetTenure == m,
                onSelected: (_) {
                  setState(() {
                    _isCustomTenure = false;
                    _presetTenure = m;
                    if (!_isCustomPaid && _presetPaid > m) {
                      _presetPaid = 0;
                    }
                    _reconcileSchedule(today);
                  });
                },
              ),
            V3Chip(
              key: V3LoanSheet.tenureOtherChipKey,
              label: 'Other',
              selected: _isCustomTenure,
              onSelected: (_) {
                setState(() {
                  _isCustomTenure = true;
                  if (_customTenureController.text.trim().isEmpty) {
                    _customTenureController.text = '$_presetTenure';
                  }
                  _reconcileSchedule(today);
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _customTenureFocusNode.requestFocus();
                });
              },
            ),
          ],
        ),
        if (_isCustomTenure) ...[
          const SizedBox(height: V3Space.xs),
          _buildInlineNumericEditor(
            inputKey: V3LoanSheet.tenureCustomInputKey,
            controller: _customTenureController,
            focusNode: _customTenureFocusNode,
            semanticLabel: 'Custom tenure in months',
            hintText: '18',
            suffixText: 'months',
            hasError: validation.tenureError != null,
            onChanged: (_) {
              setState(() => _reconcileSchedule(today));
            },
          ),
        ],
        if (validation.tenureError != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3LoanSheet.tenureErrorKey,
            text: validation.tenureError!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              color: V3Colors.burnt,
            ),
          ),
        ],
        const SizedBox(height: V3Space.cardPadding),

        // 10. EMIS ALREADY PAID (`0, 3, 6, 12, 15`, `Other` typed number)
        _buildCapsLabel('EMIS ALREADY PAID'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            for (final p in kV3LoanPaidPresets)
              V3Chip(
                key: V3LoanSheet.paidChipKey(p),
                label: '$p',
                monoFigures: true,
                selected: !_isCustomPaid && _presetPaid == p,
                onSelected: p > effectiveTenureMax
                    ? null
                    : (_) {
                        setState(() {
                          _isCustomPaid = false;
                          _presetPaid = p;
                          _scheduleAuthority =
                              V3LoanScheduleAuthority.emisAlreadyPaid;
                          _reconcileSchedule(today);
                        });
                      },
              ),
            V3Chip(
              key: V3LoanSheet.paidOtherChipKey,
              label: 'Other',
              selected: _isCustomPaid,
              onSelected: (_) {
                setState(() {
                  _isCustomPaid = true;
                  if (_customPaidController.text.trim().isEmpty) {
                    _customPaidController.text = '$_presetPaid';
                  }
                  _scheduleAuthority =
                      V3LoanScheduleAuthority.emisAlreadyPaid;
                  _reconcileSchedule(today);
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _customPaidFocusNode.requestFocus();
                });
              },
            ),
          ],
        ),
        if (_isCustomPaid) ...[
          const SizedBox(height: V3Space.xs),
          _buildInlineNumericEditor(
            inputKey: V3LoanSheet.paidCustomInputKey,
            controller: _customPaidController,
            focusNode: _customPaidFocusNode,
            semanticLabel: 'EMIs already paid',
            hintText: '0',
            suffixText: 'paid',
            hasError: validation.paidError != null,
            onChanged: (_) {
              setState(() {
                _scheduleAuthority = V3LoanScheduleAuthority.emisAlreadyPaid;
                _reconcileSchedule(today);
              });
            },
          ),
        ],
        if (validation.paidError != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3LoanSheet.paidErrorKey,
            text: validation.paidError!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              color: V3Colors.burnt,
            ),
          ),
        ],
        const SizedBox(height: V3Space.xs),

        // 11. First EMI (`Aug 2025`, month picker)
        V3IncomeActionRow(
          rowKey: V3LoanSheet.firstEmiRowKey,
          label: 'First EMI',
          valueText: formatLoanMonthFullYear(_firstEmiMonth),
          showTopBorder: true,
          onTap: () => _openFirstEmiPicker(today),
        ),
        const SizedBox(height: V3Space.sm),

        // 12. Live `LAST EMI / LEFT TO PAY` card + `"Loan-free in ..."` shift
        _buildSummaryCard(context, preview),
        const SizedBox(height: V3Space.md),

        // 13. `LOANS, SHARE OF YOUR PAY` (`27% → 31%`, hidden when no regular pay)
        if (preview.shareOfPayTransition != null &&
            preview.shareOfPayTransition!.isKnown) ...[
          _buildShareOfPaySection(context, preview.shareOfPayTransition!),
          const SizedBox(height: V3Space.md),
        ],

        // 14. `OPTIONAL` block (`486:21595` & Card EMI variant)
        _buildOptionalSection(currencySymbol: household.currencySymbol),
        const SizedBox(height: V3Space.pageMargin),

        // 15. Actions (`Save loan` on Add; `Save changes`, `Close it early`, `Delete this loan` on Edit)
        if (embedded == null)
          V3Button.primary(
            key: V3LoanSheet.saveButtonKey,
            label: saveLabel,
            expand: true,
            onPressed: canSave ? save : null,
          ),
        if (widget.isEdit) ...[
          // V3.14d: inside the item sheet Close it early is on the view.
          if (!isClosedExisting && embedded == null) ...[
            const SizedBox(height: V3Space.sm),
            V3Button.secondary(
              key: V3LoanSheet.closeEarlyButtonKey,
              label: 'Close it early',
              expand: true,
              onPressed: _saving ? null : _handleCloseEarly,
            ),
          ],
          const SizedBox(height: V3Space.xs),
          V3DeleteLink(
            buttonKey: V3LoanSheet.deleteButtonKey,
            label: 'Delete this loan',
            onPressed: _saving ? null : _handleDeleteLoan,
          ),
        ],
      ],
    );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3LoanSheet.sheetKey,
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

    return V3LoanSheetShell(
      key: V3LoanSheet.sheetKey,
      topTrailing: topTrailing,
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: _handleCloseConfirmed,
      child: column,
    );
  }
}
