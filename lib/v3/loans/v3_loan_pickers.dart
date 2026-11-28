import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../bills/bill_sheet_helpers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/loans_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// Shows a `3.2 s` ([V3Motion.toast]) Undo/info toast on the nearest
/// [V3ToastHost] (falling back to [CoveToastHost] when hosted outside `V3Shell`).
void showV3LoanToast({
  required BuildContext? context,
  V3ToastHostState? toastHost,
  required String message,
  VoidCallback? onUndo,
}) {
  final entry = CoveToastEntry(
    message: message,
    undoLabel: 'Undo',
    onUndo: onUndo,
  );
  final resolvedV3 = toastHost ??
      ((context != null && context.mounted)
          ? V3ToastHost.maybeOf(context)
          : null);
  if (resolvedV3 != null && resolvedV3.mounted) {
    resolvedV3.show(entry);
    return;
  }
  if (context != null && context.mounted) {
    final legacy = CoveToastHost.maybeOf(context);
    if (legacy != null && legacy.mounted) {
      legacy.show(entry);
    }
  }
}

/// Shared bottom-sheet frame for Cove v3 Loan add and edit sheets (`V3.4h`;
/// Figma `486:21484` & `486:23450`):
/// - [V3Sheet] (`24dp` top squircle via `CoveShape`, `36×4dp` drag handle,
///   drag-down to dismiss, keyboard-aware bottom inset).
/// - Top bar with the `48×48dp` isometric [V3PrimaryIconKey.loan] icon on the
///   left and an optional [topTrailing] widget (`BANK LOAN` / `CARD EMI` /
///   `MERCHANT EMI` caps on Edit) on the right.
/// - Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) confirmation whenever
///   dismissing via drag-down, grabber, scrim, or system Back with
///   [hasUnsavedInput] `== true`.
class V3LoanSheetShell extends StatefulWidget {
  static const ValueKey<String> shellKey =
      ValueKey<String>('v3_loan_sheet_shell');

  final Widget? topTrailing;
  final bool hasUnsavedInput;
  final VoidCallback onCloseConfirmed;
  final Widget child;

  const V3LoanSheetShell({
    super.key,
    this.topTrailing,
    required this.hasUnsavedInput,
    required this.onCloseConfirmed,
    required this.child,
  });

  @override
  State<V3LoanSheetShell> createState() => V3LoanSheetShellState();
}

class V3LoanSheetShellState extends State<V3LoanSheetShell> {
  bool _promptOpen = false;

  /// Requests closing the sheet, prompting `"Discard this?"` when
  /// [V3LoanSheetShell.hasUnsavedInput] is `true`.
  Future<void> requestClose() async {
    if (_promptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();

    if (!widget.hasUnsavedInput) {
      if (mounted) widget.onCloseConfirmed();
      return;
    }

    _promptOpen = true;
    final shouldDiscard = await V3DiscardConfirmSheet.show(context);
    _promptOpen = false;
    if (shouldDiscard && mounted) {
      widget.onCloseConfirmed();
    }
  }

  Widget _buildTopBar(BuildContext context) {
    const iconWidget = V3PrimaryIcon(
      icon: V3PrimaryIconKey.loan,
      size: V3Size.primaryIcon,
      excludeFromSemantics: true,
    );

    if (widget.topTrailing == null) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: iconWidget,
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final allowStack = textScale > 1.35 || viewportWidth < 340.0;

    return CoveReflowRow(
      allowStack: allowStack,
      trailingGap: V3Space.gridGap,
      stackGap: V3Space.sm,
      body: const Align(
        alignment: Alignment.centerLeft,
        child: iconWidget,
      ),
      trailing: widget.topTrailing!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = V3Sheet(
      key: V3LoanSheetShell.shellKey,
      topBar: _buildTopBar(context),
      onDismiss: requestClose,
      child: widget.child,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        requestClose();
      },
      child: sheet,
    );
  }
}

/// Result returned by [V3LoanDueOnPickerSheet].
@immutable
class V3LoanDueDaySelection {
  final int dueDay;
  final bool lastDay;

  const V3LoanDueDaySelection({
    required this.dueDay,
    required this.lastDay,
  });
}

/// Day-of-month picker sheet for Loans (`"Which day of the month?"`,
/// Figma `486:21617`):
/// - `1..31` grid where unselected days render cleanly on transparent ground,
///   the selected day renders as a white [V3Colors.paper] stadium pill with
///   `1.5dp` [V3Colors.ink] outline (`486:21723`), and `"Last day"` spans the
///   remaining columns of the 5th row (`486:21744`).
/// - Live schedule caption (`"Repeats on the 10th. Next one is Tue 10 Nov."`,
///   `486:21748`).
/// - Primary burnt `"Done"` button (`486:21749`).
class V3LoanDueOnPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_due_on_picker_sheet');
  static const ValueKey<String> lastDayButtonKey =
      ValueKey<String>('v3_loan_due_on_last_day');
  static const ValueKey<String> captionKey =
      ValueKey<String>('v3_loan_due_on_caption');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_loan_due_on_done');

  static ValueKey<String> dayKey(int day) =>
      ValueKey<String>('v3_loan_due_on_day_$day');

  final int initialDay;
  final bool initialLastDay;
  final DateTime today;
  final ValueChanged<V3LoanDueDaySelection> onDone;
  final VoidCallback onCancel;

  const V3LoanDueOnPickerSheet({
    super.key,
    required this.initialDay,
    this.initialLastDay = false,
    required this.today,
    required this.onDone,
    required this.onCancel,
  });

  static Future<V3LoanDueDaySelection?> show({
    required BuildContext context,
    required int initialDay,
    bool initialLastDay = false,
    required DateTime today,
  }) {
    return V3Sheet.show<V3LoanDueDaySelection>(
      context: context,
      barrierLabel: 'Dismiss due day picker',
      builder: (dialogContext) => V3LoanDueOnPickerSheet(
        initialDay: initialDay,
        initialLastDay: initialLastDay,
        today: today,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3LoanDueOnPickerSheet> createState() => _V3LoanDueOnPickerSheetState();
}

class _V3LoanDueOnPickerSheetState extends State<V3LoanDueOnPickerSheet> {
  static const double _kMinAccessibleCellWidth = 44.0;

  late int _selectedDay;
  late bool _isLastDay;

  @override
  void initState() {
    super.initState();
    _isLastDay = widget.initialLastDay;
    _selectedDay = widget.initialDay.clamp(1, 31);
  }

  Widget _buildDayCell(BuildContext context, int day) {
    final isSelected = !_isLastDay && _selectedDay == day;
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: formatBillOrdinal(day),
      onTap: () => setState(() {
        _isLastDay = false;
        _selectedDay = day;
      }),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3LoanDueOnPickerSheet.dayKey(day),
          customBorder: pillShape,
          onTap: () => setState(() {
            _isLastDay = false;
            _selectedDay = day;
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: _kMinAccessibleCellWidth,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(
                  minHeight: V3Size.toastHeight,
                ),
                decoration: isSelected
                    ? CoveShape.decoration(
                        V3Radius.pill,
                        color: V3Colors.paper,
                        side: const BorderSide(
                          color: V3Colors.ink,
                          width: V3Size.iconStroke,
                        ),
                        smoothing: V3Radius.smoothing,
                      )
                    : null,
                alignment: Alignment.center,
                child: Text(
                  '$day',
                  style: V3Text.monoAmount
                      .copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.ink,
                      )
                      .resolveBold(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLastDayCell(BuildContext context) {
    final isSelected = _isLastDay;
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: 'Last day',
      onTap: () => setState(() {
        _isLastDay = true;
        _selectedDay = kCommitmentLastDayOfMonth;
      }),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3LoanDueOnPickerSheet.lastDayButtonKey,
          customBorder: pillShape,
          onTap: () => setState(() {
            _isLastDay = true;
            _selectedDay = kCommitmentLastDayOfMonth;
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(
                  minHeight: V3Size.toastHeight,
                ),
                decoration: CoveShape.decoration(
                  V3Radius.pill,
                  color: isSelected ? V3Colors.paper : Colors.transparent,
                  side: isSelected
                      ? const BorderSide(
                          color: V3Colors.ink,
                          width: V3Size.iconStroke,
                        )
                      : const BorderSide(
                          color: V3Colors.midMark,
                          width: V3Size.hairline,
                        ),
                  smoothing: V3Radius.smoothing,
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: V3Space.sm),
                child: Text(
                  'Last day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (isSelected ? V3Text.pill : V3Text.small)
                      .copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? V3Colors.ink : V3Colors.graphite,
                      )
                      .resolveBold(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final caption = formatBillDueDayPickerCaption(
      cycle: V3BillCycle.monthly,
      dueDay: _isLastDay ? kCommitmentLastDayOfMonth : _selectedDay,
      lastDay: _isLastDay,
      annualMonth: 1,
      today: widget.today,
    );

    return V3Sheet(
      key: V3LoanDueOnPickerSheet.sheetKey,
      title: 'Which day of the month?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              const cellGap = V3Space.xs;
              const minSevenColWidth =
                  7 * _kMinAccessibleCellWidth + 6 * cellGap;
              final cols = (constraints.maxWidth >= minSevenColWidth &&
                      textScale <= 1.35)
                  ? 7
                  : 5;
              final rows = <Widget>[];
              var placedLastDayInline = false;

              for (var start = 1; start <= 31; start += cols) {
                if (rows.isNotEmpty) {
                  rows.add(const SizedBox(height: V3Space.calendarGap));
                }
                final countInRow = (31 - start + 1).clamp(1, cols);
                final remCols = cols - countInRow;

                if (start + cols > 31 && remCols >= 3 && textScale <= 1.2) {
                  placedLastDayInline = true;
                  rows.add(
                    Row(
                      children: [
                        for (var c = 0; c < countInRow; c++) ...[
                          if (c > 0) const SizedBox(width: cellGap),
                          Expanded(child: _buildDayCell(context, start + c)),
                        ],
                        const SizedBox(width: cellGap),
                        Expanded(
                          flex: remCols,
                          child: _buildLastDayCell(context),
                        ),
                      ],
                    ),
                  );
                } else {
                  rows.add(
                    Row(
                      children: [
                        for (var col = 0; col < cols; col++) ...[
                          if (col > 0) const SizedBox(width: cellGap),
                          Expanded(
                            child: (start + col <= 31)
                                ? _buildDayCell(context, start + col)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  );
                }
              }

              if (!placedLastDayInline) {
                rows.add(const SizedBox(height: V3Space.calendarGap));
                rows.add(_buildLastDayCell(context));
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
          const SizedBox(height: V3Space.cardPadding),
          V3InlineMonoText(
            key: V3LoanDueOnPickerSheet.captionKey,
            text: caption,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanDueOnPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(
              V3LoanDueDaySelection(
                dueDay: _isLastDay ? kCommitmentLastDayOfMonth : _selectedDay,
                lastDay: _isLastDay,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Month & year picker sheet for `First EMI` (`486:21582` `"Aug 2025"`,
/// `V3.4h` item 1).
class V3LoanFirstEmiPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_loan_first_emi_picker_sheet');
  static const ValueKey<String> prevYearButtonKey =
      ValueKey<String>('v3_loan_first_emi_prev_year');
  static const ValueKey<String> nextYearButtonKey =
      ValueKey<String>('v3_loan_first_emi_next_year');
  static const ValueKey<String> yearLabelKey =
      ValueKey<String>('v3_loan_first_emi_year_label');
  static const ValueKey<String> captionKey =
      ValueKey<String>('v3_loan_first_emi_caption');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_loan_first_emi_done');

  static ValueKey<String> monthChipKey(int month) =>
      ValueKey<String>('v3_loan_first_emi_month_$month');

  final String initialMonthKey;
  final int tenure;
  final int dueDay;
  final bool lastDay;
  final DateTime today;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;

  const V3LoanFirstEmiPickerSheet({
    super.key,
    required this.initialMonthKey,
    required this.tenure,
    required this.dueDay,
    this.lastDay = false,
    required this.today,
    required this.onDone,
    required this.onCancel,
  });

  static Future<String?> show({
    required BuildContext context,
    required String initialMonthKey,
    required int tenure,
    required int dueDay,
    bool lastDay = false,
    required DateTime today,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Dismiss First EMI picker',
      builder: (dialogContext) => V3LoanFirstEmiPickerSheet(
        initialMonthKey: initialMonthKey,
        tenure: tenure,
        dueDay: dueDay,
        lastDay: lastDay,
        today: today,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3LoanFirstEmiPickerSheet> createState() =>
      _V3LoanFirstEmiPickerSheetState();
}

class _V3LoanFirstEmiPickerSheetState extends State<V3LoanFirstEmiPickerSheet> {
  late int _year;
  late int _month;

  int get _minYear => math.min(1995, widget.today.year - 30);
  int get _maxYear => widget.today.year + 5;

  @override
  void initState() {
    super.initState();
    if (isValidCommitmentMonthKey(widget.initialMonthKey)) {
      final parsed = parseCommitmentMonthKey(widget.initialMonthKey);
      _year = parsed.year.clamp(_minYear, _maxYear);
      _month = parsed.month.clamp(1, 12);
    } else {
      _year = widget.today.year;
      _month = widget.today.month;
    }
  }

  String get _selectedKey =>
      '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final safeTenure = widget.tenure.clamp(1, 360);
    final schedule = computeLoanEmiSchedule(
      firstEmiMonth: _selectedKey,
      totalInstallments: safeTenure,
      dueDay: widget.dueDay.clamp(1, 31),
      lastDay: widget.lastDay,
      today: widget.today,
    );
    final caption =
        'Last EMI ${formatLoanMonthFullYear(schedule.endMonth)} · '
        '${schedule.paidInstallments} paid · ${schedule.leftInstallments} left';

    final canPrev = _year > _minYear;
    final canNext = _year < _maxYear;
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return V3Sheet(
      key: V3LoanFirstEmiPickerSheet.sheetKey,
      title: 'First EMI',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Semantics(
                container: true,
                button: true,
                enabled: canPrev,
                label: 'Previous year',
                onTap: canPrev ? () => setState(() => _year--) : null,
                excludeSemantics: true,
                child: Opacity(
                  opacity: canPrev ? 1.0 : 0.4,
                  child: Material(
                    color: V3Colors.paper,
                    shape: pillShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: V3LoanFirstEmiPickerSheet.prevYearButtonKey,
                      customBorder: pillShape,
                      onTap: canPrev ? () => setState(() => _year--) : null,
                      child: SizedBox(
                        width: V3Size.minTapTarget,
                        height: V3Size.minTapTarget,
                        child: Center(
                          child: V3Icons.of(
                            V3IconKey.chevronLeft,
                            size: V3Size.addHeaderChevron,
                            color: V3Colors.ink,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                '$_year',
                key: V3LoanFirstEmiPickerSheet.yearLabelKey,
                style: V3Text.monoCard
                    .copyWith(color: V3Colors.ink)
                    .resolveBold(context),
              ),
              Semantics(
                container: true,
                button: true,
                enabled: canNext,
                label: 'Next year',
                onTap: canNext ? () => setState(() => _year++) : null,
                excludeSemantics: true,
                child: Opacity(
                  opacity: canNext ? 1.0 : 0.4,
                  child: Material(
                    color: V3Colors.paper,
                    shape: pillShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: V3LoanFirstEmiPickerSheet.nextYearButtonKey,
                      customBorder: pillShape,
                      onTap: canNext ? () => setState(() => _year++) : null,
                      child: SizedBox(
                        width: V3Size.minTapTarget,
                        height: V3Size.minTapTarget,
                        child: Center(
                          child: V3Icons.of(
                            V3IconKey.chevronRight,
                            size: V3Size.addHeaderChevron,
                            color: V3Colors.ink,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              for (var m = 1; m <= 12; m++)
                V3Chip(
                  key: V3LoanFirstEmiPickerSheet.monthChipKey(m),
                  label: kV3BillShortMonths[m - 1],
                  selected: _month == m,
                  onSelected: (_) => setState(() => _month = m),
                ),
            ],
          ),
          const SizedBox(height: V3Space.cardPadding),
          V3InlineMonoText(
            key: V3LoanFirstEmiPickerSheet.captionKey,
            text: caption,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3LoanFirstEmiPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(_selectedKey),
          ),
        ],
      ),
    );
  }
}

/// Discard-style confirmation sheet shown before deleting a loan that has paid
/// history (`V3.4h` item 3: *"deleting a loan with paid history asks first,
/// Discard-style"*).
class V3DeleteLoanConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_delete_loan_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_delete_loan_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_delete_loan_confirm_keep');

  final String loanName;
  final int paidCount;
  final VoidCallback onConfirmDelete;
  final VoidCallback onKeep;

  const V3DeleteLoanConfirmSheet({
    super.key,
    required this.loanName,
    required this.paidCount,
    required this.onConfirmDelete,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required String loanName,
    required int paidCount,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (dialogContext) => V3DeleteLoanConfirmSheet(
        loanName: loanName,
        paidCount: paidCount,
        onConfirmDelete: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final cleanName = loanName.trim().isNotEmpty ? loanName.trim() : 'this loan';
    final countWord = paidCount == 1 ? 'EMI' : 'EMIs';
    final body = paidCount > 0
        ? 'Removes $cleanName and its $paidCount paid $countWord from Loans.'
        : 'Removes $cleanName from Loans.';

    return V3Sheet(
      key: sheetKey,
      title: 'Delete this loan?',
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3InlineMonoText(
            text: body,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: confirmButtonKey,
            label: 'Delete',
            expand: true,
            onPressed: onConfirmDelete,
          ),
          const SizedBox(height: V3Space.sm),
          V3Button.secondary(
            key: keepButtonKey,
            label: 'Keep it',
            expand: true,
            onPressed: onKeep,
          ),
        ],
      ),
    );
  }
}
