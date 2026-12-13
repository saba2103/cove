import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../accounts/account_maths.dart' show trackedAccountRefOrNull;
import '../../core/widgets/cove_undo_toast.dart';
import '../../features/expenses/expense_controller.dart';
import '../../sync/db/app_database.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_keypad.dart';
import '../widgets/v3_toast.dart';
import 'v3_add_sheet_frame.dart';
import 'v3_inline_mono_text.dart';
import 'v3_same_spend_sheet.dart';
import '../view/partner_words.dart';

/// Formats the stored payment method of [rawMethod] for v3 Spend rows & sheets
/// without inventing card digits (`'upi' -> 'UPI'`, `'cash' -> 'Cash'`,
/// `'card' -> 'Card'`, `'bank_transfer' -> 'Bank transfer'`, or the trimmed
/// custom label when present).
String? formatV3SpendPaymentMethodLabel(String? rawMethod) {
  if (rawMethod == null) return null;
  final trimmed = rawMethod.trim();
  if (trimmed.isEmpty) return null;
  switch (trimmed.toLowerCase()) {
    case 'upi':
      return 'UPI';
    case 'cash':
      return 'Cash';
    case 'card':
      return 'Card';
    case 'bank_transfer':
    case 'bank transfer':
      return 'Bank transfer';
    default:
      return trimmed;
  }
}

/// Formats the `<who>` segment (`"both of you"`, `"You"`, `<partnerName>`, or
/// `"just you"`) for a repeatable spend row (`486:11898`, `486:15859`).
String formatV3SpendWhoSegment(
  LocalExpense expense, {
  required V3HomeHeaderData header,
}) {
  if (expense.splitRatio < 0.0) {
    return 'just you';
  }
  if (header.partner != null &&
      expense.splitRatio > 0.0 &&
      expense.splitRatio < 1.0) {
    return 'both of you';
  }
  final byViewer = isSpendPaidByViewer(
    expense,
    currentUserId: header.currentUserId,
    viewerName: header.viewer.name,
  );
  if (byViewer) return 'You';
  return header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
}

/// Formats `<Category> · <who> · <how>` (omitting `<how>` cleanly when blank)
/// for `"Add again"` rows on the `+` picker and the `"Add again"` sheet sub-line.
String formatV3SpendRepeatMeta(
  LocalExpense expense, {
  required V3HomeHeaderData header,
  Map<String, LocalAccount>? accountsById,
}) {
  final category = resolveSpendCategoryLabel(expense.category);
  final who = formatV3SpendWhoSegment(expense, header: header);
  final how = accountsById != null
      ? resolveSpendPaidWithLabel(expense, accountsById: accountsById)
      : formatV3SpendPaymentMethodLabel(expense.paymentMethod);
  if (how == null) {
    return '$category · $who';
  }
  return '$category · $who · $how';
}

/// Shows a `3.2s` v3 Undo/info toast via [toastHost] when available, falling
/// back to [V3ToastHost.maybeOf] or [CoveUndoToast] / [ScaffoldMessenger].
void showV3AddFlowToast({
  required BuildContext context,
  required V3ToastHostState? toastHost,
  required String message,
  FutureOr<void> Function()? onUndo,
}) {
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  if (host != null && host.mounted) {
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
  if (!context.mounted) return;
  if (onUndo != null) {
    CoveUndoToast.show(
      context,
      message: message,
      actionLabel: 'Undo',
      onUndo: onUndo,
    );
    return;
  }
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Prefilled last-step Spend sheet opened when tapping an `"Add again"` row on
/// the v3 `+` picker (`486:15859` `Add again`, `V3.2c` item 3).
///
/// - Header: `<` back chevron + centred `"Add again"` inside [V3AddSheetFrame].
/// - Heading: [sourceExpense.title] (`"Namdhari’s"`), sub-line:
///   `"<Category> · <who> · <how>"`.
/// - Amount: starts empty (`""` -> muted `₹0` + burnt caret) unless
///   [initialRawAmount] is passed for deterministic goldens.
/// - Hint line: `"Last time ₹<amount>"` (computed from user records, never
///   storing new repeat metadata; `"Money left"` is omitted until Phase 3).
/// - Keypad: [V3Keypad] (`1–9`, `.`, `0`, `backspace`).
/// - Primary action: `"Save spend"` (disabled while empty / `0`), saving a new
///   `LocalExpense` with the repeated fields and showing a `3.2s` Undo toast.
class V3AddAgainSpendSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_again_spend_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_add_again_title');
  static const ValueKey<String> subLineKey =
      ValueKey<String>('v3_add_again_sub_line');
  static const ValueKey<String> hintLineKey =
      ValueKey<String>('v3_add_again_hint_line');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_add_again_save_button');

  final LocalExpense sourceExpense;
  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final VoidCallback? onNavigateToSpends;
  final V3ToastHostState? toastHost;
  final String initialRawAmount;

  const V3AddAgainSpendSheet({
    super.key,
    required this.sourceExpense,
    this.onBack,
    this.onClose,
    this.onNavigateToSpends,
    this.toastHost,
    this.initialRawAmount = '',
  });

  @override
  ConsumerState<V3AddAgainSpendSheet> createState() =>
      _V3AddAgainSpendSheetState();
}

class _V3AddAgainSpendSheetState extends ConsumerState<V3AddAgainSpendSheet> {
  late String _rawAmount;
  int _shakeTrigger = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _rawAmount = widget.initialRawAmount;
  }

  double get _amount => parseV3KeypadAmount(_rawAmount);

  void _handleDigit(int digit) {
    final result = applyV3KeypadDigit(_rawAmount, digit);
    if (result.exceededMax) {
      setState(() => _shakeTrigger += 1);
      return;
    }
    if (result.raw != _rawAmount) {
      setState(() => _rawAmount = result.raw);
    }
  }

  void _handleDecimal() {
    final next = applyV3KeypadDecimalPoint(_rawAmount);
    if (next != _rawAmount) {
      setState(() => _rawAmount = next);
    }
  }

  void _handleBackspace() {
    final next = applyV3KeypadBackspace(_rawAmount);
    if (next != _rawAmount) {
      setState(() => _rawAmount = next);
    }
  }

  void _handleClearAll() {
    if (_rawAmount.isNotEmpty) {
      setState(() => _rawAmount = '');
    }
  }

  void _closeSheet() {
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleSave() async {
    final amount = _amount;
    if (amount <= 0.0 || _saving) return;

    final allSpends = ref.read(v3AllDayToDaySpendsProvider);
    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    final header = ref.read(v3HomeHeaderProvider);

    final sameSpend = detectSameSpend(
      title: widget.sourceExpense.title,
      amount: amount,
      expenses: allSpends,
      now: now,
      timeZoneOffset: tzOffset,
    );

    if (sameSpend != null) {
      final decision = await V3SameSpendSheet.show(
        context: context,
        existingSpend: sameSpend,
        header: header,
        timeZoneOffset: tzOffset,
        now: now,
      );
      if (!mounted) return;
      if (decision != V3SameSpendDecision.addAgain) {
        if (decision == V3SameSpendDecision.dontAdd) {
          widget.onNavigateToSpends?.call();
          showV3AddFlowToast(
            context: context,
            toastHost: widget.toastHost,
            message: 'Not added. The first one stays.',
          );
          _closeSheet();
        }
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final src = widget.sourceExpense;
      final visibility =
          ExpenseVisibilityExtension.fromSplitRatio(src.splitRatio);
      final cleanCategory = cleanExpenseCategoryName(src.category);
      final notes = extractExpenseNotes(src.category);
      final controller = ref.read(expenseControllerProvider);
      // V3.16g: a new spend never lands on a stopped account.
      final accountRef = trackedAccountRefOrNull(
        src.accountRef,
        ref.read(v3AccountsByIdMapProvider),
      );

      final createdId = await controller.logExpense(
        title: src.title,
        amount: amount,
        currency: src.currency,
        expenseDate: now,
        paidBy: src.paidBy,
        category: cleanCategory,
        notes: notes,
        paymentMethod: src.paymentMethod,
        accountRef: accountRef,
        visibility: visibility,
      );

      ref.read(v3LastSavedSpendPaymentProvider.notifier).recordSave(
            paymentMethod: src.paymentMethod ?? '',
            accountRef: accountRef,
            savedAt: now,
          );

      if (!mounted) return;

      final monthKey = formatBudgetMonthKey(now);
      final monthSpends = ref.read(v3MonthSpendsProvider(monthKey));
      final monthBudget = ref.read(v3BudgetForMonthProvider(monthKey));
      final totalsAfter = computeMonthSpendTotals(
        month: monthKey,
        expenses: monthSpends,
        monthBudget: monthBudget,
        now: now,
        timeZoneOffset: tzOffset,
      );

      final categoryLabel = resolveSpendCategoryLabel(src.category);
      final toastMsg = totalsAfter.isOverBudget
          ? 'Saved. ${totalsAfter.monthName} is ₹${formatCoveAmount(totalsAfter.overBy)} over.'
          : 'Saved ₹${formatCoveAmount(amount)} on $categoryLabel';

      showV3AddFlowToast(
        context: context,
        toastHost: widget.toastHost,
        message: toastMsg,
        onUndo: () async {
          await controller.deleteExpense(
            createdId,
            visibility: visibility,
          );
        },
      );
      _closeSheet();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildHintLine(BuildContext context) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final lastTimeHint = computeLastTimeHint(
      title: widget.sourceExpense.title,
      expenses: allSpends,
    );
    final lastAmount = lastTimeHint?.amount ?? widget.sourceExpense.amount;
    final lastText = 'Last time ₹${formatCoveAmount(lastAmount)}';

    final now = ref.watch(homeClockNowProvider);
    final monthKey = formatBudgetMonthKey(now);
    final monthSpends = ref.watch(v3MonthSpendsProvider(monthKey));
    final monthBudget = ref.watch(v3BudgetForMonthProvider(monthKey));
    final liveHint = _amount > 0.0
        ? resolveAddSpendHint(
            amount: _amount,
            monthSpends: monthSpends,
            monthBudget: monthBudget,
            month: monthKey,
            selectedCategory: widget.sourceExpense.category,
          )
        : null;

    final baseProse = V3Text.secondary
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    final baseMono = V3Text.secondary
        .copyWith(
          fontFamily: V3Text.monoFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: V3Colors.graphite,
        )
        .resolveBold(context);

    if (liveHint == null) {
      return V3InlineMonoText(
        key: V3AddAgainSpendSheet.hintLineKey,
        text: lastText,
        proseStyle: baseProse,
        monoStyle: baseMono,
      );
    }

    final warnColor = liveHint.isWarning ? V3Colors.burnt : V3Colors.ink;
    final warnWeight =
        liveHint.isWarning ? FontWeight.w600 : FontWeight.w500;
    final warnProse = V3Text.secondary
        .copyWith(color: warnColor, fontWeight: warnWeight)
        .resolveBold(context);
    final warnMono = V3Text.secondary
        .copyWith(
          fontFamily: V3Text.monoFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: warnColor,
          fontWeight: warnWeight,
        )
        .resolveBold(context);

    return Text.rich(
      key: V3AddAgainSpendSheet.hintLineKey,
      TextSpan(
        children: [
          ...V3InlineMonoText.buildSpans(
            input: '$lastText. ',
            prose: baseProse,
            mono: baseMono,
          ),
          ...V3InlineMonoText.buildSpans(
            input: liveHint.text,
            prose: warnProse,
            mono: warnMono,
          ),
        ],
      ),
      style: baseProse,
    );
  }

  @override
  Widget build(BuildContext context) {
    final header = ref.watch(v3HomeHeaderProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);
    final subLine = formatV3SpendRepeatMeta(
      widget.sourceExpense,
      header: header,
      accountsById: accountsById,
    );
    final canSave = _amount > 0.0 && !_saving;

    return V3AddSheetFrame(
      key: V3AddAgainSpendSheet.sheetKey,
      headerTitle: 'Add again',
      hasUnsavedInput: _rawAmount.isNotEmpty,
      onBack: widget.onBack,
      onCloseConfirmed: _closeSheet,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.sourceExpense.title,
              key: V3AddAgainSpendSheet.titleKey,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3AddAgainSpendSheet.subLineKey,
            text: subLine,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3KeypadAmountReadout(
            rawAmount: _rawAmount,
            shakeTrigger: _shakeTrigger,
          ),
          const SizedBox(height: V3Space.sm),
          _buildHintLine(context),
          const SizedBox(height: V3Space.md),
          V3Keypad(
            onDigit: _handleDigit,
            onDecimalPoint: _handleDecimal,
            onBackspace: _handleBackspace,
            onClearAll: _handleClearAll,
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.primary(
            key: V3AddAgainSpendSheet.saveButtonKey,
            label: 'Save spend',
            expand: true,
            onPressed: canSave ? _handleSave : null,
          ),
        ],
      ),
    );
  }
}
