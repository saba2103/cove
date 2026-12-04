import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_maths.dart';
import 'account_sheet_helpers.dart';

/// Shows a `3.2 s` ([V3Motion.toast]) Undo/info toast on the nearest
/// [V3ToastHost] (falling back to [CoveToastHost] when hosted outside `V3Shell`).
void showV3AccountToast({
  required BuildContext? context,
  V3ToastHostState? toastHost,
  required String message,
  VoidCallback? onUndo,
  VoidCallback? onMessageTap,
}) {
  final entry = CoveToastEntry(
    message: message,
    undoLabel: 'Undo',
    onUndo: onUndo,
    onMessageTap: onMessageTap,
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

/// Shared bottom-sheet frame for the Cove v3 Add & Edit Account/Card sheets
/// (`V3.5b` item 2, built from the `V3.2c` / `V3.4d` / `V3.4h` sheet pattern):
/// - [V3Sheet] (`24dp` top squircle via `CoveShape`, `36×4dp` drag handle,
///   drag-down to dismiss, keyboard-aware bottom inset).
/// - Top bar with a `40×40dp` white `r12` icon plate ([V3IconKey.bank] or
///   [V3IconKey.card] per Phase 5 Decision 6; these sheets have no frame, so
///   no illustration) on the left, and an optional [topTrailing] (`"Bank account / Card"` switch on
///   Add, or `"BANK ACCOUNT"` / `"CARD"` caps on Edit) on the right.
/// - Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) confirmation whenever
///   dismissing via drag-down, grabber, scrim, or system Back with
///   [hasUnsavedInput] `== true`.
class V3AccountSheetShell extends StatefulWidget {
  static const ValueKey<String> shellKey =
      ValueKey<String>('v3_account_sheet_shell');
  static const ValueKey<String> iconPlateKey =
      ValueKey<String>('v3_account_sheet_icon_plate');

  final AccountKind kind;
  final Widget? topTrailing;
  final bool hasUnsavedInput;
  final VoidCallback onCloseConfirmed;
  final Widget child;

  const V3AccountSheetShell({
    super.key,
    required this.kind,
    this.topTrailing,
    required this.hasUnsavedInput,
    required this.onCloseConfirmed,
    required this.child,
  });

  @override
  State<V3AccountSheetShell> createState() => V3AccountSheetShellState();
}

class V3AccountSheetShellState extends State<V3AccountSheetShell> {
  bool _promptOpen = false;

  /// Requests closing the sheet, prompting `"Discard this?"` when
  /// [V3AccountSheetShell.hasUnsavedInput] is `true`.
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
    final iconKey = widget.kind == AccountKind.card
        ? V3IconKey.card
        : V3IconKey.bank;
    final iconPlate = DecoratedBox(
      key: V3AccountSheetShell.iconPlateKey,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: SizedBox(
        width: V3Size.iconPlate,
        height: V3Size.iconPlate,
        child: Center(
          child: V3Icons.of(
            iconKey,
            size: V3Size.navIcon,
            color: V3Colors.ink,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );

    if (widget.topTrailing == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: iconPlate,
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
        child: iconPlate,
      ),
      trailing: widget.topTrailing!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = V3Sheet(
      key: V3AccountSheetShell.shellKey,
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

/// Top-right `"Bank account / Card"` segmented switch on the Add account sheet
/// (`V3.5b` item 2, styled identically to `V3BillKindSwitch` and
/// `V3IncomeKindSwitch`).
class V3AccountKindSwitch extends StatelessWidget {
  static const ValueKey<String> switchKey =
      ValueKey<String>('v3_account_kind_switch');
  static const ValueKey<String> bankSegmentKey =
      ValueKey<String>('v3_account_kind_bank');
  static const ValueKey<String> cardSegmentKey =
      ValueKey<String>('v3_account_kind_card');

  final AccountKind selected;
  final ValueChanged<AccountKind> onChanged;

  const V3AccountKindSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  Widget _buildSegment(
    BuildContext context, {
    required Key key,
    required String label,
    required AccountKind kind,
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

    final bankSeg = _buildSegment(
      context,
      key: bankSegmentKey,
      label: 'Bank account',
      kind: AccountKind.bank,
    );
    final cardSeg = _buildSegment(
      context,
      key: cardSegmentKey,
      label: 'Card',
      kind: AccountKind.card,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final stackSegments = textScale > 1.35 && availWidth < 460.0;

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
                  bankSeg,
                  const SizedBox(height: V3Space.xxs),
                  cardSeg,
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
                  bankSeg,
                  const SizedBox(width: V3Space.xxs),
                  cardSeg,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

double _measureAccountCapsReserveTop(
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

/// Underline `"LAST 4 DIGITS"` input field (`V3.5b` item 2):
/// - Renders `··` mask prefix + `SpaceMonoCove` `26dp` (`V3Text.monoCard`)
///   tabular figures.
/// - Deliberately **never** truncates with a `LengthLimitingTextInputFormatter`
///   so pasting or typing >4 digits is explicitly rejected with an explanation
///   rather than silently taking the first 4 digits of a full card/account number.
class V3AccountLast4Field extends StatelessWidget {
  final Key? fieldKey;
  final Key? rowKey;
  final String capsLabel;
  final String semanticLabel;
  final String hintText;
  final bool hasError;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onChanged;

  const V3AccountLast4Field({
    super.key,
    this.fieldKey,
    this.rowKey,
    this.capsLabel = 'LAST 4 DIGITS',
    this.semanticLabel = 'Last 4 digits',
    required this.hintText,
    this.hasError = false,
    required this.controller,
    required this.focusNode,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final capsReserveTop = _measureAccountCapsReserveTop(context, capsLabel);
    final digitStyle = V3Text.monoCard
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    final hintStyle = V3Text.monoCard
        .copyWith(color: V3Colors.midText)
        .resolveBold(context);
    final maskStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: controller.text.isEmpty && !focusNode.hasFocus
              ? V3Colors.midText
              : V3Colors.graphite,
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
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: hasError ? V3Colors.burnt : V3Colors.ink,
                width: hasError ? V3Size.iconStroke : V3Size.hairline,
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
                    style:
                        V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ExcludeSemantics(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: capsReserveTop,
                        bottom: V3Space.sheetTopPadding,
                      ),
                      child: Text('··', style: maskStyle),
                    ),
                  ),
                  const SizedBox(width: V3Space.xs),
                  Expanded(
                    child: Semantics(
                      label: semanticLabel,
                      child: TextField(
                        key: fieldKey,
                        controller: controller,
                        focusNode: focusNode,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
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

/// Selection returned by [V3AccountDayPickerSheet]:
/// - [cleared] `== true`: user tapped `"Clear"` on an optional day picker
///   (`Payment due day` -> `null`).
/// - [day]: `1..31`, or `0` ([kCardStatementLastDay]) when `"Last day"` was
///   chosen.
@immutable
class V3AccountDayPickerResult {
  final int? day;
  final bool cleared;

  const V3AccountDayPickerResult.selected(int this.day) : cleared = false;
  const V3AccountDayPickerResult.cleared()
      : day = null,
        cleared = true;
}

/// Day-of-month picker sheet reusing the `V3.4h` `Due on` picker pattern
/// (`486:21617`) for:
/// - Card `"Statement day"` (`1..31` + `"Last day"`)
/// - Card optional `"Payment due day"` (`1..31` + `"Last day"` + `"Clear"`)
/// - Bank `"Top up reminder"` (`1..31`)
class V3AccountDayPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_account_day_picker_sheet');
  static const ValueKey<String> lastDayButtonKey =
      ValueKey<String>('v3_account_day_picker_last_day');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_account_day_picker_clear');
  static const ValueKey<String> captionKey =
      ValueKey<String>('v3_account_day_picker_caption');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_account_day_picker_done');

  static ValueKey<String> dayKey(int day) =>
      ValueKey<String>('v3_account_day_picker_day_$day');

  final String title;
  final int initialDay;
  final bool allowLastDay;
  final bool allowClear;
  final String Function(int selectedDay) captionBuilder;
  final ValueChanged<V3AccountDayPickerResult> onDone;
  final VoidCallback onCancel;

  const V3AccountDayPickerSheet({
    super.key,
    required this.title,
    required this.initialDay,
    this.allowLastDay = true,
    this.allowClear = false,
    required this.captionBuilder,
    required this.onDone,
    required this.onCancel,
  });

  static Future<V3AccountDayPickerResult?> show({
    required BuildContext context,
    required String title,
    required int initialDay,
    bool allowLastDay = true,
    bool allowClear = false,
    required String Function(int selectedDay) captionBuilder,
  }) {
    return V3Sheet.show<V3AccountDayPickerResult>(
      context: context,
      barrierLabel: 'Dismiss $title picker',
      builder: (dialogContext) => V3AccountDayPickerSheet(
        title: title,
        initialDay: initialDay,
        allowLastDay: allowLastDay,
        allowClear: allowClear,
        captionBuilder: captionBuilder,
        onDone: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3AccountDayPickerSheet> createState() =>
      _V3AccountDayPickerSheetState();
}

class _V3AccountDayPickerSheetState extends State<V3AccountDayPickerSheet> {
  static const double _kMinAccessibleCellWidth = 44.0;

  late int _selectedDay;

  bool get _isLastDay =>
      widget.allowLastDay && _selectedDay == kCardStatementLastDay;

  @override
  void initState() {
    super.initState();
    if (widget.allowLastDay && widget.initialDay == kCardStatementLastDay) {
      _selectedDay = kCardStatementLastDay;
    } else {
      _selectedDay = widget.initialDay.clamp(1, 31);
    }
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
      label: formatAccountDayOrdinal(day),
      onTap: () => setState(() => _selectedDay = day),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3AccountDayPickerSheet.dayKey(day),
          customBorder: pillShape,
          onTap: () => setState(() => _selectedDay = day),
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
      onTap: () => setState(() => _selectedDay = kCardStatementLastDay),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3AccountDayPickerSheet.lastDayButtonKey,
          customBorder: pillShape,
          onTap: () => setState(() => _selectedDay = kCardStatementLastDay),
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
    final caption = widget.captionBuilder(_selectedDay);

    return V3Sheet(
      key: V3AccountDayPickerSheet.sheetKey,
      title: widget.title,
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

                if (widget.allowLastDay &&
                    start + cols > 31 &&
                    remCols >= 3 &&
                    textScale <= 1.2) {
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

              if (widget.allowLastDay && !placedLastDayInline) {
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
            key: V3AccountDayPickerSheet.captionKey,
            text: caption,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          if (widget.allowClear) ...[
            const SizedBox(height: V3Space.xs),
            Align(
              alignment: Alignment.centerRight,
              child: V3Button.quiet(
                key: V3AccountDayPickerSheet.clearButtonKey,
                label: 'Clear',
                onPressed: () =>
                    widget.onDone(const V3AccountDayPickerResult.cleared()),
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3AccountDayPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () =>
                widget.onDone(V3AccountDayPickerResult.selected(_selectedDay)),
          ),
        ],
      ),
    );
  }
}

/// Rule 6 confirmation sheet for `"Stop tracking"` (`V3.5b` item 2).
class V3StopTrackingAccountConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_stop_tracking_account_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_stop_tracking_account_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_stop_tracking_account_confirm_keep');

  final String displayLabel;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;

  const V3StopTrackingAccountConfirmSheet({
    super.key,
    required this.displayLabel,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required String displayLabel,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep tracking',
      builder: (dialogContext) => V3StopTrackingAccountConfirmSheet(
        displayLabel: displayLabel,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackButtons =
        textScale > 1.35 || MediaQuery.sizeOf(context).width < 320.0;

    final stopBtn = V3Button.primary(
      key: confirmButtonKey,
      label: 'Stop tracking',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onConfirm,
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
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: V3InlineMonoText(
              text: 'Stop tracking $displayLabel?',
              proseStyle: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoCard.copyWith(
                fontWeight: FontWeight.w700,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.md),
          V3InlineMonoText(
            text:
                'Past spends, bills and EMIs keep their link to $displayLabel.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.lg),
          if (stackButtons) ...[
            stopBtn,
            const SizedBox(height: V3Space.gridGap),
            keepBtn,
          ] else
            Row(
              children: [
                Expanded(child: stopBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: keepBtn),
              ],
            ),
        ],
      ),
    );
  }
}

/// Rule 6 confirmation sheet when deleting an account with zero linked records
/// (`V3.5a` item 3 & `V3.5b` item 2).
class V3DeleteAccountConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_delete_account_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_delete_account_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_delete_account_confirm_keep');

  final String displayLabel;
  final VoidCallback onConfirmDelete;
  final VoidCallback onKeep;

  const V3DeleteAccountConfirmSheet({
    super.key,
    required this.displayLabel,
    required this.onConfirmDelete,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required String displayLabel,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (dialogContext) => V3DeleteAccountConfirmSheet(
        displayLabel: displayLabel,
        onConfirmDelete: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackButtons =
        textScale > 1.35 || MediaQuery.sizeOf(context).width < 320.0;

    final deleteBtn = V3Button.primary(
      key: confirmButtonKey,
      label: 'Delete',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onConfirmDelete,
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
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: V3InlineMonoText(
              text: 'Delete $displayLabel?',
              proseStyle: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoCard.copyWith(
                fontWeight: FontWeight.w700,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.md),
          V3InlineMonoText(
            text: 'Removes $displayLabel from Cove.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.lg),
          if (stackButtons) ...[
            deleteBtn,
            const SizedBox(height: V3Space.gridGap),
            keepBtn,
          ] else
            Row(
              children: [
                Expanded(child: deleteBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: keepBtn),
              ],
            ),
        ],
      ),
    );
  }
}

/// Sheet shown when the user attempts to delete an account that has linked
/// records (`V3.5a` item 3: *"delete (only when nothing links to it, otherwise
/// offer stop tracking)"*).
class V3CannotDeleteAccountSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_cannot_delete_account_sheet');
  static const ValueKey<String> stopTrackingButtonKey =
      ValueKey<String>('v3_cannot_delete_stop_tracking');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_cannot_delete_keep');

  final String displayLabel;
  final AccountLinkCounts linkCounts;
  final VoidCallback onStopTracking;
  final VoidCallback onKeep;

  const V3CannotDeleteAccountSheet({
    super.key,
    required this.displayLabel,
    required this.linkCounts,
    required this.onStopTracking,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required String displayLabel,
    required AccountLinkCounts linkCounts,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (dialogContext) => V3CannotDeleteAccountSheet(
        displayLabel: displayLabel,
        linkCounts: linkCounts,
        onStopTracking: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackButtons =
        textScale > 1.35 || MediaQuery.sizeOf(context).width < 320.0;

    final body = formatAccountLinkedRecordsSummary(
      displayLabel: displayLabel,
      counts: linkCounts,
    );

    final stopBtn = V3Button.primary(
      key: stopTrackingButtonKey,
      label: 'Stop tracking',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onStopTracking,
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
      title: 'Stop tracking instead?',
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
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.lg),
          if (stackButtons) ...[
            stopBtn,
            const SizedBox(height: V3Space.gridGap),
            keepBtn,
          ] else
            Row(
              children: [
                Expanded(child: stopBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: keepBtn),
              ],
            ),
        ],
      ),
    );
  }
}

/// Small sheet presented after saving a credit card whose nickname matches one
/// or more unlinked card EMIs (`V3.5b` item 3:
/// `"Link 2 EMIs to Amex?"` with the list, `"Link them"` and `"Not now"`).
class V3EmiLinkOfferSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_emi_link_offer_sheet');
  static const ValueKey<String> listCardKey =
      ValueKey<String>('v3_emi_link_offer_list_card');
  static const ValueKey<String> linkThemButtonKey =
      ValueKey<String>('v3_emi_link_offer_link_them');
  static const ValueKey<String> notNowButtonKey =
      ValueKey<String>('v3_emi_link_offer_not_now');

  static ValueKey<String> emiRowKey(String subscriptionId) =>
      ValueKey<String>('v3_emi_link_offer_row_$subscriptionId');

  final CardEmiLinkOffer offer;
  final VoidCallback onLinkThem;
  final VoidCallback onNotNow;

  const V3EmiLinkOfferSheet({
    super.key,
    required this.offer,
    required this.onLinkThem,
    required this.onNotNow,
  });

  /// Shows `"Link N EMIs to <Card>?"` and resolves to `true` when the user
  /// confirms `"Link them"` (`false` on `"Not now"` or sheet dismissal).
  static Future<bool> show({
    required BuildContext context,
    required CardEmiLinkOffer offer,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Not now',
      builder: (dialogContext) => V3EmiLinkOfferSheet(
        offer: offer,
        onLinkThem: () => Navigator.of(dialogContext).pop(true),
        onNotNow: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final stackButtons = textScale > 1.35 || viewportWidth < 320.0;
    final stackRowAmounts = textScale > 1.2 || viewportWidth < 340.0;

    final linkBtn = V3Button.primary(
      key: linkThemButtonKey,
      label: 'Link them',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onLinkThem,
    );
    final notNowBtn = V3Button.secondary(
      key: notNowButtonKey,
      label: 'Not now',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onNotNow,
    );

    return V3Sheet(
      key: sheetKey,
      onDismiss: onNotNow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: V3InlineMonoText(
              text: offer.promptTitle,
              proseStyle: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoCard.copyWith(
                fontWeight: FontWeight.w700,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.md),
          DecoratedBox(
            key: listCardKey,
            decoration: CoveShape.decoration(
              V3Radius.card,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.cardPadding,
                vertical: V3Space.xs,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < offer.matchingEmis.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: V3Size.hairline,
                        thickness: V3Size.hairline,
                        color: V3Colors.line,
                      ),
                    Padding(
                      key: emiRowKey(offer.matchingEmis[i].id),
                      padding: const EdgeInsets.symmetric(
                        vertical: V3Space.gridGap,
                      ),
                      child: CoveReflowRow(
                        allowStack: stackRowAmounts,
                        trailingGap: V3Space.gridGap,
                        stackGap: V3Space.xxs,
                        body: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              offer.matchingEmis[i].name,
                              style: V3Text.rowTitle
                                  .copyWith(color: V3Colors.ink)
                                  .resolveBold(context),
                            ),
                            if ((offer.matchingEmis[i].lender ??
                                    offer.matchingEmis[i].financedThrough ??
                                    '')
                                .trim()
                                .isNotEmpty) ...[
                              const SizedBox(height: V3Space.xxs),
                              Text(
                                (offer.matchingEmis[i].lender ??
                                        offer.matchingEmis[i].financedThrough ??
                                        '')
                                    .trim(),
                                style: V3Text.small
                                    .copyWith(color: V3Colors.graphite)
                                    .resolveBold(context),
                              ),
                            ],
                          ],
                        ),
                        trailing: CoveAmount(
                          amount: offer.matchingEmis[i].amount,
                          compact: false,
                          style: V3Text.monoAmount.resolveBold(context),
                          color: V3Colors.ink,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          if (stackButtons) ...[
            linkBtn,
            const SizedBox(height: V3Space.gridGap),
            notNowBtn,
          ] else
            Row(
              children: [
                Expanded(child: linkBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: notNowBtn),
              ],
            ),
        ],
      ),
    );
  }
}
