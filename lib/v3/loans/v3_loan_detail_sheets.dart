import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_account_chips.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../add/v3_add.dart';
import '../bills/bill_sheet_helpers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/v3_income_pickers.dart'
    show V3IncomeActionRow, V3IncomeAmountField;
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'loan_page_helpers.dart';

/// Typed result wrapper distinguishing sheet dismissal (`null`) from an explicit
/// save or clear (`V3LoanSheetEditResult(value)` where `value` may be `null`
/// when an optional field is cleared).
@immutable
class V3LoanSheetEditResult<T> {
  final T value;
  const V3LoanSheetEditResult(this.value);
}

/// Result returned by [V3LoanInterestSheet].
@immutable
class V3LoanInterestSelection {
  final CommitmentInterestKind? interestKind;
  final double? interestRate;

  const V3LoanInterestSelection({
    required this.interestKind,
    required this.interestRate,
  });

  const V3LoanInterestSelection.cleared()
      : interestKind = null,
        interestRate = null;
}

/// Inline text editor sheet for `Lender`, `Card`, `Loan account` (`<= 4` digits),
/// and `Order number` (`V3.4g` item 4).
///
/// Enforces Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) when dismissed
/// with unsaved text edits, and Rule 7 (`"No account numbers. Ever."`) by
/// rejecting more than 4 digits on `Loan account`.
class V3LoanTextFieldSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_text_field_sheet');
  static const ValueKey<String> cardAccountChipsKey =
      ValueKey<String>('v3_loan_text_field_card_chips');
  static const ValueKey<String> openAccountRowKey =
      ValueKey<String>('v3_loan_card_open_account_row');
  static const ValueKey<String> inputKey =
      ValueKey<String>('v3_loan_text_field_input');
  static const ValueKey<String> errorKey =
      ValueKey<String>('v3_loan_text_field_error');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_loan_text_field_clear');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_loan_text_field_save');

  final String title;
  final String capsLabel;
  final String? initialValue;
  final String hintText;
  final String? helperNote;
  final bool last4DigitsOnly;
  final bool monoInput;
  final bool showCardAccountChips;
  final String? initialAccountRef;
  final V3ToastHostState? toastHost;
  final ValueChanged<V3LoanSheetEditResult<String?>> onSaved;
  final ValueChanged<V3LoanSheetEditResult<({String? text, String? accountRef})>>?
      onSavedCard;
  final VoidCallback onCancel;

  const V3LoanTextFieldSheet({
    super.key,
    required this.title,
    required this.capsLabel,
    required this.initialValue,
    required this.hintText,
    this.helperNote,
    this.last4DigitsOnly = false,
    this.monoInput = false,
    this.showCardAccountChips = false,
    this.initialAccountRef,
    this.toastHost,
    required this.onSaved,
    this.onSavedCard,
    required this.onCancel,
  });

  static Future<V3LoanSheetEditResult<String?>?> show({
    required BuildContext context,
    required String title,
    required String capsLabel,
    required String? initialValue,
    required String hintText,
    String? helperNote,
    bool last4DigitsOnly = false,
    bool monoInput = false,
  }) {
    return V3Sheet.show<V3LoanSheetEditResult<String?>>(
      context: context,
      barrierLabel: 'Dismiss $title sheet',
      builder: (dialogContext) => V3LoanTextFieldSheet(
        title: title,
        capsLabel: capsLabel,
        initialValue: initialValue,
        hintText: hintText,
        helperNote: helperNote,
        last4DigitsOnly: last4DigitsOnly,
        monoInput: monoInput,
        onSaved: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  static Future<V3LoanSheetEditResult<({String? text, String? accountRef})>?>
      showCardPicker({
    required BuildContext context,
    required String? initialLender,
    required String? initialAccountRef,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<
        V3LoanSheetEditResult<({String? text, String? accountRef})>>(
      context: context,
      barrierLabel: 'Dismiss Card sheet',
      builder: (dialogContext) => V3LoanTextFieldSheet(
        title: 'Card',
        capsLabel: 'LENDER',
        initialValue: initialLender,
        hintText: 'Amex card',
        showCardAccountChips: true,
        initialAccountRef: initialAccountRef,
        toastHost: resolvedHost,
        onSaved: (_) {},
        onSavedCard: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3LoanTextFieldSheet> createState() => _V3LoanTextFieldSheetState();
}

class _V3LoanTextFieldSheetState extends State<V3LoanTextFieldSheet> {
  late final String _initialTrimmed;
  late final String? _initialAccountRef;
  String? _selectedAccountRef;
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    _initialTrimmed = widget.initialValue?.trim() ?? '';
    final cleanAcc = widget.initialAccountRef?.trim();
    _initialAccountRef =
        (cleanAcc != null && cleanAcc.isNotEmpty) ? cleanAcc : null;
    _selectedAccountRef = _initialAccountRef;
    _controller = TextEditingController(text: _initialTrimmed);
    _focusNode = FocusNode()..addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges =>
      _controller.text.trim() != _initialTrimmed ||
      _selectedAccountRef != _initialAccountRef;

  String? _validateLast4(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(trimmed) || trimmed.length > 4) {
      return 'Last 4 digits only. No account numbers. Ever.';
    }
    return null;
  }

  Future<void> _requestClose() async {
    if (_promptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_hasUnsavedChanges) {
      if (mounted) widget.onCancel();
      return;
    }
    _promptOpen = true;
    final discard = await V3DiscardConfirmSheet.show(context);
    _promptOpen = false;
    if (discard && mounted) {
      widget.onCancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final raw = _controller.text;
    final errorText = widget.last4DigitsOnly ? _validateLast4(raw) : null;
    final canSave = errorText == null;
    final isFocused = _focusNode.hasFocus;

    final fieldStyle = widget.monoInput || widget.last4DigitsOnly
        ? V3Text.monoCard.copyWith(color: V3Colors.ink)
        : V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          );
    final hintStyle = widget.monoInput || widget.last4DigitsOnly
        ? V3Text.monoCard.copyWith(color: V3Colors.ghostLarge)
        : V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ghostLarge,
          );

    final sheet = V3Sheet(
      key: V3LoanTextFieldSheet.sheetKey,
      title: widget.title,
      onDismiss: _requestClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.helperNote != null) ...[
            Text(
              widget.helperNote!,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.md),
          ],
          if (widget.showCardAccountChips) ...[
            V3AccountChips(
              key: V3LoanTextFieldSheet.cardAccountChipsKey,
              place: AccountChipPlace.cardEmi,
              selectedAccountId: _selectedAccountRef,
              toastHost: widget.toastHost,
              onSelected: (nextAccountId) {
                setState(() => _selectedAccountRef = nextAccountId);
              },
            ),
            if (_selectedAccountRef != null)
              Consumer(
                builder: (rowContext, ref, _) {
                  final acc =
                      ref.watch(v3RawAccountByIdProvider(_selectedAccountRef!));
                  if (acc == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: V3Space.gridGap),
                    child: V3IncomeActionRow(
                      rowKey: V3LoanTextFieldSheet.openAccountRowKey,
                      label: 'Card page',
                      valueText: 'Open',
                      showTopBorder: true,
                      onTap: () {
                        final rootContext = Navigator.of(rowContext).context;
                        final targetId = acc.id;
                        widget.onCancel();
                        if (rootContext.mounted) {
                          unawaited(
                            openAccountPage(
                              rootContext,
                              targetId,
                              fallbackKind: AccountKind.card,
                              fallbackAccount: acc,
                            ),
                          );
                        }
                      },
                    ),
                  );
                },
              ),
            const SizedBox(height: V3Space.md),
          ],
          Text(
            widget.capsLabel,
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: errorText != null
                      ? V3Colors.burnt
                      : (isFocused ? V3Colors.ink : V3Colors.midMark),
                  width: isFocused ? V3Size.iconStroke : V3Size.hairline,
                ),
              ),
            ),
            padding: const EdgeInsets.only(bottom: V3Space.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.last4DigitsOnly) ...[
                  Text(
                    '••',
                    style: V3Text.planTitle.copyWith(
                      fontWeight: FontWeight.w500,
                      color: V3Colors.graphite,
                    ),
                  ),
                  const SizedBox(width: V3Space.xxs),
                ],
                Expanded(
                  child: TextField(
                    key: V3LoanTextFieldSheet.inputKey,
                    controller: _controller,
                    focusNode: _focusNode,
                    autofocus: false,
                    keyboardType: widget.last4DigitsOnly
                        ? TextInputType.number
                        : TextInputType.text,
                    textCapitalization: widget.last4DigitsOnly || widget.monoInput
                        ? TextCapitalization.characters
                        : TextCapitalization.words,
                    style: fieldStyle,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: widget.hintText,
                      hintStyle: hintStyle,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                const V3Icon(
                  icon: V3IconKey.edit,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
          if (errorText != null) ...[
            const SizedBox(height: V3Space.sm),
            V3InlineMonoText(
              key: V3LoanTextFieldSheet.errorKey,
              text: errorText,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.burnt),
              monoStyle: V3Text.secondary.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                color: V3Colors.burnt,
              ),
            ),
          ],
          if (_initialTrimmed.isNotEmpty ||
              (widget.showCardAccountChips && _initialAccountRef != null)) ...[
            const SizedBox(height: V3Space.sm),
            Align(
              alignment: Alignment.centerRight,
              child: V3Button.quiet(
                key: V3LoanTextFieldSheet.clearButtonKey,
                label: 'Clear',
                onPressed: () {
                  if (widget.onSavedCard != null) {
                    widget.onSavedCard!(
                      const V3LoanSheetEditResult<
                          ({String? text, String? accountRef})>(
                        (text: null, accountRef: null),
                      ),
                    );
                  } else {
                    widget.onSaved(const V3LoanSheetEditResult<String?>(null));
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanTextFieldSheet.saveButtonKey,
            label: 'Save',
            expand: true,
            onPressed: canSave
                ? () {
                    final cleaned = _controller.text.trim();
                    final textOrNull = cleaned.isEmpty ? null : cleaned;
                    if (widget.onSavedCard != null) {
                      widget.onSavedCard!(
                        V3LoanSheetEditResult<
                            ({String? text, String? accountRef})>((
                          text: textOrNull,
                          accountRef: _selectedAccountRef,
                        )),
                      );
                    } else {
                      widget.onSaved(
                        V3LoanSheetEditResult<String?>(textOrNull),
                      );
                    }
                  }
                : null,
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _requestClose();
      },
      child: sheet,
    );
  }
}

/// Rupee amount editor sheet for `Loan amount` and `Bought for` (`V3.4g` item 4).
class V3LoanAmountFieldSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_amount_field_sheet');
  static const ValueKey<String> inputKey =
      ValueKey<String>('v3_loan_amount_field_input');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_loan_amount_field_clear');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_loan_amount_field_save');

  final String title;
  final String capsLabel;
  final double? initialAmount;
  final ValueChanged<V3LoanSheetEditResult<double?>> onSaved;
  final VoidCallback onCancel;

  const V3LoanAmountFieldSheet({
    super.key,
    required this.title,
    required this.capsLabel,
    required this.initialAmount,
    required this.onSaved,
    required this.onCancel,
  });

  static Future<V3LoanSheetEditResult<double?>?> show({
    required BuildContext context,
    required String title,
    required String capsLabel,
    required double? initialAmount,
  }) {
    return V3Sheet.show<V3LoanSheetEditResult<double?>>(
      context: context,
      barrierLabel: 'Dismiss $title sheet',
      builder: (dialogContext) => V3LoanAmountFieldSheet(
        title: title,
        capsLabel: capsLabel,
        initialAmount: initialAmount,
        onSaved: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3LoanAmountFieldSheet> createState() => _V3LoanAmountFieldSheetState();
}

class _V3LoanAmountFieldSheetState extends State<V3LoanAmountFieldSheet> {
  late final String _initialText;
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    _initialText = (widget.initialAmount != null &&
            widget.initialAmount!.isFinite &&
            widget.initialAmount! > 0)
        ? formatBillAmountForField(widget.initialAmount!)
        : '';
    _controller = TextEditingController(text: _initialText);
    _focusNode = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges => _controller.text.trim() != _initialText;

  ({double? amount, bool isValid}) _evaluate() {
    final cleaned =
        _controller.text.replaceAll(',', '').replaceAll('₹', '').trim();
    if (cleaned.isEmpty) {
      return (amount: null, isValid: true);
    }
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed <= 0) {
      return (amount: null, isValid: false);
    }
    return (amount: parsed, isValid: true);
  }

  Future<void> _requestClose() async {
    if (_promptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_hasUnsavedChanges) {
      if (mounted) widget.onCancel();
      return;
    }
    _promptOpen = true;
    final discard = await V3DiscardConfirmSheet.show(context);
    _promptOpen = false;
    if (discard && mounted) {
      widget.onCancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final eval = _evaluate();

    final sheet = V3Sheet(
      key: V3LoanAmountFieldSheet.sheetKey,
      title: widget.title,
      onDismiss: _requestClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3IncomeAmountField(
            fieldKey: V3LoanAmountFieldSheet.inputKey,
            capsLabel: widget.capsLabel,
            semanticLabel: '${widget.title} in rupees',
            controller: _controller,
            focusNode: _focusNode,
            largeFigure: true,
            onChanged: (_) => setState(() {}),
          ),
          if (_initialText.isNotEmpty) ...[
            const SizedBox(height: V3Space.sm),
            Align(
              alignment: Alignment.centerRight,
              child: V3Button.quiet(
                key: V3LoanAmountFieldSheet.clearButtonKey,
                label: 'Clear',
                onPressed: () =>
                    widget.onSaved(const V3LoanSheetEditResult<double?>(null)),
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanAmountFieldSheet.saveButtonKey,
            label: 'Save',
            expand: true,
            onPressed: eval.isValid
                ? () => widget.onSaved(V3LoanSheetEditResult<double?>(eval.amount))
                : null,
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _requestClose();
      },
      child: sheet,
    );
  }
}

/// Interest rate / `No-cost` picker sheet for `Interest rate` (bank/merchant)
/// and `Interest` (card EMI) (`V3.4g` item 4).
class V3LoanInterestSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_interest_sheet');
  static const ValueKey<String> rateModeChipKey =
      ValueKey<String>('v3_loan_interest_mode_rate');
  static const ValueKey<String> noCostModeChipKey =
      ValueKey<String>('v3_loan_interest_mode_no_cost');
  static const ValueKey<String> rateInputKey =
      ValueKey<String>('v3_loan_interest_rate_input');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_loan_interest_clear');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_loan_interest_save');

  final String title;
  final CommitmentInterestKind? initialKind;
  final double? initialRate;
  final ValueChanged<V3LoanSheetEditResult<V3LoanInterestSelection>> onSaved;
  final VoidCallback onCancel;

  const V3LoanInterestSheet({
    super.key,
    required this.title,
    required this.initialKind,
    required this.initialRate,
    required this.onSaved,
    required this.onCancel,
  });

  static Future<V3LoanSheetEditResult<V3LoanInterestSelection>?> show({
    required BuildContext context,
    required String title,
    required CommitmentInterestKind? initialKind,
    required double? initialRate,
  }) {
    return V3Sheet.show<V3LoanSheetEditResult<V3LoanInterestSelection>>(
      context: context,
      barrierLabel: 'Dismiss $title sheet',
      builder: (dialogContext) => V3LoanInterestSheet(
        title: title,
        initialKind: initialKind,
        initialRate: initialRate,
        onSaved: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3LoanInterestSheet> createState() => _V3LoanInterestSheetState();
}

class _V3LoanInterestSheetState extends State<V3LoanInterestSheet> {
  late CommitmentInterestKind _mode;
  late final String _initialRateText;
  late final bool _hadInitialValue;
  late final TextEditingController _rateCtrl;
  late final FocusNode _rateFocus;
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    _hadInitialValue = widget.initialKind == CommitmentInterestKind.noCost ||
        (widget.initialRate != null && widget.initialRate! > 0);
    _mode = widget.initialKind ?? CommitmentInterestKind.rate;
    _initialRateText = (widget.initialRate != null &&
            widget.initialRate!.isFinite &&
            widget.initialRate! > 0)
        ? formatCleanInterestPercent(widget.initialRate!)
        : '';
    _rateCtrl = TextEditingController(text: _initialRateText);
    _rateFocus = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _rateFocus
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges =>
      _mode != (widget.initialKind ?? CommitmentInterestKind.rate) ||
      _rateCtrl.text.trim() != _initialRateText;

  ({V3LoanInterestSelection? selection, bool isValid}) _evaluate() {
    if (_mode == CommitmentInterestKind.noCost) {
      return (
        selection: const V3LoanInterestSelection(
          interestKind: CommitmentInterestKind.noCost,
          interestRate: 0.0,
        ),
        isValid: true,
      );
    }
    final cleaned = _rateCtrl.text.replaceAll('%', '').trim();
    if (cleaned.isEmpty) {
      return (
        selection: const V3LoanInterestSelection.cleared(),
        isValid: true,
      );
    }
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed <= 0 || parsed > 100) {
      return (selection: null, isValid: false);
    }
    return (
      selection: V3LoanInterestSelection(
        interestKind: CommitmentInterestKind.rate,
        interestRate: parsed,
      ),
      isValid: true,
    );
  }

  Future<void> _requestClose() async {
    if (_promptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_hasUnsavedChanges) {
      if (mounted) widget.onCancel();
      return;
    }
    _promptOpen = true;
    final discard = await V3DiscardConfirmSheet.show(context);
    _promptOpen = false;
    if (discard && mounted) {
      widget.onCancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final eval = _evaluate();
    final isFocused = _rateFocus.hasFocus;

    final sheet = V3Sheet(
      key: V3LoanInterestSheet.sheetKey,
      title: widget.title,
      onDismiss: _requestClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3LoanInterestSheet.rateModeChipKey,
                label: 'Interest rate',
                selected: _mode == CommitmentInterestKind.rate,
                onSelected: (_) =>
                    setState(() => _mode = CommitmentInterestKind.rate),
              ),
              V3Chip(
                key: V3LoanInterestSheet.noCostModeChipKey,
                label: 'No-cost',
                selected: _mode == CommitmentInterestKind.noCost,
                onSelected: (_) =>
                    setState(() => _mode = CommitmentInterestKind.noCost),
              ),
            ],
          ),
          if (_mode == CommitmentInterestKind.rate) ...[
            const SizedBox(height: V3Space.lg),
            Text(
              'INTEREST RATE',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isFocused ? V3Colors.ink : V3Colors.midMark,
                    width: isFocused ? V3Size.iconStroke : V3Size.hairline,
                  ),
                ),
              ),
              padding: const EdgeInsets.only(bottom: V3Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: TextField(
                      key: V3LoanInterestSheet.rateInputKey,
                      controller: _rateCtrl,
                      focusNode: _rateFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      style: V3Text.monoWidget.copyWith(color: V3Colors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: '9.5',
                        hintStyle: V3Text.monoWidget.copyWith(
                          color: V3Colors.ghostLarge,
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  Text(
                    '% a year',
                    style: V3Text.cardTitle.copyWith(
                      fontWeight: FontWeight.w500,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_hadInitialValue) ...[
            const SizedBox(height: V3Space.sm),
            Align(
              alignment: Alignment.centerRight,
              child: V3Button.quiet(
                key: V3LoanInterestSheet.clearButtonKey,
                label: 'Clear',
                onPressed: () => widget.onSaved(
                  const V3LoanSheetEditResult<V3LoanInterestSelection>(
                    V3LoanInterestSelection.cleared(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanInterestSheet.saveButtonKey,
            label: 'Save',
            expand: true,
            onPressed: eval.isValid && eval.selection != null
                ? () => widget.onSaved(
                      V3LoanSheetEditResult<V3LoanInterestSelection>(
                        eval.selection!,
                      ),
                    )
                : null,
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _requestClose();
      },
      child: sheet,
    );
  }
}

/// `"How it’s paid"` + `"PAID FROM"` picker sheet opened from `"Pays from"`
/// (`V3.4g` item 4 & `V3.5d` item 2; chips `Auto-debit` / `I pay it` +
/// [V3AccountChips]).
class V3LoanHowPaidSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_how_paid_sheet');
  static const ValueKey<String> autoDebitChipKey =
      ValueKey<String>('v3_loan_how_paid_auto');
  static const ValueKey<String> manualChipKey =
      ValueKey<String>('v3_loan_how_paid_manual');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_loan_how_paid_account_chips');
  static const ValueKey<String> openAccountRowKey =
      ValueKey<String>('v3_loan_how_paid_open_account_row');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_loan_how_paid_done');

  final CommitmentLoanType loanType;
  final CommitmentMarkedHow initialMarkedHow;
  final String? initialAccountRef;
  final int dueDay;
  final String? lender;
  final V3ToastHostState? toastHost;
  final ValueChanged<CommitmentMarkedHow> onDone;
  final ValueChanged<({CommitmentMarkedHow markedHow, String? accountRef})>?
      onDoneWithAccount;
  final VoidCallback onCancel;

  const V3LoanHowPaidSheet({
    super.key,
    required this.loanType,
    required this.initialMarkedHow,
    this.initialAccountRef,
    required this.dueDay,
    required this.lender,
    this.toastHost,
    required this.onDone,
    this.onDoneWithAccount,
    required this.onCancel,
  });

  static Future<CommitmentMarkedHow?> show({
    required BuildContext context,
    required CommitmentLoanType loanType,
    required CommitmentMarkedHow initialMarkedHow,
    required int dueDay,
    required String? lender,
  }) {
    return V3Sheet.show<CommitmentMarkedHow>(
      context: context,
      barrierLabel: 'Dismiss how paid picker',
      builder: (dialogContext) => V3LoanHowPaidSheet(
        loanType: loanType,
        initialMarkedHow: initialMarkedHow,
        dueDay: dueDay,
        lender: lender,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  static Future<({CommitmentMarkedHow markedHow, String? accountRef})?>
      showWithAccount({
    required BuildContext context,
    required CommitmentLoanType loanType,
    required CommitmentMarkedHow initialMarkedHow,
    required String? initialAccountRef,
    required int dueDay,
    required String? lender,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<({CommitmentMarkedHow markedHow, String? accountRef})>(
      context: context,
      barrierLabel: 'Dismiss how paid picker',
      builder: (dialogContext) => V3LoanHowPaidSheet(
        loanType: loanType,
        initialMarkedHow: initialMarkedHow,
        initialAccountRef: initialAccountRef,
        dueDay: dueDay,
        lender: lender,
        toastHost: resolvedHost,
        onDone: (_) {},
        onDoneWithAccount: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  ConsumerState<V3LoanHowPaidSheet> createState() => _V3LoanHowPaidSheetState();
}

class _V3LoanHowPaidSheetState extends ConsumerState<V3LoanHowPaidSheet> {
  late CommitmentMarkedHow _selected;
  String? _selectedAccountRef;

  bool get _isCardEmi => widget.loanType == CommitmentLoanType.cardEmi;

  @override
  void initState() {
    super.initState();
    _selected =
        _isCardEmi ? CommitmentMarkedHow.manual : widget.initialMarkedHow;
    final cleanAcc = widget.initialAccountRef?.trim();
    _selectedAccountRef =
        (cleanAcc != null && cleanAcc.isNotEmpty) ? cleanAcc : null;
  }

  @override
  Widget build(BuildContext context) {
    final style = resolveLoanPaymentStyle(
      loanType: widget.loanType,
      markedHow: _selected,
    );
    final linkedCard = (_isCardEmi && _selectedAccountRef != null)
        ? ref.watch(v3RawAccountByIdProvider(_selectedAccountRef!))
        : null;
    final helperLine = formatLoanHeroStyleLine(
      style: style,
      dueDay: widget.dueDay,
      lender: widget.lender,
      linkedCard: linkedCard,
    );

    return V3Sheet(
      key: V3LoanHowPaidSheet.sheetKey,
      title: 'How it’s paid',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              if (!_isCardEmi)
                V3Chip(
                  key: V3LoanHowPaidSheet.autoDebitChipKey,
                  label: 'Auto-debit',
                  selected: _selected == CommitmentMarkedHow.auto,
                  onSelected: (_) =>
                      setState(() => _selected = CommitmentMarkedHow.auto),
                ),
              V3Chip(
                key: V3LoanHowPaidSheet.manualChipKey,
                label: 'I pay it',
                selected: _selected == CommitmentMarkedHow.manual,
                onSelected: (_) =>
                    setState(() => _selected = CommitmentMarkedHow.manual),
              ),
            ],
          ),
          if (!_isCardEmi && widget.onDoneWithAccount != null) ...[
            const SizedBox(height: V3Space.md),
            V3AccountChips(
              key: V3LoanHowPaidSheet.accountChipsKey,
              place: AccountChipPlace.bankLoan,
              selectedAccountId: _selectedAccountRef,
              toastHost: widget.toastHost,
              onSelected: (nextAccountId) {
                setState(() => _selectedAccountRef = nextAccountId);
              },
            ),
            if (_selectedAccountRef != null)
              Consumer(
                builder: (rowContext, ref, _) {
                  final acc =
                      ref.watch(v3RawAccountByIdProvider(_selectedAccountRef!));
                  if (acc == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: V3Space.gridGap),
                    child: V3IncomeActionRow(
                      rowKey: V3LoanHowPaidSheet.openAccountRowKey,
                      label: 'Account page',
                      valueText: 'Open',
                      showTopBorder: true,
                      onTap: () {
                        final rootContext = Navigator.of(rowContext).context;
                        final targetId = acc.id;
                        widget.onCancel();
                        if (rootContext.mounted) {
                          unawaited(
                            openAccountPage(
                              rootContext,
                              targetId,
                              fallbackKind: AccountKind.bank,
                              fallbackAccount: acc,
                            ),
                          );
                        }
                      },
                    ),
                  );
                },
              ),
          ],
          const SizedBox(height: V3Space.cardPadding),
          V3InlineMonoText(
            text: helperLine,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanHowPaidSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () {
              if (widget.onDoneWithAccount != null) {
                widget.onDoneWithAccount!((
                  markedHow: _selected,
                  accountRef: _selectedAccountRef,
                ));
              } else {
                widget.onDone(_selected);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Full EMI history page opened from `"All N EMIs ->"` on [V3LoanPage]
/// (`V3.4g` item 3: *"All 15 EMIs which opens the full list (a simple page or
/// sheet in the same style)"*).
///
/// Built on [V3Scaffold.slivers] so even 60–360 installments scroll smoothly
/// without jank while keeping [V3Nav] visible.
class V3LoanAllEmisPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_loan_all_emis_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_loan_all_emis_back_button');

  static ValueKey<String> rowKey(String dueOn) =>
      ValueKey<String>('v3_loan_all_emis_row_$dueOn');

  final String subscriptionId;
  final bool hasBottomNav;
  final ValueChanged<V3LoanHistoryRow>? onTapMissedRow;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3LoanAllEmisPage({
    super.key,
    required this.subscriptionId,
    this.hasBottomNav = true,
    this.onTapMissedRow,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    required String subscriptionId,
    bool hasBottomNav = true,
    ValueChanged<V3LoanHistoryRow>? onTapMissedRow,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3LoanAllEmisPage(
          subscriptionId: subscriptionId,
          hasBottomNav: hasBottomNav,
          onTapMissedRow: onTapMissedRow,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3LoanAllEmisPage> createState() => _V3LoanAllEmisPageState();
}

class _V3LoanAllEmisPageState extends ConsumerState<V3LoanAllEmisPage> {
  static const double _kBackHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;

  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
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
    await V3AddFlow.show(context, anchor: now);
  }

  @override
  Widget build(BuildContext context) {
    final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
    final accounts = ref.watch(v3FilteredAccountsProvider);
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : 'Ancy';

    final sub = subscriptions
        .where((s) => s.id == widget.subscriptionId)
        .firstOrNull;

    final topInset = MediaQuery.paddingOf(context).top;
    final topPad = math.max(
      V3Space.headerTop - _kBackHitOverhang,
      topInset + V3Space.md,
    );

    final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final Widget? bottomBar = showStandaloneBottomNav
        ? Semantics(
            sortKey: const OrdinalSortKey(20.0),
            container: true,
            explicitChildNodes: true,
            child: Builder(
              builder: (navContext) => V3Nav(
                selected: V3NavPlace.money,
                onSelect: (place) => _handleNavSelect(navContext, place),
                onAdd: () => _handleNavAdd(navContext),
              ),
            ),
          )
        : null;

    final backShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    final backButton = Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        offset: const Offset(-V3Space.sm, 0),
        child: Semantics(
          button: true,
          enabled: true,
          label: 'Back',
          onTap: () => Navigator.of(context).maybePop(),
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: V3LoanAllEmisPage.backButtonKey,
              customBorder: backShape,
              onTap: () => Navigator.of(context).maybePop(),
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: V3Space.sm),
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
      ),
    );

    if (sub == null) {
      return V3Scaffold(
        key: V3LoanAllEmisPage.pageKey,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: backButton,
        body: Text(
          'No EMIs yet.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final data = computeLoanPageViewData(
      subscription: sub,
      payments: payments,
      accounts: accounts,
      now: now,
      viewerRole: viewerRole,
      partnerName: partnerName,
      timeZoneOffset: tzOffset,
      homeCreatorId: homeCreatorId,
    );

    if (data == null) {
      return V3Scaffold(
        key: V3LoanAllEmisPage.pageKey,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: backButton,
        body: const SizedBox.shrink(),
      );
    }

    final rows = data.historyRows;
    final subCountLine =
        '${data.loan.paidInstallments} of ${data.loan.totalInstallments} paid';

    return V3Scaffold.slivers(
      key: V3LoanAllEmisPage.pageKey,
      controller: _scrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.pickerSectionTop,
      bottomBar: bottomBar,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          backButton,
          const SizedBox(height: V3Space.pageMargin - _kBackHitOverhang),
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
          const SizedBox(height: V3Space.navPadding),
          V3InlineMonoText(
            text: subCountLine,
            proseStyle: V3Text.cardTitle.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.graphite,
            ),
            monoStyle: V3Text.monoAmount.copyWith(
              color: V3Colors.graphite,
            ),
          ),
        ],
      ),
      bodySlivers: [
        SliverToBoxAdapter(
          child: Column(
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
            ],
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: V3Space.sm),
              child: Text(
                'No EMIs paid yet.',
                style: V3Text.secondary.copyWith(color: V3Colors.midText),
              ),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final row = rows[index];
                final dateLabel = row.formatDateLabel(
                  referenceYear: data.today.year,
                );
                final statusColor = row.isMissed
                    ? V3Colors.burnt
                    : V3Colors.goodTextOnBg;
                final paidAmtPrefix = row.hasCustomPaidAmount
                    ? '${formatCoveCurrency(row.paidAmount!, data.currencySymbol, compact: false)} · '
                    : '';
                final trailingText = '$paidAmtPrefix${row.statusLabel}';

                return RepaintBoundary(
                  child: V3Row(
                    key: V3LoanAllEmisPage.rowKey(row.dueOn),
                    title: dateLabel,
                    titleWidget: V3InlineMonoText(
                      text: dateLabel,
                      proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                    ),
                    trailing: V3InlineMonoText(
                      text: trailingText,
                      proseStyle: V3Text.secondary.copyWith(color: statusColor),
                      monoStyle: V3Text.secondary.copyWith(
                        fontFamily: V3Text.monoFamily,
                        fontWeight: FontWeight.w400,
                        color: statusColor,
                      ),
                    ),
                    showSeparator: index < rows.length - 1,
                    semanticLabel: '$dateLabel, $trailingText',
                    excludeSemanticsWhenLabeled: true,
                    onTap: (row.isMissed && widget.onTapMissedRow != null)
                        ? () => widget.onTapMissedRow!(row)
                        : null,
                  ),
                );
              },
              childCount: rows.length,
              addAutomaticKeepAlives: false,
            ),
          ),
      ],
    );
  }
}
