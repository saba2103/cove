import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import '../spends/spend_maths.dart' show shortSpendMonthName;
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
/// - Rule 6 `"Discard this?"` ([V3DiscardGuard]) confirmation whenever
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
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  void _performClose() {
    if (mounted) widget.onCloseConfirmed();
  }

  /// Requests closing the sheet through [V3DiscardGuard]: `"Discard this?"`
  /// once the form was tapped or [V3BillSheetShell.hasUnsavedInput] is `true`.
  Future<void> requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return _performClose();
    await guard.requestClose<void>();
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

    return V3DiscardGuard(
      key: _guard,
      isChanged: () => widget.hasUnsavedInput,
      onClose: _performClose,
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

/// Result of [showV3HowOftenPicker].
@immutable
class V3HowOftenSelection {
  final V3BillCycle cycle;
  final int annualMonth;
  const V3HowOftenSelection({required this.cycle, required this.annualMonth});
}

/// How often (V3.14h): the Repeats anatomy for a bill or subscription. Each
/// row says when the next one is due; one tap picks. Every year shows WHICH
/// MONTH under the rows (Figma `692:19806`) and a month tap picks.
// NO-FRAME: How often as a pop-up. Built from the Repeats pop-up of change
// 63 and the WHICH MONTH chips of 692:19806.
Future<V3HowOftenSelection?> showV3HowOftenPicker(
  BuildContext context, {
  required V3BillCycle cycle,
  required int annualMonth,
  required int dueDay,
  required bool lastDay,
  required double amount,
  required DateTime today,
  String currencySymbol = '₹',
}) async {
  final r = await V3Picker.show<V3HowOftenSelection>(
    context,
    builder: (_) => V3HowOftenPicker(
      cycle: cycle,
      annualMonth: annualMonth,
      dueDay: dueDay,
      lastDay: lastDay,
      amount: amount,
      today: today,
      currencySymbol: currencySymbol,
    ),
  );
  return r?.value;
}

class V3HowOftenPicker extends StatefulWidget {
  static ValueKey<String> monthKey(int m) =>
      ValueKey<String>('v3_how_often_month_$m');

  final V3BillCycle cycle;
  final int annualMonth;
  final int dueDay;
  final bool lastDay;
  final double amount;
  final DateTime today;
  final String currencySymbol;

  const V3HowOftenPicker({
    super.key,
    required this.cycle,
    required this.annualMonth,
    required this.dueDay,
    required this.lastDay,
    required this.amount,
    required this.today,
    this.currencySymbol = '₹',
  });

  @override
  State<V3HowOftenPicker> createState() => _V3HowOftenPickerState();
}

class _V3HowOftenPickerState extends State<V3HowOftenPicker> {
  late V3BillCycle _cycle = widget.cycle;

  DateTime _next(V3BillCycle c) =>
      CommitmentsController.computeInitialNextBillingDate(
        anchorLocal: widget.today,
        dueDay: widget.dueDay.clamp(1, 31),
        billingCycle: c.wireValue,
        annualMonth: c.isAnnual ? widget.annualMonth.clamp(1, 12) : null,
        lastDay: widget.lastDay,
      );

  void _pick(V3BillCycle c, int month) => Navigator.of(context).pop(
    V3Picked<V3HowOftenSelection>(
      V3HowOftenSelection(cycle: c, annualMonth: month),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = _cycle;
    final line = c.isAnnual
        ? formatHowOftenYearlyHelperLine(
            dueDay: widget.dueDay,
            lastDay: widget.lastDay,
            annualMonth: widget.annualMonth,
            amount: widget.amount,
            currencySymbol: widget.currencySymbol,
          )
        : 'Next due ${formatBillShortWeekdayDate(_next(c))}.';
    return V3Picker(
      label: 'How often',
      hero: V3PickerHero.word(c.label),
      line: line,
      chooser: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3PickerRows<V3BillCycle>(
            options: [
              for (final x in V3BillCycle.values)
                V3PickerOption(
                  x,
                  x.label,
                  formatBillShortWeekdayDate(_next(x)),
                ),
            ],
            isPicked: (x) => x == c,
            onPick: (x) => x.isAnnual
                ? setState(() => _cycle = x)
                : _pick(x, widget.annualMonth),
          ),
          if (c.isAnnual) ...[
            const SizedBox(height: V3Space.sm),
            Semantics(
              header: true,
              child: Text(
                'WHICH MONTH',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              children: [
                for (var m = 1; m <= 12; m++)
                  V3Chip(
                    key: V3HowOftenPicker.monthKey(m),
                    label: shortSpendMonthName(m),
                    selected: widget.cycle.isAnnual && m == widget.annualMonth,
                    onSelected: (_) => _pick(V3BillCycle.annual, m),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Rule 6 confirm pop-up (change 49) for `"Stop this bill"` or `"Cancel this subscription"`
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
    final result = await V3Popup.show<bool>(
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
    return V3ConfirmPopup(
      key: sheetKey,
      question: isSub ? 'Cancel this subscription?' : 'Stop this bill?',
      title: name,
      line: isSub
          ? 'Cove stops counting it from next month. Cancel it with $name too.'
          : 'No reminders from next month. Payments already made stay in '
              'History.',
      yesLabel: isSub ? 'Cancel it' : 'Stop bill',
      noLabel: 'Keep it',
      yesKey: confirmButtonKey,
      noKey: keepButtonKey,
      onYes: onConfirm,
      onNo: onKeep,
    );
  }
}
