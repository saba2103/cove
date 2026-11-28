import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../income/v3_income_pickers.dart' show V3IncomeAmountField;
import '../money/money_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'bill_sheet_helpers.dart';

/// Shows a `3.2 s` ([V3Motion.toast]) Undo/info toast on the nearest
/// [V3ToastHost] (falling back to [CoveToastHost] when hosted outside `V3Shell`).
void showV3BillToast({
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

/// Shared bottom-sheet frame for Cove v3 Bills & Subscriptions add and edit
/// sheets (`V3.4d`; Figma `486:16384`, `486:16481`, `486:16630`):
/// - [V3Sheet] (`24dp` top squircle via `CoveShape`, `36×4dp` drag handle,
///   drag-down to dismiss, keyboard-aware bottom inset).
/// - Top bar with the `48×48dp` isometric [V3PrimaryIconKey.bill] or
///   [V3PrimaryIconKey.subscription] icon on the left and an optional
///   [topTrailing] widget (`"Monthly bill / Subscription"` segmented switch on
///   Add, or category caps on Edit) on the right.
/// - Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) confirmation whenever
///   dismissing via drag-down, grabber, scrim, or system Back with
///   [hasUnsavedInput] `== true`.
class V3BillSheetShell extends StatefulWidget {
  static const ValueKey<String> shellKey =
      ValueKey<String>('v3_bill_sheet_shell');

  final CommitmentKind kind;
  final Widget? topTrailing;
  final bool hasUnsavedInput;
  final VoidCallback onCloseConfirmed;
  final Widget child;

  const V3BillSheetShell({
    super.key,
    required this.kind,
    this.topTrailing,
    required this.hasUnsavedInput,
    required this.onCloseConfirmed,
    required this.child,
  });

  @override
  State<V3BillSheetShell> createState() => V3BillSheetShellState();
}

class V3BillSheetShellState extends State<V3BillSheetShell> {
  bool _promptOpen = false;

  /// Requests closing the sheet, prompting `"Discard this?"` when
  /// [V3BillSheetShell.hasUnsavedInput] is `true`.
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
    final iconKey = widget.kind == CommitmentKind.subscription
        ? V3PrimaryIconKey.subscription
        : V3PrimaryIconKey.bill;
    final iconWidget = V3PrimaryIcon(
      icon: iconKey,
      size: V3Size.primaryIcon,
      excludeFromSemantics: true,
    );

    if (widget.topTrailing == null) {
      return Align(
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
      body: Align(
        alignment: Alignment.centerLeft,
        child: iconWidget,
      ),
      trailing: widget.topTrailing!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = V3Sheet(
      key: V3BillSheetShell.shellKey,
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

/// Top-right `"Monthly bill / Subscription"` segmented switch on the Add sheet
/// (`V3.4d` items 1 & 2; Figma `486:16393`, `486:16490`).
class V3BillKindSwitch extends StatelessWidget {
  static const ValueKey<String> switchKey =
      ValueKey<String>('v3_bill_kind_switch');
  static const ValueKey<String> monthlyBillKey =
      ValueKey<String>('v3_bill_kind_monthly_bill');
  static const ValueKey<String> subscriptionKey =
      ValueKey<String>('v3_bill_kind_subscription');

  final CommitmentKind selected;
  final ValueChanged<CommitmentKind> onChanged;

  const V3BillKindSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  Widget _buildSegment(
    BuildContext context, {
    required Key key,
    required String label,
    required CommitmentKind kind,
  }) {
    final isSelected = selected == kind;
    final textColor = isSelected ? V3Colors.paper : V3Colors.graphite;
    final pillShape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: label,
      onTap: () => onChanged(kind),
      excludeSemantics: true,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(kind),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: isSelected ? V3Colors.ink : Colors.transparent,
                shape: pillShape,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: V3Space.gridGap,
                  vertical: V3Space.navPadding,
                ),
                child: Text(
                  label,
                  style: V3Text.pill
                      .copyWith(color: textColor)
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
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    const verticalHitOverhang =
        (V3Size.minTapTarget - V3Size.chipHeight) / 2.0;

    final billSeg = _buildSegment(
      context,
      key: monthlyBillKey,
      label: 'Monthly bill',
      kind: CommitmentKind.bill,
    );
    final subSeg = _buildSegment(
      context,
      key: subscriptionKey,
      label: 'Subscription',
      kind: CommitmentKind.subscription,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final stackSegments = textScale > 1.45 && availWidth < 440.0;

        if (stackSegments) {
          return DecoratedBox(
            key: switchKey,
            decoration: CoveShape.decoration(
              V3Radius.chip,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: Padding(
              padding: const EdgeInsets.all(V3Space.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  billSeg,
                  const SizedBox(height: V3Space.xxs),
                  subSeg,
                ],
              ),
            ),
          );
        }

        return Stack(
          key: switchKey,
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              top: textScale > 1.2 ? 0.0 : verticalHitOverhang,
              bottom: textScale > 1.2 ? 0.0 : verticalHitOverhang,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.chip,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  billSeg,
                  const SizedBox(width: V3Space.xxs),
                  subSeg,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DashedBillChipBorderPainter extends CustomPainter {
  final Color color;

  const _DashedBillChipBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );
    final path = shape.getOuterPath(Offset.zero & size);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3Size.hairline;

    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = (dist + V3Space.xs).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += V3Space.xs + V3Space.xxs + V3Size.hairline;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBillChipBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// `CATEGORY` chip wrap (`Rent, Home, Internet, Phone, Car, Insurance` for
/// bills; `Streaming, Music, Cloud, Software, Shopping, Fitness` for
/// subscriptions; never seeding Figma's `"Lyla & Cabo"` placeholder) plus
/// inline `"+ New"` custom category addition (`V3.4d` items 1 & 2;
/// Figma `486:16403`, `486:16500`, `486:16660`).
class V3BillCategoryChips extends StatefulWidget {
  static const ValueKey<String> addNewChipKey =
      ValueKey<String>('v3_bill_category_add_new');
  static const ValueKey<String> customInputKey =
      ValueKey<String>('v3_bill_category_custom_input');
  static const ValueKey<String> customConfirmKey =
      ValueKey<String>('v3_bill_category_custom_confirm');

  static ValueKey<String> chipKey(String label) =>
      ValueKey<String>('v3_bill_category_chip_$label');

  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String> onSelectCategory;
  final ValueChanged<String> onAddCustomCategory;
  final ValueChanged<String>? onCustomDraftChanged;

  const V3BillCategoryChips({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onSelectCategory,
    required this.onAddCustomCategory,
    this.onCustomDraftChanged,
  });

  @override
  State<V3BillCategoryChips> createState() => _V3BillCategoryChipsState();
}

class _V3BillCategoryChipsState extends State<V3BillCategoryChips> {
  bool _addingCustom = false;
  late final TextEditingController _customController;
  late final FocusNode _customFocusNode;

  @override
  void initState() {
    super.initState();
    _customController = TextEditingController();
    _customFocusNode = FocusNode()
      ..addListener(() {
        if (!mounted) return;
        if (!_customFocusNode.hasFocus && _addingCustom) {
          _commitOrCancelCustom();
        }
      });
  }

  @override
  void dispose() {
    _customController.dispose();
    _customFocusNode.dispose();
    super.dispose();
  }

  void _openCustomInput() {
    setState(() {
      _addingCustom = true;
      _customController.clear();
    });
    widget.onCustomDraftChanged?.call('');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _customFocusNode.requestFocus();
    });
  }

  void _commitOrCancelCustom() {
    final raw = _customController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    setState(() {
      _addingCustom = false;
      _customController.clear();
    });
    widget.onCustomDraftChanged?.call('');
    if (raw.isNotEmpty) {
      widget.onAddCustomCategory(raw);
    }
  }

  Widget _buildDashedAddNewChip(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      label: 'Add custom category',
      onTap: _openCustomInput,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3BillCategoryChips.addNewChipKey,
          customBorder: shape,
          onTap: _openCustomInput,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: CustomPaint(
                painter: const _DashedBillChipBorderPainter(
                  color: V3Colors.midMark,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.chipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.cardPadding,
                      vertical: V3Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+ New',
                          style: V3Text.secondary
                              .copyWith(color: V3Colors.graphite)
                              .resolveBold(context),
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

  Widget _buildInlineCustomEditor(BuildContext context) {
    final pillShape = CoveShape.decoration(
      V3Radius.chip,
      color: V3Colors.paper,
      side: const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke),
      smoothing: V3Radius.smoothing,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: V3Size.minTapTarget,
        maxWidth: V3Size.illustrationLarge,
      ),
      child: Center(
        widthFactor: 1.0,
        heightFactor: 1.0,
        child: DecoratedBox(
          decoration: pillShape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
            child: Padding(
              padding: const EdgeInsets.only(
                left: V3Space.cardPadding,
                right: V3Space.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: Semantics(
                      label: 'New category name',
                      child: TextField(
                        key: V3BillCategoryChips.customInputKey,
                        controller: _customController,
                        focusNode: _customFocusNode,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        style: V3Text.pill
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
                            vertical: V3Space.cardPadding,
                          ),
                          hintText: 'Category',
                          hintStyle: V3Text.secondary
                              .copyWith(color: V3Colors.midText)
                              .resolveBold(context),
                        ),
                        onChanged: (val) =>
                            widget.onCustomDraftChanged?.call(val),
                        onSubmitted: (_) => _commitOrCancelCustom(),
                      ),
                    ),
                  ),
                  Semantics(
                    container: true,
                    button: true,
                    label: 'Add category',
                    onTap: _commitOrCancelCustom,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: V3BillCategoryChips.customConfirmKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: _commitOrCancelCustom,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: V3Size.minTapTarget,
                          minHeight: V3Size.minTapTarget,
                        ),
                        child: Center(
                          child: V3Icons.of(
                            V3IconKey.check,
                            size: V3Size.chevron,
                            color: V3Colors.ink,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'CATEGORY',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final cat in widget.categories)
              V3Chip(
                key: V3BillCategoryChips.chipKey(cat),
                label: cat,
                selected:
                    widget.selectedCategory.toLowerCase() == cat.toLowerCase(),
                onSelected: (_) => widget.onSelectCategory(cat),
              ),
            if (_addingCustom)
              _buildInlineCustomEditor(context)
            else
              _buildDashedAddNewChip(context),
          ],
        ),
      ],
    );
  }
}

/// Result returned by [V3HowOftenSheet].
@immutable
class V3HowOftenSelection {
  final V3BillCycle cycle;
  final int annualMonth;

  const V3HowOftenSelection({
    required this.cycle,
    required this.annualMonth,
  });
}

/// `"How often?"` picker sheet (`V3.4d` item 2; Figma `486:16577`,
/// `money.js:330-336`):
/// - Cadence chips: `Every month`, `Every 3 months`, `Every 6 months`,
///   `Every year`.
/// - When `Every year` is selected: `WHICH MONTH` (`Jan..Dec`), live monthly
///   set-aside line (`"Every year on 15 Mar. Put aside ₹125 a month and it’s ready."`),
///   and primary burnt `"Done"` button.
class V3HowOftenSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_how_often_sheet');
  static const ValueKey<String> helperLineKey =
      ValueKey<String>('v3_how_often_helper_line');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_how_often_done');

  static ValueKey<String> cycleChipKey(V3BillCycle cycle) =>
      ValueKey<String>('v3_how_often_cycle_${cycle.wireValue}');

  static ValueKey<String> monthChipKey(int month) =>
      ValueKey<String>('v3_how_often_month_$month');

  final V3BillCycle initialCycle;
  final int initialAnnualMonth;
  final int dueDay;
  final bool lastDay;
  final double amount;
  final String currencySymbol;
  final ValueChanged<V3HowOftenSelection> onDone;
  final VoidCallback onCancel;

  const V3HowOftenSheet({
    super.key,
    required this.initialCycle,
    required this.initialAnnualMonth,
    required this.dueDay,
    this.lastDay = false,
    required this.amount,
    this.currencySymbol = '₹',
    required this.onDone,
    required this.onCancel,
  });

  static Future<V3HowOftenSelection?> show({
    required BuildContext context,
    required V3BillCycle initialCycle,
    required int initialAnnualMonth,
    required int dueDay,
    bool lastDay = false,
    required double amount,
    String currencySymbol = '₹',
  }) {
    return V3Sheet.show<V3HowOftenSelection>(
      context: context,
      barrierLabel: 'Dismiss cadence picker',
      builder: (dialogContext) => V3HowOftenSheet(
        initialCycle: initialCycle,
        initialAnnualMonth: initialAnnualMonth.clamp(1, 12),
        dueDay: dueDay,
        lastDay: lastDay,
        amount: amount,
        currencySymbol: currencySymbol,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3HowOftenSheet> createState() => _V3HowOftenSheetState();
}

class _V3HowOftenSheetState extends State<V3HowOftenSheet> {
  late V3BillCycle _selectedCycle;
  late int _selectedMonth;

  @override
  void initState() {
    super.initState();
    _selectedCycle = widget.initialCycle;
    _selectedMonth = widget.initialAnnualMonth.clamp(1, 12);
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3HowOftenSheet.sheetKey,
      title: 'How often?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              for (final cycle in V3BillCycle.values)
                V3Chip(
                  key: V3HowOftenSheet.cycleChipKey(cycle),
                  label: cycle.label,
                  monoFigures: cycle == V3BillCycle.quarterly ||
                      cycle == V3BillCycle.biannual,
                  selected: _selectedCycle == cycle,
                  onSelected: (_) => setState(() => _selectedCycle = cycle),
                ),
            ],
          ),
          if (_selectedCycle.isAnnual) ...[
            const SizedBox(height: V3Space.md),
            Text(
              'WHICH MONTH',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                for (var m = 1; m <= 12; m++)
                  V3Chip(
                    key: V3HowOftenSheet.monthChipKey(m),
                    label: kV3BillShortMonths[m - 1],
                    selected: _selectedMonth == m,
                    onSelected: (_) => setState(() => _selectedMonth = m),
                  ),
              ],
            ),
            const SizedBox(height: V3Space.cardPadding),
            V3InlineMonoText(
              key: V3HowOftenSheet.helperLineKey,
              text: formatHowOftenYearlyHelperLine(
                dueDay: widget.dueDay,
                lastDay: widget.lastDay,
                annualMonth: _selectedMonth,
                amount: widget.amount,
                currencySymbol: widget.currencySymbol,
              ),
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.secondary.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: V3Colors.graphite,
              ),
            ),
          ],
          const SizedBox(height: V3Space.md),
          V3Button.primary(
            key: V3HowOftenSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(
              V3HowOftenSelection(
                cycle: _selectedCycle,
                annualMonth: _selectedMonth,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Result returned by [V3BillDueOnPickerSheet].
@immutable
class V3BillDueDaySelection {
  final int dueDay;
  final bool lastDay;

  const V3BillDueDaySelection({
    required this.dueDay,
    required this.lastDay,
  });
}

/// Day-of-month picker sheet (`"Which day of the month?"`, Figma `486:21617`):
/// - `1..31` grid (clamped to `maxSelectableDaysInAnnualMonth` when annual)
///   plus `"Last day"` option (`486:21744`).
/// - Live schedule caption (`"Repeats on the 10th. Next one is Tue 10 Nov."`).
/// - Primary burnt `"Done"` button (`486:21749`).
class V3BillDueOnPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bill_due_on_picker_sheet');
  static const ValueKey<String> lastDayButtonKey =
      ValueKey<String>('v3_bill_due_on_last_day');
  static const ValueKey<String> captionKey =
      ValueKey<String>('v3_bill_due_on_caption');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_bill_due_on_done');

  static ValueKey<String> dayKey(int day) =>
      ValueKey<String>('v3_bill_due_on_day_$day');

  final int initialDay;
  final bool initialLastDay;
  final V3BillCycle cycle;
  final int annualMonth;
  final DateTime today;
  final ValueChanged<V3BillDueDaySelection> onDone;
  final VoidCallback onCancel;

  const V3BillDueOnPickerSheet({
    super.key,
    required this.initialDay,
    this.initialLastDay = false,
    this.cycle = V3BillCycle.monthly,
    this.annualMonth = 3,
    required this.today,
    required this.onDone,
    required this.onCancel,
  });

  static Future<V3BillDueDaySelection?> show({
    required BuildContext context,
    required int initialDay,
    bool initialLastDay = false,
    V3BillCycle cycle = V3BillCycle.monthly,
    int annualMonth = 3,
    required DateTime today,
  }) {
    return V3Sheet.show<V3BillDueDaySelection>(
      context: context,
      barrierLabel: 'Dismiss due day picker',
      builder: (dialogContext) => V3BillDueOnPickerSheet(
        initialDay: initialDay,
        initialLastDay: initialLastDay,
        cycle: cycle,
        annualMonth: annualMonth,
        today: today,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3BillDueOnPickerSheet> createState() => _V3BillDueOnPickerSheetState();
}

class _V3BillDueOnPickerSheetState extends State<V3BillDueOnPickerSheet> {
  late int _selectedDay;
  late bool _isLastDay;

  int get _maxDay => widget.cycle.isAnnual
      ? maxSelectableDaysInAnnualMonth(widget.annualMonth)
      : 31;

  @override
  void initState() {
    super.initState();
    _isLastDay = widget.initialLastDay;
    _selectedDay = widget.initialDay.clamp(1, _maxDay);
  }

  Widget _buildDayCell(BuildContext context, int day) {
    final isSelected = !_isLastDay && _selectedDay == day;
    final shape = CoveShape.border(
      V3Radius.iconPlate,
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
        color: isSelected ? V3Colors.ink : V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3BillDueOnPickerSheet.dayKey(day),
          customBorder: shape,
          onTap: () => setState(() {
            _isLastDay = false;
            _selectedDay = day;
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              child: Text(
                '$day',
                style: V3Text.monoAmount
                    .copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w400,
                      color: isSelected ? V3Colors.paper : V3Colors.ink,
                    )
                    .resolveBold(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLastDayCell(BuildContext context) {
    final isSelected = _isLastDay;
    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: 'Last day',
      onTap: () => setState(() {
        _isLastDay = true;
        _selectedDay = _maxDay;
      }),
      excludeSemantics: true,
      child: Material(
        color: isSelected ? V3Colors.ink : V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3BillDueOnPickerSheet.lastDayButtonKey,
          customBorder: shape,
          onTap: () => setState(() {
            _isLastDay = true;
            _selectedDay = _maxDay;
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.sm),
                child: Text(
                  'Last day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V3Text.pill
                      .copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? V3Colors.paper : V3Colors.ink,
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
    final maxDay = _maxDay;
    final caption = formatBillDueDayPickerCaption(
      cycle: widget.cycle,
      dueDay: _isLastDay ? 31 : _selectedDay,
      lastDay: _isLastDay,
      annualMonth: widget.annualMonth,
      today: widget.today,
    );

    return V3Sheet(
      key: V3BillDueOnPickerSheet.sheetKey,
      title: 'Which day of the month?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              const minSevenColWidth =
                  7 * V3Size.minTapTarget + 6 * V3Space.calendarGap;
              final cols = (constraints.maxWidth >= minSevenColWidth &&
                      textScale <= 1.35)
                  ? 7
                  : 5;
              final rows = <Widget>[];
              var placedLastDayInline = false;

              for (var start = 1; start <= maxDay; start += cols) {
                if (rows.isNotEmpty) {
                  rows.add(const SizedBox(height: V3Space.calendarGap));
                }
                final countInRow = (maxDay - start + 1).clamp(1, cols);
                final remCols = cols - countInRow;

                if (start + cols > maxDay && remCols >= 3 && textScale <= 1.2) {
                  placedLastDayInline = true;
                  rows.add(
                    Row(
                      children: [
                        for (var c = 0; c < countInRow; c++) ...[
                          if (c > 0)
                            const SizedBox(width: V3Space.calendarGap),
                          Expanded(child: _buildDayCell(context, start + c)),
                        ],
                        const SizedBox(width: V3Space.calendarGap),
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
                          if (col > 0)
                            const SizedBox(width: V3Space.calendarGap),
                          Expanded(
                            child: (start + col <= maxDay)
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
            key: V3BillDueOnPickerSheet.captionKey,
            text: caption,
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
            key: V3BillDueOnPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(
              V3BillDueDaySelection(
                dueDay: _isLastDay ? 31 : _selectedDay,
                lastDay: _isLastDay,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Result returned by [V3BillWhoPaysSheet].
@immutable
class V3BillWhoPaysSelection {
  final CommitmentWhoPays whoPays;
  final CommitmentCustomSplit? customSplit;

  const V3BillWhoPaysSelection({
    required this.whoPays,
    this.customSplit,
  });
}

/// `"Who pays?"` picker sheet (`V3.4d` items 1 & 2):
/// - Chips: `You`, `<Partner>`, `Both` (`You` only when solo).
/// - When `Both` is selected: `Split evenly` (`"₹750 each"` when amount > 0) or
///   `Custom split` (`YOU` and `<PARTNER>` rupee fields that auto-balance to
///   the bill amount and store `splitJson` on save).
class V3BillWhoPaysSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bill_who_pays_sheet');
  static const ValueKey<String> splitEvenChipKey =
      ValueKey<String>('v3_bill_split_even_chip');
  static const ValueKey<String> splitCustomChipKey =
      ValueKey<String>('v3_bill_split_custom_chip');
  static const ValueKey<String> youAmountInputKey =
      ValueKey<String>('v3_bill_split_you_input');
  static const ValueKey<String> partnerAmountInputKey =
      ValueKey<String>('v3_bill_split_partner_input');
  static const ValueKey<String> splitErrorKey =
      ValueKey<String>('v3_bill_split_error');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_bill_who_pays_done');

  static ValueKey<String> whoChipKey(CommitmentWhoPays who) =>
      ValueKey<String>('v3_bill_who_chip_${who.wireValue}');

  final CommitmentWhoPays initialWhoPays;
  final CommitmentCustomSplit? initialCustomSplit;
  final String partnerName;
  final bool hasPartner;
  final double? billAmount;
  final String currencySymbol;
  final ValueChanged<V3BillWhoPaysSelection> onDone;
  final VoidCallback onCancel;

  const V3BillWhoPaysSheet({
    super.key,
    required this.initialWhoPays,
    this.initialCustomSplit,
    required this.partnerName,
    this.hasPartner = true,
    this.billAmount,
    this.currencySymbol = '₹',
    required this.onDone,
    required this.onCancel,
  });

  static Future<V3BillWhoPaysSelection?> show({
    required BuildContext context,
    required CommitmentWhoPays initialWhoPays,
    CommitmentCustomSplit? initialCustomSplit,
    required String partnerName,
    bool hasPartner = true,
    double? billAmount,
    String currencySymbol = '₹',
  }) {
    return V3Sheet.show<V3BillWhoPaysSelection>(
      context: context,
      barrierLabel: 'Dismiss who pays picker',
      builder: (dialogContext) => V3BillWhoPaysSheet(
        initialWhoPays: initialWhoPays,
        initialCustomSplit: initialCustomSplit,
        partnerName: partnerName,
        hasPartner: hasPartner,
        billAmount: billAmount,
        currencySymbol: currencySymbol,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3BillWhoPaysSheet> createState() => _V3BillWhoPaysSheetState();
}

class _V3BillWhoPaysSheetState extends State<V3BillWhoPaysSheet> {
  late CommitmentWhoPays _whoPays;
  late bool _isCustomSplit;
  late final TextEditingController _youCtrl;
  late final TextEditingController _partnerCtrl;
  late final FocusNode _youFocus;
  late final FocusNode _partnerFocus;
  bool _updatingAutoBalance = false;

  String get _cleanPartner => widget.partnerName.trim().isNotEmpty
      ? widget.partnerName.trim()
      : 'Partner';

  double? get _totalAmount =>
      (widget.billAmount != null &&
              widget.billAmount!.isFinite &&
              widget.billAmount! > 0)
          ? widget.billAmount
          : null;

  @override
  void initState() {
    super.initState();
    _whoPays = widget.hasPartner ? widget.initialWhoPays : CommitmentWhoPays.you;
    _isCustomSplit = widget.initialCustomSplit != null;

    String initYou = '';
    String initPartner = '';
    if (widget.initialCustomSplit != null) {
      initYou = formatBillAmountForField(widget.initialCustomSplit!.youAmount);
      initPartner = formatBillAmountForField(
        widget.initialCustomSplit!.ancyAmount,
      );
    } else if (_totalAmount != null) {
      final totalPaise = moneyAmountInPaise(_totalAmount!);
      final youPaise = (totalPaise / 2.0).round();
      final partnerPaise = totalPaise - youPaise;
      initYou = formatBillAmountForField(paiseToRupees(youPaise));
      initPartner = formatBillAmountForField(paiseToRupees(partnerPaise));
    }

    _youCtrl = TextEditingController(text: initYou);
    _partnerCtrl = TextEditingController(text: initPartner);
    _youFocus = FocusNode()..addListener(_onFocusChange);
    _partnerFocus = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _youCtrl.dispose();
    _partnerCtrl.dispose();
    _youFocus
      ..removeListener(_onFocusChange)
      ..dispose();
    _partnerFocus
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  double? _parseField(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
    if (cleaned.isEmpty) return null;
    final v = double.tryParse(cleaned);
    if (v == null || !v.isFinite || v < 0) return null;
    return v;
  }

  void _handleYouChanged(String raw) {
    if (_updatingAutoBalance) return;
    final total = _totalAmount;
    final youVal = _parseField(raw);
    if (total != null && youVal != null) {
      final remPaise = moneyAmountInPaise(total) - moneyAmountInPaise(youVal);
      if (remPaise >= 0) {
        _updatingAutoBalance = true;
        final formatted = remPaise == 0
            ? '0'
            : formatBillAmountForField(paiseToRupees(remPaise));
        _partnerCtrl.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
        _updatingAutoBalance = false;
      }
    }
    setState(() {});
  }

  void _handlePartnerChanged(String raw) {
    if (_updatingAutoBalance) return;
    final total = _totalAmount;
    final partnerVal = _parseField(raw);
    if (total != null && partnerVal != null) {
      final remPaise =
          moneyAmountInPaise(total) - moneyAmountInPaise(partnerVal);
      if (remPaise >= 0) {
        _updatingAutoBalance = true;
        final formatted = remPaise == 0
            ? '0'
            : formatBillAmountForField(paiseToRupees(remPaise));
        _youCtrl.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
        _updatingAutoBalance = false;
      }
    }
    setState(() {});
  }

  ({CommitmentCustomSplit? split, String? errorText}) _evaluateCustomSplit() {
    if (_whoPays != CommitmentWhoPays.both || !_isCustomSplit) {
      return (split: null, errorText: null);
    }
    final youVal = _parseField(_youCtrl.text);
    final partnerVal = _parseField(_partnerCtrl.text);
    if (youVal == null || partnerVal == null) {
      return (split: null, errorText: 'Enter both shares.');
    }
    if (youVal == 0 && partnerVal == 0) {
      return (split: null, errorText: 'Shares must be above zero.');
    }
    final total = _totalAmount;
    if (total != null) {
      final sumPaise =
          moneyAmountInPaise(youVal) + moneyAmountInPaise(partnerVal);
      final targetPaise = moneyAmountInPaise(total);
      if (sumPaise != targetPaise) {
        final formattedTarget = formatCoveAmount(total);
        return (
          split: null,
          errorText:
              'Shares must add up to ${widget.currencySymbol}$formattedTarget.',
        );
      }
    }
    return (
      split: CommitmentCustomSplit(youAmount: youVal, ancyAmount: partnerVal),
      errorText: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final customEval = _evaluateCustomSplit();
    final canSave = customEval.errorText == null;

    return V3Sheet(
      key: V3BillWhoPaysSheet.sheetKey,
      title: 'Who pays?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3BillWhoPaysSheet.whoChipKey(CommitmentWhoPays.you),
                label: 'You',
                selected: _whoPays == CommitmentWhoPays.you,
                onSelected: (_) =>
                    setState(() => _whoPays = CommitmentWhoPays.you),
              ),
              if (widget.hasPartner) ...[
                V3Chip(
                  key: V3BillWhoPaysSheet.whoChipKey(CommitmentWhoPays.ancy),
                  label: _cleanPartner,
                  selected: _whoPays == CommitmentWhoPays.ancy,
                  onSelected: (_) =>
                      setState(() => _whoPays = CommitmentWhoPays.ancy),
                ),
                V3Chip(
                  key: V3BillWhoPaysSheet.whoChipKey(CommitmentWhoPays.both),
                  label: 'Both',
                  selected: _whoPays == CommitmentWhoPays.both,
                  onSelected: (_) =>
                      setState(() => _whoPays = CommitmentWhoPays.both),
                ),
              ],
            ],
          ),
          if (widget.hasPartner && _whoPays == CommitmentWhoPays.both) ...[
            const SizedBox(height: V3Space.lg),
            Text(
              'HOW IT’S SPLIT',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                V3Chip(
                  key: V3BillWhoPaysSheet.splitEvenChipKey,
                  label: 'Split evenly',
                  selected: !_isCustomSplit,
                  onSelected: (_) => setState(() => _isCustomSplit = false),
                ),
                V3Chip(
                  key: V3BillWhoPaysSheet.splitCustomChipKey,
                  label: 'Custom split',
                  selected: _isCustomSplit,
                  onSelected: (_) => setState(() => _isCustomSplit = true),
                ),
              ],
            ),
            if (!_isCustomSplit) ...[
              const SizedBox(height: V3Space.sm),
              V3InlineMonoText(
                text: formatBillWhoPaysValue(
                  whoPays: CommitmentWhoPays.both,
                  partnerName: _cleanPartner,
                  amount: _totalAmount,
                  currencySymbol: widget.currencySymbol,
                ),
                proseStyle:
                    V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.secondary.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: V3Colors.graphite,
                ),
              ),
            ] else ...[
              const SizedBox(height: V3Space.lg),
              V3IncomeAmountField(
                fieldKey: V3BillWhoPaysSheet.youAmountInputKey,
                capsLabel: 'YOU',
                semanticLabel: 'Your share in rupees',
                controller: _youCtrl,
                focusNode: _youFocus,
                largeFigure: false,
                onChanged: _handleYouChanged,
              ),
              const SizedBox(height: V3Space.lg),
              V3IncomeAmountField(
                fieldKey: V3BillWhoPaysSheet.partnerAmountInputKey,
                capsLabel: _cleanPartner.toUpperCase(),
                semanticLabel: '$_cleanPartner share in rupees',
                controller: _partnerCtrl,
                focusNode: _partnerFocus,
                largeFigure: false,
                onChanged: _handlePartnerChanged,
              ),
              if (customEval.errorText != null) ...[
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3BillWhoPaysSheet.splitErrorKey,
                  text: customEval.errorText!,
                  proseStyle: V3Text.secondary.copyWith(color: V3Colors.burnt),
                  monoStyle: V3Text.secondary.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: V3Colors.burnt,
                  ),
                ),
              ],
            ],
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3BillWhoPaysSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: canSave
                ? () => widget.onDone(
                      V3BillWhoPaysSelection(
                        whoPays: _whoPays,
                        customSplit: _whoPays == CommitmentWhoPays.both &&
                                _isCustomSplit
                            ? customEval.split
                            : null,
                      ),
                    )
                : null,
          ),
        ],
      ),
    );
  }
}

/// `"Remind me"` picker sheet (`V3.4d` items 1 & 2: `0` to `7` days before,
/// from `"On the day"` to `"1 week before"`).
class V3BillRemindMeSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bill_remind_me_sheet');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_bill_remind_me_done');

  static ValueKey<String> dayChipKey(int days) =>
      ValueKey<String>('v3_bill_remind_me_$days');

  final int initialDaysBefore;
  final ValueChanged<int> onDone;
  final VoidCallback onCancel;

  const V3BillRemindMeSheet({
    super.key,
    required this.initialDaysBefore,
    required this.onDone,
    required this.onCancel,
  });

  static Future<int?> show({
    required BuildContext context,
    required int initialDaysBefore,
  }) {
    return V3Sheet.show<int>(
      context: context,
      barrierLabel: 'Dismiss reminder picker',
      builder: (dialogContext) => V3BillRemindMeSheet(
        initialDaysBefore: initialDaysBefore.clamp(0, 7),
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3BillRemindMeSheet> createState() => _V3BillRemindMeSheetState();
}

class _V3BillRemindMeSheetState extends State<V3BillRemindMeSheet> {
  late int _selectedDays;

  @override
  void initState() {
    super.initState();
    _selectedDays = widget.initialDaysBefore.clamp(0, 7);
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3BillRemindMeSheet.sheetKey,
      title: 'Remind me',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              for (var d = 0; d <= 7; d++)
                V3Chip(
                  key: V3BillRemindMeSheet.dayChipKey(d),
                  label: formatBillRemindMeLabel(d),
                  monoFigures: d >= 1,
                  selected: _selectedDays == d,
                  onSelected: (_) => setState(() => _selectedDays = d),
                ),
            ],
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3BillRemindMeSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(_selectedDays),
          ),
        ],
      ),
    );
  }
}

/// Rule 6 confirmation sheet for `"Stop this bill"` or `"Cancel subscription"`
/// (`V3.4d` item 4).
class V3StopBillConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_stop_bill_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_stop_bill_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_stop_bill_confirm_keep');

  final CommitmentKind kind;
  final String name;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;

  const V3StopBillConfirmSheet({
    super.key,
    required this.kind,
    required this.name,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required CommitmentKind kind,
    required String name,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (dialogContext) => V3StopBillConfirmSheet(
        kind: kind,
        name: name,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final isSub = kind == CommitmentKind.subscription;
    final title = isSub ? 'Cancel subscription?' : 'Stop this bill?';
    final body = isSub
        ? 'Cove stops counting $name from next month. Past payments stay.'
        : 'Cove stops counting $name from next month. Past payments stay.';
    final confirmLabel = isSub ? 'Cancel subscription' : 'Stop bill';

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final confirmBtn = V3Button.primary(
      key: confirmButtonKey,
      label: confirmLabel,
      expand: true,
      onPressed: onConfirm,
    );
    final keepBtn = V3Button.secondary(
      key: keepButtonKey,
      label: 'Keep it',
      outlined: true,
      expand: true,
      onPressed: onKeep,
    );

    return V3Sheet(
      key: sheetKey,
      title: title,
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            body,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xl),
          if (textScale > 1.35) ...[
            confirmBtn,
            const SizedBox(height: V3Space.sm),
            keepBtn,
          ] else
            Row(
              children: [
                Expanded(child: keepBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: confirmBtn),
              ],
            ),
        ],
      ),
    );
  }
}
