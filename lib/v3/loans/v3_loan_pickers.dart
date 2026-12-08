import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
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
/// - Rule 6 `"Discard this?"` ([V3DiscardGuard]) confirmation whenever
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
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  void _performClose() {
    if (mounted) widget.onCloseConfirmed();
  }

  /// Requests closing the sheet through [V3DiscardGuard]: `"Discard this?"`
  /// once the form was tapped or [V3LoanSheetShell.hasUnsavedInput] is `true`.
  Future<void> requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return _performClose();
    await guard.requestClose<void>();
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

    return V3DiscardGuard(
      key: _guard,
      isChanged: () => widget.hasUnsavedInput,
      onClose: _performClose,
      child: sheet,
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
    return V3Popup.show<String>(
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

    // NO-FRAME (V3.14j): a picker moved from a sheet to a pop-up (change
    // 59); no frame draws this one as a pop-up.
    return V3Popup(
      key: V3LoanFirstEmiPickerSheet.sheetKey,
      title: 'First EMI',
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

/// Confirm pop-up shown before deleting a loan that has paid history
/// (`V3.4h` item 3: *"deleting a loan with paid history asks first,
/// Discard-style"*; a pop-up since change 49).
// NO-FRAME: the delete loan confirm; today's words in the confirm shape.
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
    final result = await V3Popup.show<bool>(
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

    return V3ConfirmPopup(
      key: sheetKey,
      question: 'Delete this loan?',
      title: loanName.trim().isNotEmpty ? loanName.trim() : null,
      line: body,
      yesLabel: 'Delete',
      noLabel: 'Keep it',
      yesKey: confirmButtonKey,
      noKey: keepButtonKey,
      onYes: onConfirmDelete,
      onNo: onKeep,
    );
  }
}
