import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'income_data.dart';
import 'income_sheet_helpers.dart';

const List<String> _kWeekdayInitials = <String>[
  'M',
  'T',
  'W',
  'T',
  'F',
  'S',
  'S',
];

/// Shows a `3.2 s` ([V3Motion.toast]) toast with optional `Undo` on the nearest
/// [V3ToastHost] (or legacy [CoveToastHost] when hosted outside `V3Shell`).
void showV3IncomeToast({
  required BuildContext? context,
  V3ToastHostState? toastHost,
  required String message,
  VoidCallback? onUndo,
}) {
  final entry = CoveToastEntry(
    message: message,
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

/// Shared bottom-sheet frame for the Cove v3 Income add & edit sheets
/// (`V3.3c`; Figma `486:12310`, `486:12412`, `486:12515`, `486:13195`):
/// - [V3Sheet] (`24dp` top squircle via `CoveShape`, `36×4dp` drag handle,
///   drag-down to dismiss, keyboard-aware inset).
/// - Top bar with the `48×48dp` isometric [V3PrimaryIconKey.income] icon on the
///   left and an optional [topTrailing] widget (`Every month / One-time`
///   segmented switch or `<OWNER> · <DATE>` caps label) on the right.
/// - Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) confirmation whenever
///   dismissing via drag-down, grabber, scrim, or system Back with
///   [hasUnsavedInput] `== true`.
class V3IncomeSheetShell extends StatefulWidget {
  static const ValueKey<String> shellKey =
      ValueKey<String>('v3_income_sheet_shell');

  final Widget? topTrailing;
  final bool hasUnsavedInput;
  final VoidCallback onCloseConfirmed;
  final Widget child;

  const V3IncomeSheetShell({
    super.key,
    this.topTrailing,
    required this.hasUnsavedInput,
    required this.onCloseConfirmed,
    required this.child,
  });

  @override
  State<V3IncomeSheetShell> createState() => V3IncomeSheetShellState();
}

class V3IncomeSheetShellState extends State<V3IncomeSheetShell> {
  bool _promptOpen = false;

  /// Requests closing the sheet, asking `"Discard this?"` when
  /// [V3IncomeSheetShell.hasUnsavedInput] is `true`.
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
      icon: V3PrimaryIconKey.income,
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
      key: V3IncomeSheetShell.shellKey,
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

/// Top-right `"Every month / One-time"` segmented control on `New income`
/// (`V3.3c` item 1; Figma `486:12319`, `486:12421`).
class V3IncomeKindSwitch extends StatelessWidget {
  static const ValueKey<String> switchKey =
      ValueKey<String>('v3_income_kind_switch');
  static const ValueKey<String> everyMonthKey =
      ValueKey<String>('v3_income_kind_monthly');
  static const ValueKey<String> oneTimeKey =
      ValueKey<String>('v3_income_kind_one_time');

  final IncomeKind selected;
  final ValueChanged<IncomeKind> onChanged;

  const V3IncomeKindSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  Widget _buildSegment(
    BuildContext context, {
    required Key key,
    required String label,
    required IncomeKind kind,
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
    final viewportWidth = MediaQuery.sizeOf(context).width;
    // V3.10c: 393 wide at 2x overflowed by 3.6 px, so stack below 400.
    final stackSegments = textScale > 1.65 && viewportWidth < 400.0;
    const verticalHitOverhang =
        (V3Size.minTapTarget - V3Size.chipHeight) / 2.0;

    final everyMonthSeg = _buildSegment(
      context,
      key: everyMonthKey,
      label: 'Every month',
      kind: IncomeKind.monthly,
    );
    final oneTimeSeg = _buildSegment(
      context,
      key: oneTimeKey,
      label: 'One-time',
      kind: IncomeKind.oneTime,
    );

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
              everyMonthSeg,
              const SizedBox(height: V3Space.xxs),
              oneTimeSeg,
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
              everyMonthSeg,
              const SizedBox(width: V3Space.xxs),
              oneTimeSeg,
            ],
          ),
        ),
      ],
    );
  }
}

double _measureIncomeCapsReserveTop(
  BuildContext context,
  String capsLabel,
) {
  final style =
      V3Text.widgetCaps.copyWith(color: V3Colors.graphite).resolveBold(context);
  final tp = TextPainter(
    text: TextSpan(text: capsLabel, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final h = tp.height;
  tp.dispose();
  return h + V3Space.navPadding;
}

/// Underline text input field (`NAME`, `FROM`) with uppercase [capsLabel],
/// `22dp` Medium `Urbanist` text, trailing `18dp` pencil icon (`V3IconKey.edit`),
/// and `1dp` [V3Colors.ink] bottom rule (`486:12330`, `486:12354`).
class V3IncomeUnderlineTextField extends StatelessWidget {
  final Key? fieldKey;
  final Key? rowKey;
  final String capsLabel;
  final String semanticLabel;
  final String hintText;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onChanged;

  const V3IncomeUnderlineTextField({
    super.key,
    this.fieldKey,
    this.rowKey,
    required this.capsLabel,
    required this.semanticLabel,
    required this.hintText,
    required this.controller,
    required this.focusNode,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final capsReserveTop = _measureIncomeCapsReserveTop(context, capsLabel);
    final inputStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.ink,
        )
        .resolveBold(context);
    final hintStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.midText,
        )
        .resolveBold(context);

    return GestureDetector(
      key: rowKey,
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: focusNode.requestFocus,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: V3Colors.ink,
                width: V3Size.hairline,
              ),
            ),
          ),
          child: Stack(
            alignment: Alignment.topLeft,
            children: [
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Text(
                    capsLabel,
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Semantics(
                      label: semanticLabel,
                      child: TextField(
                        key: fieldKey,
                        controller: controller,
                        focusNode: focusNode,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        maxLines: textScale > 1.0 ? null : 1,
                        style: inputStyle,
                        cursorColor: V3Colors.burnt,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.only(
                            top: capsReserveTop,
                            bottom: V3Space.sheetTopPadding,
                          ),
                          hintText: hintText,
                          hintStyle: hintStyle,
                        ),
                        onChanged: onChanged,
                      ),
                    ),
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Padding(
                    padding: EdgeInsets.only(
                      top: capsReserveTop,
                      bottom: V3Space.sheetTopPadding,
                    ),
                    child: V3Icons.of(
                      V3IconKey.edit,
                      size: V3Size.addHeaderChevron,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Underline rupee amount field (`EVERY MONTH` / `AMOUNT`) with live Indian
/// grouping, `₹` prefix in `SpaceMonoCove`, trailing `18dp` pencil icon, and
/// `1dp` [V3Colors.ink] bottom rule (`486:12361`, `486:12463`, `486:12566`,
/// `486:13211`).
class V3IncomeAmountField extends StatelessWidget {
  final Key? fieldKey;
  final Key? rowKey;
  final String capsLabel;
  final String semanticLabel;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool largeFigure;
  final ValueChanged<String>? onChanged;

  const V3IncomeAmountField({
    super.key,
    this.fieldKey,
    this.rowKey,
    required this.capsLabel,
    required this.semanticLabel,
    required this.controller,
    required this.focusNode,
    this.largeFigure = true,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final capsReserveTop = _measureIncomeCapsReserveTop(context, capsLabel);
    final digitStyle = (largeFigure ? V3Text.monoWidget : V3Text.monoAmount)
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    final hintStyle = (largeFigure ? V3Text.monoWidget : V3Text.monoAmount)
        .copyWith(color: V3Colors.midText)
        .resolveBold(context);
    final rupeeStyle = V3Text.monoAmount
        .copyWith(
          color: controller.text.isEmpty && !focusNode.hasFocus
              ? V3Colors.midText
              : V3Colors.ink,
        )
        .resolveBold(context);

    return GestureDetector(
      key: rowKey,
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: focusNode.requestFocus,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: V3Colors.ink,
                width: V3Size.hairline,
              ),
            ),
          ),
          child: Stack(
            alignment: Alignment.topLeft,
            children: [
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Text(
                    capsLabel,
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        ExcludeSemantics(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: capsReserveTop,
                              bottom: V3Space.sheetTopPadding,
                            ),
                            child: Text(
                              '₹',
                              style: rupeeStyle,
                            ),
                          ),
                        ),
                        if (largeFigure) const SizedBox(width: V3Space.xxs),
                        Expanded(
                          child: Semantics(
                            label: semanticLabel,
                            child: TextField(
                              key: fieldKey,
                              controller: controller,
                              focusNode: focusNode,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                                signed: false,
                              ),
                              textInputAction: TextInputAction.done,
                              inputFormatters: const <TextInputFormatter>[
                                V3IndianAmountInputFormatter(),
                              ],
                              style: digitStyle,
                              cursorColor: V3Colors.burnt,
                              decoration: InputDecoration(
                                isCollapsed: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.only(
                                  top: capsReserveTop,
                                  bottom: V3Space.sheetTopPadding,
                                ),
                                hintText: '0',
                                hintStyle: hintStyle,
                              ),
                              onChanged: onChanged,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Padding(
                    padding: EdgeInsets.only(
                      top: capsReserveTop,
                      bottom: V3Space.sheetTopPadding,
                    ),
                    child: V3Icons.of(
                      V3IconKey.edit,
                      size: V3Size.addHeaderChevron,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints a `1dp` dashed squircle border (`V3Radius.chip`) in [V3Colors.midMark]
/// (`>= 3:1` WCAG 1.4.11 non-text contrast) for the `"+ New"` category chip
/// (`486:12351`, `02-design/components.md` line 15).
class _DashedChipBorderPainter extends CustomPainter {
  final Color color;

  const _DashedChipBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.hairline;
    const inset = strokeW / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - strokeW),
      math.max(0.0, size.height - strokeW),
    );
    final outline = smoothCornerPath(
      rect,
      radius: V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashLength = V3Space.xs;
    const gapLength = V3Space.xs;

    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedChipBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Income `CATEGORY` chip group (`Salary`, `Freelance`, `Rent received`,
/// `Bonus`, `Interest`, `Gift`, plus custom categories and `"+ New"` which adds
/// a custom category in place; `V3.3c` item 1, Figma `486:12336`).
class V3IncomeCategoryChips extends StatefulWidget {
  static const ValueKey<String> addNewChipKey =
      ValueKey<String>('v3_income_category_add_new_chip');
  static const ValueKey<String> customInputKey =
      ValueKey<String>('v3_income_category_custom_input');
  static const ValueKey<String> customConfirmKey =
      ValueKey<String>('v3_income_category_custom_confirm');

  static ValueKey<String> chipKey(String label) =>
      ValueKey<String>('v3_income_category_chip_$label');

  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String> onSelectCategory;
  final ValueChanged<String> onAddCustomCategory;
  final ValueChanged<String>? onCustomDraftChanged;

  const V3IncomeCategoryChips({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onSelectCategory,
    required this.onAddCustomCategory,
    this.onCustomDraftChanged,
  });

  @override
  State<V3IncomeCategoryChips> createState() => _V3IncomeCategoryChipsState();
}

class _V3IncomeCategoryChipsState extends State<V3IncomeCategoryChips> {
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
          key: V3IncomeCategoryChips.addNewChipKey,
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
                painter: const _DashedChipBorderPainter(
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
                        key: V3IncomeCategoryChips.customInputKey,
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
                      key: V3IncomeCategoryChips.customConfirmKey,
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
                key: V3IncomeCategoryChips.chipKey(cat),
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

/// Standard interactive sheet row (`Comes in on`, `Came in on`, `Whose`,
/// `Starts`, `New amount from`, `<Partner> sees`, `Note`) matching Figma's
/// `drow` (`486:12367`, `486:12388`, `486:12392`, `486:12396`, `486:12405`)
/// with responsive stacking via [CoveReflowRow].
class V3IncomeActionRow extends StatelessWidget {
  final Key? rowKey;
  final String label;
  final String valueText;
  final bool isPlaceholder;
  final bool monoOnlyValue;
  final bool showTopBorder;
  final bool expanded;
  final VoidCallback onTap;

  const V3IncomeActionRow({
    super.key,
    this.rowKey,
    required this.label,
    required this.valueText,
    this.isPlaceholder = false,
    this.monoOnlyValue = false,
    this.showTopBorder = false,
    this.expanded = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final allowStack = textScale > 1.0 || viewportWidth < 360.0;
    final labelStyle = V3Text.rowTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.ink,
        )
        .resolveBold(context);
    final valueColor = isPlaceholder ? V3Colors.midText : V3Colors.graphite;
    final proseValueStyle = V3Text.rowTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          color: valueColor,
        )
        .resolveBold(context);
    final monoValueStyle = V3Text.monoAmount
        .copyWith(color: valueColor)
        .resolveBold(context);

    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    final Widget valueWidget = monoOnlyValue
        ? Text(valueText, style: monoValueStyle)
        : V3InlineMonoText(
            text: valueText,
            proseStyle: proseValueStyle,
            monoStyle: monoValueStyle,
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: showTopBorder
            ? const Border(
                top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              )
            : null,
      ),
      child: Semantics(
        container: true,
        button: true,
        label: '$label, $valueText',
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: rowKey,
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
                child: CoveReflowRow(
                  allowStack: allowStack,
                  maxInlineTrailingFraction: 0.62,
                  minInlineBodyWidth: 104.0,
                  trailingGap: V3Space.sm,
                  stackGap: V3Space.xxs,
                  body: Text(label, style: labelStyle),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: valueWidget),
                      const SizedBox(width: V3Space.xs),
                      V3Icons.of(
                        expanded
                            ? V3IconKey.chevronDown
                            : V3IconKey.chevronRight,
                        size: V3Size.addHeaderChevron,
                        color: isPlaceholder
                            ? V3Colors.midMark
                            : V3Colors.graphite,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Centred burnt text button (`"Stop this salary"`, `"Delete this income"`,
/// Figma `486:12618` & `486:13236`) backed by a `48dp` ([V3Size.minTapTarget])
/// hit target.
class V3IncomeDangerTextButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final VoidCallback? onPressed;

  const V3IncomeDangerTextButton({
    super.key,
    this.buttonKey,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final shape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            customBorder: shape,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: V3Space.md),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: V3Text.rowTitle
                        .copyWith(color: V3Colors.burnt)
                        .resolveBold(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quick `"Discard this?"`-style confirmation sheet for `"Stop this salary"`
/// (`V3.3c` item 3 & Rule 6, `design-decisions-log.md:408`).
class V3StopSalaryConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_stop_salary_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_stop_salary_confirm_stop');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_stop_salary_confirm_keep');

  final VoidCallback onConfirmStop;
  final VoidCallback onKeep;

  const V3StopSalaryConfirmSheet({
    super.key,
    required this.onConfirmStop,
    required this.onKeep,
  });

  /// Shows `"Stop this salary?"` and resolves to `true` when confirmed.
  static Future<bool> show(BuildContext context) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep salary',
      builder: (dialogContext) => V3StopSalaryConfirmSheet(
        onConfirmStop: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final stopBtn = V3Button.primary(
      key: confirmButtonKey,
      label: 'Stop salary',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onConfirmStop,
    );
    final keepBtn = V3Button.secondary(
      key: keepButtonKey,
      label: 'Keep it',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onKeep,
    );

    return V3Sheet(
      key: sheetKey,
      title: 'Stop this salary?',
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Past months keep their income.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final stack =
                  textScale > 1.35 || constraints.maxWidth < 260.0;
              if (stack) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    stopBtn,
                    const SizedBox(height: V3Space.gridGap),
                    keepBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: stopBtn),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(child: keepBtn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// NO-FRAME: rule-6 confirm sheets for a monthly income (`V3.11c`, PROPOSED
/// wording for Ancy): `"Delete this salary?"` (Delete / Cancel) and
/// `"Change the start date?"` (Change it / Keep it). Same layout as
/// [V3StopSalaryConfirmSheet]: title, one graphite line, the burnt action
/// and the white keep button side by side (Figma `486:14128` pattern).
class V3IncomeConfirmSheet extends StatelessWidget {
  static const ValueKey<String> deleteSheetKey =
      ValueKey<String>('v3_delete_income_confirm_sheet');
  static const ValueKey<String> startSheetKey =
      ValueKey<String>('v3_income_start_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_income_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_income_confirm_keep');

  final String title;
  final String body;
  final String confirmLabel;
  final String keepLabel;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;

  const V3IncomeConfirmSheet({
    super.key,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.keepLabel,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required Key sheetKey,
    required String title,
    required String body,
    required String confirmLabel,
    required String keepLabel,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: keepLabel,
      builder: (dialogContext) => V3IncomeConfirmSheet(
        key: sheetKey,
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        keepLabel: keepLabel,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final confirmBtn = V3Button.primary(
      key: confirmButtonKey,
      label: confirmLabel,
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onConfirm,
    );
    final keepBtn = V3Button.secondary(
      key: keepButtonKey,
      label: keepLabel,
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onKeep,
    );
    return V3Sheet(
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
          const SizedBox(height: V3Space.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final stack = textScale > 1.35 || constraints.maxWidth < 260.0;
              if (stack) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    confirmBtn,
                    const SizedBox(height: V3Space.gridGap),
                    keepBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: confirmBtn),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(child: keepBtn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Day-of-month (`1..31`) picker bottom sheet opened from `"Comes in on"`
/// (`V3.3c` item 1; prototype `money.js:322-329` `SHEETS.dueDay`).
class V3IncomeDayOfMonthPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_income_day_picker_sheet');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_income_day_picker_done');

  static ValueKey<String> dayKey(int day) =>
      ValueKey<String>('v3_income_day_picker_$day');

  final int initialDay;
  final DateTime today;
  final ValueChanged<int> onDone;
  final VoidCallback onCancel;

  const V3IncomeDayOfMonthPickerSheet({
    super.key,
    required this.initialDay,
    required this.today,
    required this.onDone,
    required this.onCancel,
  });

  static Future<int?> show({
    required BuildContext context,
    required int initialDay,
    required DateTime today,
  }) {
    return V3Sheet.show<int>(
      context: context,
      barrierLabel: 'Dismiss day picker',
      builder: (dialogContext) => V3IncomeDayOfMonthPickerSheet(
        initialDay: initialDay.clamp(1, 31),
        today: today,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3IncomeDayOfMonthPickerSheet> createState() =>
      _V3IncomeDayOfMonthPickerSheetState();
}

class _V3IncomeDayOfMonthPickerSheetState
    extends State<V3IncomeDayOfMonthPickerSheet> {
  late int _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.initialDay.clamp(1, 31);
  }

  Widget _buildDayCell(BuildContext context, int day) {
    final isSelected = _selectedDay == day;
    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: formatIncomeComesInOnLabel(day),
      onTap: () => setState(() => _selectedDay = day),
      excludeSemantics: true,
      child: Material(
        color: isSelected ? V3Colors.ink : V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3IncomeDayOfMonthPickerSheet.dayKey(day),
          customBorder: shape,
          onTap: () => setState(() => _selectedDay = day),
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

  Widget _buildInkDoneButton(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      label: 'Done',
      onTap: () => widget.onDone(_selectedDay),
      excludeSemantics: true,
      child: Material(
        color: V3Colors.ink,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3IncomeDayOfMonthPickerSheet.doneButtonKey,
          customBorder: shape,
          onTap: () => widget.onDone(_selectedDay),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: V3Size.buttonHeight,
            ),
            child: Center(
              child: Text(
                'Done',
                style: V3Text.rowTitle
                    .copyWith(color: V3Colors.paper)
                    .resolveBold(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final caption = formatDayOfMonthPickerCaption(
      dayOfMonth: _selectedDay,
      today: widget.today,
    );

    return V3Sheet(
      key: V3IncomeDayOfMonthPickerSheet.sheetKey,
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
              for (var start = 1; start <= 31; start += cols) {
                if (rows.isNotEmpty) {
                  rows.add(const SizedBox(height: V3Space.calendarGap));
                }
                rows.add(
                  Row(
                    children: [
                      for (var col = 0; col < cols; col++) ...[
                        if (col > 0)
                          const SizedBox(width: V3Space.calendarGap),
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
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
          const SizedBox(height: V3Space.cardPadding),
          V3InlineMonoText(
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
          _buildInkDoneButton(context),
        ],
      ),
    );
  }
}

/// Quick shortcut chip specification for [V3IncomeDatePickerSheet].
@immutable
class V3IncomeDateShortcut {
  final String label;
  final DateTime date;

  const V3IncomeDateShortcut({
    required this.label,
    required this.date,
  });
}

/// Calendar date picker bottom sheet for `"Came in on"`, `"Starts"`, and
/// `"New amount from"` (`V3.3c` items 1, 3, 4).
///
/// Unlike spend dates, income dates allow both past and future dates (for
/// example, `"Starts: Sun 1 Nov"` or expected future one-time money), while
/// respecting an optional [earliestAllowedDate] on `"New amount from"`.
class V3IncomeDatePickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_income_date_picker_sheet');
  static const ValueKey<String> prevMonthKey =
      ValueKey<String>('v3_income_date_picker_prev_month');
  static const ValueKey<String> nextMonthKey =
      ValueKey<String>('v3_income_date_picker_next_month');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_income_date_picker_done');

  static ValueKey<String> dayCellKey(DateTime day) {
    final d = incomeCalendarDateUtc(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return ValueKey<String>('v3_income_cal_day_${d.year}_${mm}_$dd');
  }

  static ValueKey<String> shortcutKey(String label) =>
      ValueKey<String>('v3_income_cal_shortcut_$label');

  final String title;
  final DateTime initialDate;
  final DateTime today;
  final DateTime? earliestAllowedDate;
  final List<V3IncomeDateShortcut> shortcuts;
  final ValueChanged<DateTime> onDone;
  final VoidCallback onCancel;

  const V3IncomeDatePickerSheet({
    super.key,
    required this.title,
    required this.initialDate,
    required this.today,
    this.earliestAllowedDate,
    this.shortcuts = const <V3IncomeDateShortcut>[],
    required this.onDone,
    required this.onCancel,
  });

  static Future<DateTime?> show({
    required BuildContext context,
    required String title,
    required DateTime initialDate,
    required DateTime today,
    DateTime? earliestAllowedDate,
    List<V3IncomeDateShortcut> shortcuts = const <V3IncomeDateShortcut>[],
  }) {
    return V3Sheet.show<DateTime>(
      context: context,
      barrierLabel: 'Dismiss date picker',
      builder: (dialogContext) => V3IncomeDatePickerSheet(
        title: title,
        initialDate: initialDate,
        today: today,
        earliestAllowedDate: earliestAllowedDate,
        shortcuts: shortcuts,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3IncomeDatePickerSheet> createState() =>
      _V3IncomeDatePickerSheetState();
}

class _V3IncomeDatePickerSheetState extends State<V3IncomeDatePickerSheet> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;

  DateTime get _today => incomeCalendarDateUtc(widget.today);
  DateTime? get _minAllowed => widget.earliestAllowedDate == null
      ? null
      : incomeCalendarDateUtc(widget.earliestAllowedDate!);

  @override
  void initState() {
    super.initState();
    var init = incomeCalendarDateUtc(widget.initialDate);
    if (_minAllowed != null && init.isBefore(_minAllowed!)) {
      init = _minAllowed!;
    }
    _selectedDate = init;
    _visibleMonth = DateTime.utc(init.year, init.month, 1);
  }

  bool _isAllowed(DateTime day) {
    final clean = incomeCalendarDateUtc(day);
    return _minAllowed == null || !clean.isBefore(_minAllowed!);
  }

  void _selectDate(DateTime day) {
    final clean = incomeCalendarDateUtc(day);
    if (!_isAllowed(clean)) return;
    setState(() {
      _selectedDate = clean;
      _visibleMonth = DateTime.utc(clean.year, clean.month, 1);
    });
  }

  Widget _buildMonthNavButton({
    required Key key,
    required String label,
    required V3IconKey icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            customBorder: shape,
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: V3Size.minTapTarget,
              height: V3Size.minTapTarget,
              child: Center(
                child: V3Icons.of(
                  icon,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayCell(BuildContext context, DateTime day) {
    final clean = incomeCalendarDateUtc(day);
    final allowed = _isAllowed(clean);
    final isSelected = clean == _selectedDate;
    final isToday = clean == _today;

    final side = isSelected
        ? BorderSide.none
        : (isToday
            ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
            : BorderSide.none);
    final shape = CoveShape.border(
      V3Radius.calendarCell,
      side: side,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: allowed,
      selected: isSelected,
      label: formatIncomeShortWeekdayDate(
        clean,
        referenceYear: _today.year,
      ),
      onTap: allowed ? () => _selectDate(clean) : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: allowed ? 1.0 : 0.35,
        child: Material(
          color: isSelected ? V3Colors.ink : V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: V3IncomeDatePickerSheet.dayCellKey(clean),
            customBorder: shape,
            onTap: allowed ? () => _selectDate(clean) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                child: Text(
                  '${clean.day}',
                  style: V3Text.monoRow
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
    final dim = daysInIncomeCalendarMonth(
      _visibleMonth.year,
      _visibleMonth.month,
    );
    final leadingBlanks = _visibleMonth.weekday - 1; // Monday = 0

    final prevMonthEnd = DateTime.utc(
      _visibleMonth.year,
      _visibleMonth.month,
      0,
    );
    final canGoPrev =
        _minAllowed == null || !prevMonthEnd.isBefore(_minAllowed!);
    final monthHeader =
        '${fullSpendMonthName(_visibleMonth.month)} ${_visibleMonth.year}';

    final doneShape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );

    return V3Sheet(
      key: V3IncomeDatePickerSheet.sheetKey,
      title: widget.title,
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.shortcuts.isNotEmpty) ...[
            Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                for (final sc in widget.shortcuts)
                  if (_isAllowed(sc.date))
                    V3Chip(
                      key: V3IncomeDatePickerSheet.shortcutKey(sc.label),
                      label: sc.label,
                      selected:
                          incomeCalendarDateUtc(sc.date) == _selectedDate,
                      onSelected: (_) => _selectDate(sc.date),
                    ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
          ],
          Row(
            children: [
              Expanded(
                child: V3InlineMonoText(
                  text: monthHeader,
                  proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.cardTitle.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: V3Colors.ink,
                  ),
                ),
              ),
              _buildMonthNavButton(
                key: V3IncomeDatePickerSheet.prevMonthKey,
                label: 'Previous month',
                icon: V3IconKey.chevronLeft,
                enabled: canGoPrev,
                onTap: () => setState(() {
                  _visibleMonth = DateTime.utc(
                    _visibleMonth.year,
                    _visibleMonth.month - 1,
                    1,
                  );
                }),
              ),
              _buildMonthNavButton(
                key: V3IncomeDatePickerSheet.nextMonthKey,
                label: 'Next month',
                icon: V3IconKey.chevronRight,
                enabled: true,
                onTap: () => setState(() {
                  _visibleMonth = DateTime.utc(
                    _visibleMonth.year,
                    _visibleMonth.month + 1,
                    1,
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: V3Space.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              const minSevenColWidth =
                  7 * V3Size.minTapTarget + 6 * V3Space.calendarGap;
              final useCompactGrid =
                  constraints.maxWidth < minSevenColWidth || textScale > 1.35;
              final cols = useCompactGrid ? 4 : 7;
              final effLeading = useCompactGrid ? 0 : leadingBlanks;
              final effSlots = ((effLeading + dim + cols - 1) ~/ cols) * cols;

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!useCompactGrid) ...[
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (var i = 0; i < 7; i++) ...[
                            if (i > 0)
                              const SizedBox(width: V3Space.calendarGap),
                            Expanded(
                              child: Center(
                                child: Text(
                                  _kWeekdayInitials[i],
                                  style: V3Text.monoCaps.copyWith(
                                    letterSpacing: 0.0,
                                    color: V3Colors.graphite,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: V3Space.navPadding),
                  ],
                  for (var rowStart = 0;
                      rowStart < effSlots;
                      rowStart += cols) ...[
                    if (rowStart > 0)
                      const SizedBox(height: V3Space.calendarGap),
                    Row(
                      children: [
                        for (var col = 0; col < cols; col++) ...[
                          if (col > 0)
                            const SizedBox(width: V3Space.calendarGap),
                          Expanded(
                            child: () {
                              final dayNum = rowStart + col - effLeading + 1;
                              if (dayNum < 1 || dayNum > dim) {
                                return const SizedBox(
                                  height: V3Size.minTapTarget,
                                );
                              }
                              return _buildDayCell(
                                context,
                                DateTime.utc(
                                  _visibleMonth.year,
                                  _visibleMonth.month,
                                  dayNum,
                                ),
                              );
                            }(),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: V3Space.pageMargin),
          Semantics(
            container: true,
            button: true,
            label: 'Done',
            onTap: () => widget.onDone(_selectedDate),
            excludeSemantics: true,
            child: Material(
              color: V3Colors.ink,
              shape: doneShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: V3IncomeDatePickerSheet.doneButtonKey,
                customBorder: doneShape,
                onTap: () => widget.onDone(_selectedDate),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: double.infinity,
                    minHeight: V3Size.buttonHeight,
                  ),
                  child: Center(
                    child: Text(
                      'Done',
                      style: V3Text.rowTitle
                          .copyWith(color: V3Colors.paper)
                          .resolveBold(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Optional `Note` bottom sheet opened from `"Note: Add"` on the income sheets
/// (`V3.3c` items 1 & 3; matches `V3SpendNoteSheet` `486:15713`).
class V3IncomeNoteSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_income_note_sheet');
  static const ValueKey<String> textFieldKey =
      ValueKey<String>('v3_income_note_input');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_income_note_done');

  final String initialNote;
  final ValueChanged<String> onSubmit;
  final bool autofocus;

  const V3IncomeNoteSheet({
    super.key,
    required this.initialNote,
    required this.onSubmit,
    this.autofocus = true,
  });

  static Future<String?> show({
    required BuildContext context,
    required String initialNote,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Save note',
      builder: (dialogContext) => V3IncomeNoteSheet(
        initialNote: initialNote,
        onSubmit: (value) => Navigator.of(dialogContext).pop(value),
      ),
    );
  }

  @override
  State<V3IncomeNoteSheet> createState() => _V3IncomeNoteSheetState();
}

class _V3IncomeNoteSheetState extends State<V3IncomeNoteSheet> {
  late final TextEditingController _controller;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    if (_submitted) return;
    _submitted = true;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onSubmit(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final inputStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.ink,
        )
        .resolveBold(context);
    final hintStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.midText,
        )
        .resolveBold(context);
    final doneShape = CoveShape.border(
      V3Radius.button,
      smoothing: V3Radius.smoothing,
    );

    return V3Sheet(
      key: V3IncomeNoteSheet.sheetKey,
      title: 'Add a note',
      onDismiss: _commit,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: V3Colors.ink,
                  width: V3Size.iconStroke,
                ),
              ),
            ),
            child: Stack(
              alignment: Alignment.topLeft,
              children: [
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: Text(
                      'NOTE',
                      style:
                          V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                    ),
                  ),
                ),
                Semantics(
                  label: 'Note',
                  child: TextField(
                    key: V3IncomeNoteSheet.textFieldKey,
                    controller: _controller,
                    autofocus: widget.autofocus,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    maxLines: textScale > 1.0 ? null : 1,
                    cursorColor: V3Colors.burnt,
                    cursorWidth: V3Size.iconStroke,
                    style: inputStyle,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.only(
                        top: _measureIncomeCapsReserveTop(context, 'NOTE'),
                        bottom: V3Space.sheetTopPadding,
                      ),
                      hintText: 'What to remember',
                      hintStyle: hintStyle,
                    ),
                    onSubmitted: (_) => _commit(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          Semantics(
            container: true,
            button: true,
            label: 'Done',
            onTap: _commit,
            excludeSemantics: true,
            child: Material(
              color: V3Colors.ink,
              shape: doneShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: V3IncomeNoteSheet.doneButtonKey,
                customBorder: doneShape,
                onTap: _commit,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: double.infinity,
                    minHeight: V3Size.buttonHeight,
                  ),
                  child: Center(
                    child: Text(
                      'Done',
                      style: V3Text.rowTitle
                          .copyWith(color: V3Colors.paper)
                          .resolveBold(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
