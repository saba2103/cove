import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../add/v3_inline_mono_text.dart';
import '../bills/bill_sheet_helpers.dart';
import '../add/v3_spend_when_picker_sheet.dart'
    show clampV3SpendDateToPastOrToday;
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../home/home_headline.dart';
import '../income/v3_income_pickers.dart' show V3IncomeDatePickerSheet;
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// Formats the `"Closed on"` row value on [V3MarkLoansClosedSheet]
/// (`Figma 486:19691`: `"Today, 21 Oct"`).
String formatMarkLoansClosedOnLabel({
  required DateTime selectedDate,
  required DateTime today,
}) {
  final cleanSel = DateTime(
    selectedDate.year,
    selectedDate.month,
    selectedDate.day,
  );
  final cleanToday = DateTime(today.year, today.month, today.day);
  final cleanYesterday = DateTime(
    cleanToday.year,
    cleanToday.month,
    cleanToday.day - 1,
  );
  final dayMonth = '${cleanSel.day} ${shortSpendMonthName(cleanSel.month)}';
  final withYear = cleanSel.year == cleanToday.year
      ? dayMonth
      : '$dayMonth ${cleanSel.year}';

  if (cleanSel == cleanToday) {
    return 'Today, $dayMonth';
  }
  if (cleanSel == cleanYesterday) {
    return 'Yesterday, $withYear';
  }
  return '${shortCommitmentWeekday(cleanSel)}, $withYear';
}

/// Outcome returned when [V3MarkLoansClosedSheet] closes.
@immutable
class V3MarkLoansClosedResult {
  final bool didConfirm;
  final List<String> closedIds;
  final List<String> closedNames;
  final Map<String, double> paidAmountsById;
  final double totalPaidAmount;
  final double freedMonthlyAmount;
  final DateTime closedOn;
  final Future<void> Function()? onUndo;

  V3MarkLoansClosedResult({
    required this.didConfirm,
    this.closedIds = const <String>[],
    this.closedNames = const <String>[],
    Map<String, double> paidAmountsById = const <String, double>{},
    this.totalPaidAmount = 0.0,
    this.freedMonthlyAmount = 0.0,
    required this.closedOn,
    this.onUndo,
  }) : paidAmountsById = Map<String, double>.unmodifiable(paidAmountsById);
}

/// Opens the Cove v3 `"Mark N as closed"` bottom sheet (`V3.4j` item 2; Figma
/// `486:19665` & `money.js:262-276`).
Future<V3MarkLoansClosedResult?> openMarkLoansClosedSheet(
  BuildContext context, {
  required List<LoanSummaryItem> pickedLoans,
}) {
  if (pickedLoans.isEmpty) return Future<V3MarkLoansClosedResult?>.value(null);

  return V3Sheet.show<V3MarkLoansClosedResult>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Close Mark as closed sheet',
    builder: (dialogContext) => _MarkLoansClosedBackdrop(
      dialogContext: dialogContext,
      sheet: V3MarkLoansClosedSheet(
        pickedLoans: pickedLoans,
        onCompleted: (res) => Navigator.of(dialogContext).pop(res),
      ),
    ),
  );
}

class _MarkLoansClosedBackdrop extends StatelessWidget {
  final BuildContext dialogContext;
  final Widget sheet;

  const _MarkLoansClosedBackdrop({
    required this.dialogContext,
    required this.sheet,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: V3MarkLoansClosedSheet.scrimKey,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final state = dialogContext.findMarkLoansClosedState();
            if (state != null) {
              state.requestDismiss();
            } else {
              Navigator.of(dialogContext).pop();
            }
          },
          child: const SizedBox.expand(),
        ),
        Align(alignment: Alignment.bottomCenter, child: sheet),
      ],
    );
  }
}

extension _FindMarkLoansClosedState on BuildContext {
  _V3MarkLoansClosedSheetState? findMarkLoansClosedState() {
    _V3MarkLoansClosedSheetState? found;
    void visit(Element el) {
      if (found != null) return;
      if (el is StatefulElement && el.state is _V3MarkLoansClosedSheetState) {
        found = el.state as _V3MarkLoansClosedSheetState;
        return;
      }
      el.visitChildren(visit);
    }

    visitChildElements(visit);
    return found;
  }
}

/// Cove v3 `"Mark N as closed"` bottom sheet (`V3.4j` item 2; Figma `486:19665`):
///
/// - `"MARK AS CLOSED"`, live total [CoveAmount] (`₹2,08,000`) + `18dp` pencil
///   icon, and `"What you paid to close these 3. Change it if the final amount
///   was different."` (`"this"` when `pickedLoans.length == 1`).
/// - One row per picked loan (`"<Name> · <Lender>"` left, editable payoff amount
///   defaulting to `loan.leftToPay` right). Tapping the top amount row or any
///   loan row opens inline numeric editing for each loan's real payoff figure,
///   updating the top total live.
/// - `"Closed on"` row (`"Today, 21 Oct"` + `>`), opening the v3 date picker.
/// - **`"Paid from · Bank ··7781"` (`V3.5d` item 4)**: shown per loan when that
///   loan has a linked account (`loan.subscription.accountRef`), and omitted
///   when unlinked. The sheet controls and closing logic do not change.
/// - Side-by-side `"Mark closed"` (burnt) and `"Not yet"` (white), plus
///   `"From November, ₹12,000 more stays with you every month."`
class V3MarkLoansClosedSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>(
    'v3_mark_loans_closed_sheet',
  );
  static const ValueKey<String> scrimKey = ValueKey<String>(
    'v3_mark_loans_closed_scrim',
  );
  static const ValueKey<String> capsLabelKey = ValueKey<String>(
    'v3_mark_loans_closed_caps',
  );
  static const ValueKey<String> totalAmountRowKey = ValueKey<String>(
    'v3_mark_loans_closed_total_row',
  );
  static const ValueKey<String> totalAmountKey = ValueKey<String>(
    'v3_mark_loans_closed_total_amount',
  );
  static const ValueKey<String> helperLineKey = ValueKey<String>(
    'v3_mark_loans_closed_helper_line',
  );
  static const ValueKey<String> closedOnRowKey = ValueKey<String>(
    'v3_mark_loans_closed_on_row',
  );
  static const ValueKey<String> closedOnValueKey = ValueKey<String>(
    'v3_mark_loans_closed_on_value',
  );
  static const ValueKey<String> confirmButtonKey = ValueKey<String>(
    'v3_mark_loans_closed_confirm_button',
  );
  static const ValueKey<String> notYetButtonKey = ValueKey<String>(
    'v3_mark_loans_closed_not_yet_button',
  );
  static const ValueKey<String> footnoteKey = ValueKey<String>(
    'v3_mark_loans_closed_footnote',
  );
  static const ValueKey<String> payoffErrorKey = ValueKey<String>(
    'v3_mark_loans_closed_payoff_error',
  );

  static ValueKey<String> loanRowKey(String subscriptionId) =>
      ValueKey<String>('v3_mark_loans_closed_row_$subscriptionId');

  static ValueKey<String> loanPaidFromKey(String subscriptionId) =>
      ValueKey<String>('v3_mark_loans_closed_paid_from_$subscriptionId');

  static ValueKey<String> loanAmountInputKey(String subscriptionId) =>
      ValueKey<String>('v3_mark_loans_closed_input_$subscriptionId');

  final List<LoanSummaryItem> pickedLoans;
  final bool initialEditingPayoffs;
  final Map<String, String>? initialPayoffTextOverrides;
  final ValueChanged<V3MarkLoansClosedResult?>? onCompleted;

  const V3MarkLoansClosedSheet({
    super.key,
    required this.pickedLoans,
    this.initialEditingPayoffs = false,
    this.initialPayoffTextOverrides,
    this.onCompleted,
  });

  @override
  ConsumerState<V3MarkLoansClosedSheet> createState() =>
      _V3MarkLoansClosedSheetState();
}

class _V3MarkLoansClosedSheetState
    extends ConsumerState<V3MarkLoansClosedSheet> {
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _focusNodes = <String, FocusNode>{};
  final Map<String, String> _initialTexts = <String, String>{};

  late DateTime _initialClosedOn;
  late DateTime _selectedClosedOn;
  late bool _editingPayoffs;
  bool _busy = false;
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();
  bool _showValidationError = false;

  DateTime _resolveToday() {
    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    return resolveCommitmentToday(now, timeZoneOffset: tzOffset);
  }

  @override
  void initState() {
    super.initState();
    final today = _resolveToday();
    _initialClosedOn = today;
    _selectedClosedOn = today;
    _editingPayoffs = widget.initialEditingPayoffs;

    for (final loan in widget.pickedLoans) {
      final id = loan.subscription.id;
      final defaultAmt = loan.leftToPay > 0
          ? loan.leftToPay
          : math.max(1.0, loan.installmentAmount);
      final defaultText = formatBillAmountForField(defaultAmt);
      _initialTexts[id] = defaultText;
      final seedText = widget.initialPayoffTextOverrides?[id] ?? defaultText;
      _controllers[id] = TextEditingController(text: seedText);
      _focusNodes[id] = FocusNode()..addListener(_onFocusChange);
    }
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f
        ..removeListener(_onFocusChange)
        ..dispose();
    }
    super.dispose();
  }

  double? _parsePayoffFor(String loanId) {
    final raw = _controllers[loanId]?.text ?? '';
    final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return paiseToRupees(moneyAmountInPaise(parsed));
  }

  bool get _areAllPayoffsValid {
    for (final loan in widget.pickedLoans) {
      if (_parsePayoffFor(loan.subscription.id) == null) return false;
    }
    return true;
  }

  double get _liveTotalPaid {
    var sumPaise = 0;
    for (final loan in widget.pickedLoans) {
      final parsed = _parsePayoffFor(loan.subscription.id);
      if (parsed != null) {
        sumPaise += moneyAmountInPaise(parsed);
      }
    }
    return paiseToRupees(sumPaise);
  }

  double get _freedMonthlyTotal {
    var sumPaise = 0;
    for (final loan in widget.pickedLoans) {
      sumPaise += moneyAmountInPaise(loan.monthlyEmi);
    }
    return paiseToRupees(sumPaise);
  }

  bool get _hasUnsavedChanges {
    if (_selectedClosedOn != _initialClosedOn) return true;
    for (final loan in widget.pickedLoans) {
      final id = loan.subscription.id;
      final cur = (_controllers[id]?.text ?? '').trim();
      final init = (_initialTexts[id] ?? '').trim();
      if (cur != init) return true;
    }
    return false;
  }

  Future<void> requestDismiss() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final guard = _guard.currentState;
    if (guard != null && !await guard.confirmLeave()) return;
    if (!mounted) return;
    _finish(null);
  }

  void _finish(V3MarkLoansClosedResult? result) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(result);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }

  void _openInlinePayoffEditor({String? focusLoanId}) {
    if (_busy) return;
    final targetId =
        focusLoanId ??
        (widget.pickedLoans.isNotEmpty
            ? widget.pickedLoans.first.subscription.id
            : null);
    setState(() {
      _editingPayoffs = true;
    });
    if (targetId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final node = _focusNodes[targetId];
        final ctrl = _controllers[targetId];
        node?.requestFocus();
        if (ctrl != null) {
          ctrl.selection = TextSelection(
            baseOffset: 0,
            extentOffset: ctrl.text.length,
          );
        }
      });
    }
  }

  Future<void> _handlePickClosedOn() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final today = _resolveToday();
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Closed on',
      initialDate: _selectedClosedOn,
      today: today,
    );
    if (picked == null || !mounted) return;
    final clamped = clampV3SpendDateToPastOrToday(picked, now: today);
    setState(() {
      _selectedClosedOn = DateTime(clamped.year, clamped.month, clamped.day);
    });
  }

  Future<void> _handleConfirm() async {
    if (_busy) return;
    if (!_areAllPayoffsValid) {
      setState(() {
        _editingPayoffs = true;
        _showValidationError = true;
      });
      return;
    }

    final payoffs = <String, double>{};
    final ids = <String>[];
    final names = <String>[];
    for (final loan in widget.pickedLoans) {
      final id = loan.subscription.id;
      final amt = _parsePayoffFor(id)!;
      payoffs[id] = amt;
      ids.add(id);
      names.add(loan.subscription.name);
    }

    setState(() {
      _busy = true;
      _showValidationError = false;
    });
    FocusManager.instance.primaryFocus?.unfocus();

    try {
      final now = ref.homeNow();
      final today = _resolveToday();
      final DateTime closedAtInstant = _selectedClosedOn == today
          ? now
          : (now.isUtc
                ? DateTime.utc(
                    _selectedClosedOn.year,
                    _selectedClosedOn.month,
                    _selectedClosedOn.day,
                    12,
                  )
                : DateTime(
                    _selectedClosedOn.year,
                    _selectedClosedOn.month,
                    _selectedClosedOn.day,
                    12,
                  ));

      final controller = ref.read(commitmentsControllerProvider);
      final batchMutation = await controller.closeLoansEarly(
        ids: ids,
        closedAtOverride: closedAtInstant,
        nowOverride: now,
      );

      final payoffNotifier = ref.read(
        v3LoanEarlyPayoffAmountsProvider.notifier,
      );
      await payoffNotifier.recordPayoffs(payoffs);

      // Cancel scheduled future reminders on closed loans.
      for (final loan in widget.pickedLoans) {
        final nextDue = loan.nextDueDate;
        if (nextDue != null) {
          try {
            await ref
                .read(notificationServiceProvider)
                .cancelCommitmentRemindersForCycle(
                  subscriptionId: loan.subscription.id,
                  dueOn: formatCommitmentDateKey(nextDue),
                );
          } catch (_) {}
        }
      }

      final noticeNotifier = ref.read(v3JustClosedLoansNoticeProvider.notifier);
      Future<void> handleUndoAll() async {
        await batchMutation.undo();
        await payoffNotifier.removeIds(ids);
        noticeNotifier.clear();
      }

      if (!mounted) return;
      _finish(
        V3MarkLoansClosedResult(
          didConfirm: true,
          closedIds: ids,
          closedNames: names,
          paidAmountsById: payoffs,
          totalPaidAmount: _liveTotalPaid,
          freedMonthlyAmount: _freedMonthlyTotal,
          closedOn: _selectedClosedOn,
          onUndo: handleUndoAll,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _buildLoanPayoffRow({
    required BuildContext context,
    required LoanSummaryItem loan,
    required LocalAccount? linkedAccount,
    required bool isFirst,
    required String currencySymbol,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final id = loan.subscription.id;
    final cleanLender = loan.lender?.trim();
    final rowTitle = (cleanLender != null && cleanLender.isNotEmpty)
        ? '${loan.subscription.name} · $cleanLender'
        : loan.subscription.name;
    final paidFromText = linkedAccount == null
        ? null
        : 'Paid from · ${formatAccountDisplayLabel(nickname: linkedAccount.nickname, last4: linkedAccount.last4)}';

    final parsedAmt = _parsePayoffFor(id) ?? 0.0;
    final focusNode = _focusNodes[id]!;
    final controller = _controllers[id]!;
    final isFocused = focusNode.hasFocus;

    final titleWidget = V3InlineMonoText(
      text: rowTitle,
      proseStyle: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
    );

    final Widget bodyWidget = paidFromText == null
        ? titleWidget
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              titleWidget,
              const SizedBox(height: V3Space.xxs),
              V3InlineMonoText(
                key: V3MarkLoansClosedSheet.loanPaidFromKey(id),
                text: paidFromText,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          );

    final Widget trailingWidget;
    if (_editingPayoffs) {
      trailingWidget = ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 108.0,
          maxWidth: 148.0,
          minHeight: V3Size.minTapTarget,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isFocused ? V3Colors.ink : V3Colors.midMark,
                width: isFocused ? V3Size.iconStroke : V3Size.hairline,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                currencySymbol,
                style: V3Text.monoAmount.copyWith(color: V3Colors.ink),
              ),
              const SizedBox(width: V3Space.xxs),
              Expanded(
                child: TextField(
                  key: V3MarkLoansClosedSheet.loanAmountInputKey(id),
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                  ],
                  textAlign: TextAlign.right,
                  style: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                  cursorColor: V3Colors.burnt,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: V3Space.sm),
                    hintText: '0',
                  ),
                  onChanged: (_) {
                    if (_showValidationError) {
                      setState(() => _showValidationError = false);
                    } else {
                      setState(() {});
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      trailingWidget = CoveAmount(
        amount: parsedAmt,
        symbol: currencySymbol,
        compact: false,
        style: V3Text.monoAmount,
        color: V3Colors.graphite,
      );
    }

    final useStack = textScale > 1.35;
    final rowBody = useStack
        ? CoveReflowRow(
            allowStack: true,
            trailingGap: V3Space.sheetTopPadding,
            stackGap: V3Space.xs,
            body: bodyWidget,
            trailing: trailingWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: bodyWidget),
              const SizedBox(width: V3Space.sheetTopPadding),
              trailingWidget,
            ],
          );

    final formattedSpoken = formatCoveCurrency(
      parsedAmt,
      currencySymbol,
      compact: false,
    );
    final spokenPaidFrom = paidFromText == null ? '' : ', $paidFromText';

    final innerContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: V3Size.hairline,
          color: isFirst ? V3Colors.ink : V3Colors.line,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: V3Space.cardPadding + V3Size.hairline,
            ),
            child: Align(alignment: Alignment.centerLeft, child: rowBody),
          ),
        ),
      ],
    );

    if (_editingPayoffs) {
      return KeyedSubtree(
        key: V3MarkLoansClosedSheet.loanRowKey(id),
        child: innerContent,
      );
    }

    return Semantics(
      key: V3MarkLoansClosedSheet.loanRowKey(id),
      container: true,
      button: true,
      enabled: !_busy,
      onTap: () => _openInlinePayoffEditor(focusLoanId: id),
      label:
          '$rowTitle$spokenPaidFrom, $formattedSpoken. Tap to change amount paid.',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openInlinePayoffEditor(focusLoanId: id),
        child: innerContent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final currencySymbol = ref.watch(currencyPreferenceProvider).symbol;
    final accounts = ref.watch(v3FilteredAccountsProvider);
    final accountsById = <String, LocalAccount>{
      for (final acc in accounts) acc.id: acc,
    };
    final today = _resolveToday();

    final count = widget.pickedLoans.length;
    final helperLine = count == 1
        ? 'What you paid to close this. Change it if the final amount was different.'
        : 'What you paid to close these $count. Change it if the final amount was different.';

    final closedOnDisplay = formatMarkLoansClosedOnLabel(
      selectedDate: _selectedClosedOn,
      today: today,
    );
    final footnoteText = formatCloseEarlyNextMonthLine(
      closedOn: _selectedClosedOn,
      freedMonthlyAmount: _freedMonthlyTotal,
      currencySymbol: currencySymbol,
    );

    final stackButtons = textScale > 1.35 || viewportWidth < 330.0;

    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _hasUnsavedChanges,
      interceptBack: false,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            unawaited(requestDismiss());
          }
        },
        child: V3Sheet(
          key: V3MarkLoansClosedSheet.sheetKey,
          onDismiss: requestDismiss,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'MARK AS CLOSED',
                  key: V3MarkLoansClosedSheet.capsLabelKey,
                  style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                ),
              ),
              const SizedBox(height: V3Space.sm),
              Semantics(
                key: V3MarkLoansClosedSheet.totalAmountRowKey,
                container: true,
                button: true,
                enabled: !_busy,
                onTap: _openInlinePayoffEditor,
                label:
                    'Total paid ${formatCoveCurrency(_liveTotalPaid, currencySymbol, compact: false)}. Tap to edit payoff amounts.',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openInlinePayoffEditor,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.minTapTarget,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: CoveAmount(
                              key: V3MarkLoansClosedSheet.totalAmountKey,
                              amount: _liveTotalPaid,
                              symbol: currencySymbol,
                              compact: false,
                              style: V3Text.monoCard,
                              color: V3Colors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: V3Space.sm),
                        V3Icons.of(
                          V3IconKey.edit,
                          size: V3Size.addHeaderChevron,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xs),
              V3InlineMonoText(
                key: V3MarkLoansClosedSheet.helperLineKey,
                text: helperLine,
                proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
              if (_showValidationError) ...[
                const SizedBox(height: V3Space.sm),
                Text(
                  'Enter an amount above zero for each loan.',
                  key: V3MarkLoansClosedSheet.payoffErrorKey,
                  style: V3Text.small.copyWith(color: V3Colors.burnt),
                ),
              ],
              const SizedBox(height: V3Space.pageMargin),
              for (var i = 0; i < widget.pickedLoans.length; i++)
                Builder(
                  builder: (context) {
                    final loan = widget.pickedLoans[i];
                    final rawRef = loan.subscription.accountRef?.trim();
                    final linked = (rawRef != null && rawRef.isNotEmpty)
                        ? accountsById[rawRef]
                        : null;
                    return _buildLoanPayoffRow(
                      context: context,
                      loan: loan,
                      linkedAccount: linked,
                      isFirst: i == 0,
                      currencySymbol: currencySymbol,
                    );
                  },
                ),
              // `Closed on` row (`486:19689`).
              Semantics(
                key: V3MarkLoansClosedSheet.closedOnRowKey,
                container: true,
                button: true,
                enabled: !_busy,
                onTap: _handlePickClosedOn,
                label: 'Closed on, $closedOnDisplay',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _handlePickClosedOn,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(height: V3Size.hairline, color: V3Colors.ink),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: V3Size.minTapTarget,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: V3Space.cardPadding + V3Size.hairline,
                          ),
                          child: CoveReflowRow(
                            allowStack: textScale > 1.35,
                            trailingGap: V3Space.sheetTopPadding,
                            stackGap: V3Space.xs,
                            body: Text(
                              'Closed on',
                              style: V3Text.cardTitle.copyWith(
                                fontWeight: FontWeight.w500,
                                color: V3Colors.ink,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: V3InlineMonoText(
                                    key:
                                        V3MarkLoansClosedSheet.closedOnValueKey,
                                    text: closedOnDisplay,
                                    proseStyle: V3Text.cardTitle.copyWith(
                                      fontWeight: FontWeight.w500,
                                      color: V3Colors.graphite,
                                    ),
                                    monoStyle: V3Text.monoAmount.copyWith(
                                      color: V3Colors.graphite,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: V3Space.sheetTopPadding),
                                const V3Icon(
                                  icon: V3IconKey.chevronRight,
                                  size: V3Size.addHeaderChevron,
                                  color: V3Colors.midMark,
                                  excludeFromSemantics: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: V3Space.lg),
              if (stackButtons)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    V3Button.primary(
                      key: V3MarkLoansClosedSheet.confirmButtonKey,
                      label: 'Mark closed',
                      size: V3ButtonSize.compact,
                      expand: true,
                      onPressed: _busy ? null : _handleConfirm,
                    ),
                    const SizedBox(height: V3Space.sheetTopPadding),
                    V3Button.secondary(
                      key: V3MarkLoansClosedSheet.notYetButtonKey,
                      label: 'Not yet',
                      size: V3ButtonSize.compact,
                      expand: true,
                      onPressed: _busy ? null : () => _finish(null),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: V3Button.primary(
                        key: V3MarkLoansClosedSheet.confirmButtonKey,
                        label: 'Mark closed',
                        size: V3ButtonSize.compact,
                        expand: true,
                        onPressed: _busy ? null : _handleConfirm,
                      ),
                    ),
                    const SizedBox(width: V3Space.sheetTopPadding),
                    Expanded(
                      child: V3Button.secondary(
                        key: V3MarkLoansClosedSheet.notYetButtonKey,
                        label: 'Not yet',
                        size: V3ButtonSize.compact,
                        expand: true,
                        onPressed: _busy ? null : () => _finish(null),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: V3Space.gridGap),
              V3InlineMonoText(
                key: V3MarkLoansClosedSheet.footnoteKey,
                text: footnoteText,
                proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
