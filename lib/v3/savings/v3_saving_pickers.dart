import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../income/income_sheet_helpers.dart'
    show formatIncomeShortWeekdayDate, incomeCalendarDateUtc;
import '../income/v3_income_pickers.dart'
    show V3IncomeAmountField, V3IncomeUnderlineTextField;
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_sheet_helpers.dart';

const List<String> _kWeekdayInitials = <String>[
  'M',
  'T',
  'W',
  'T',
  'F',
  'S',
  'S',
];

double _measureSavingCapsReserveTop(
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

/// Shows a `3.2 s` ([V3Motion.toast]) Undo/info toast on the nearest
/// [V3ToastHost] (falling back to [CoveToastHost] when hosted outside `V3Shell`).
void showV3SavingToast({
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

/// Shared bottom-sheet frame for Cove v3 Savings sheets (`V3.6c`; Figma
/// `486:25574`, `486:25715`, `486:25831`):
/// - [V3Sheet] (`24dp` top squircle via [CoveShape], `36×4dp` drag handle,
///   drag-down to dismiss, keyboard-aware bottom inset).
/// - Top bar: the [art] illustration in a [V3Size.addHeaderArt] box with no
///   plate when the frame has one (One-time `savings`, Goal `home`; `V3.9d`),
///   else a `40×40dp` white `r12` squircle plate with a line icon (SIP,
///   `+ New` kind, Bring in);
///   optional `<` back button when hosted inside `V3AddFlow`, and an optional
///   [topTrailing] widget (`SIP / One-time` switch or Edit caps label).
/// - Rule 6 `"Discard this?"` ([V3DiscardConfirmSheet]) confirmation whenever
///   dismissing via drag-down, grabber, scrim, or system Back with
///   [hasUnsavedInput] `== true`.
class V3SavingSheetShell extends StatefulWidget {
  static const ValueKey<String> shellKey =
      ValueKey<String>('v3_saving_sheet_shell');
  static const ValueKey<String> iconPlateKey =
      ValueKey<String>('v3_saving_sheet_icon_plate');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_saving_sheet_back');

  final V3IconKey iconKey;

  /// The header illustration (a `V3Illustration` at [V3Size.addHeaderArt])
  /// shown in place of the [iconKey] plate.
  final Widget? art;
  final Widget? topTrailing;
  final bool hasUnsavedInput;
  final VoidCallback? onBack;
  final VoidCallback onCloseConfirmed;
  final Widget child;

  /// `false` hides the icon plate (`Bring in` steps 2 and 3 show only `<`).
  final bool showIconPlate;

  /// `false` makes `<` and system Back go one step back inside a multi-step
  /// sheet without asking `"Discard this?"` (`V3.6g` Bring in).
  final bool confirmDiscardOnBack;

  const V3SavingSheetShell({
    super.key,
    required this.iconKey,
    this.art,
    this.topTrailing,
    required this.hasUnsavedInput,
    this.onBack,
    required this.onCloseConfirmed,
    required this.child,
    this.showIconPlate = true,
    this.confirmDiscardOnBack = true,
  });

  @override
  State<V3SavingSheetShell> createState() => V3SavingSheetShellState();
}

class V3SavingSheetShellState extends State<V3SavingSheetShell> {
  bool _promptOpen = false;

  /// Requests closing the sheet, prompting `"Discard this?"` when
  /// [V3SavingSheetShell.hasUnsavedInput] is `true`.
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

  bool get _backSkipsPrompt =>
      !widget.hasUnsavedInput || !widget.confirmDiscardOnBack;

  Future<void> _handleBackTap() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_backSkipsPrompt && widget.onBack != null) {
      widget.onBack!();
      return;
    }
    if (widget.hasUnsavedInput && widget.onBack != null) {
      if (_promptOpen) return;
      _promptOpen = true;
      final shouldDiscard = await V3DiscardConfirmSheet.show(context);
      _promptOpen = false;
      if (shouldDiscard && mounted) {
        widget.onBack!();
      }
      return;
    }
    await requestClose();
  }

  Widget _buildTopBar(BuildContext context) {
    final art = widget.art;
    final Widget iconPlate = art != null
        ? KeyedSubtree(key: V3SavingSheetShell.iconPlateKey, child: art)
        : DecoratedBox(
            key: V3SavingSheetShell.iconPlateKey,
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
                  widget.iconKey,
                  size: V3Size.navIcon,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          );

    final Widget leadingGroup = widget.onBack == null
        ? iconPlate
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                button: true,
                label: 'Back',
                onTap: _handleBackTap,
                excludeSemantics: true,
                child: GestureDetector(
                  key: V3SavingSheetShell.backButtonKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: _handleBackTap,
                  child: const SizedBox(
                    width: V3Size.minTapTarget,
                    height: V3Size.minTapTarget,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: V3Icon(
                        icon: V3IconKey.chevronLeft,
                        size: V3Size.addHeaderChevron,
                        color: V3Colors.graphite,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.showIconPlate) iconPlate,
            ],
          );

    if (widget.topTrailing == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: leadingGroup,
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
        child: leadingGroup,
      ),
      trailing: widget.topTrailing!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = V3Sheet(
      key: V3SavingSheetShell.shellKey,
      topBar: _buildTopBar(context),
      onDismiss: requestClose,
      child: widget.child,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_backSkipsPrompt && widget.onBack != null) {
          widget.onBack!();
          return;
        }
        requestClose();
      },
      child: sheet,
    );
  }
}

/// Top-right `"SIP / One-time"` segmented switch on `V3SavingSheet` (`486:25583`,
/// `486:25724`).
class V3SavingTabSwitch extends StatelessWidget {
  static const ValueKey<String> switchKey =
      ValueKey<String>('v3_saving_tab_switch');
  static const ValueKey<String> sipSegmentKey =
      ValueKey<String>('v3_saving_tab_sip');
  static const ValueKey<String> oneTimeSegmentKey =
      ValueKey<String>('v3_saving_tab_one_time');

  final V3SavingTab selected;
  final ValueChanged<V3SavingTab> onChanged;

  const V3SavingTabSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  Widget _buildSegment(
    BuildContext context, {
    required Key key,
    required V3SavingTab tab,
  }) {
    final isSelected = selected == tab;
    final textColor = isSelected ? V3Colors.paper : V3Colors.graphite;
    final pillShape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: tab.label,
      onTap: () => onChanged(tab),
      excludeSemantics: true,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(tab),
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
                  tab.label,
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

    final sipSeg = _buildSegment(
      context,
      key: sipSegmentKey,
      tab: V3SavingTab.sip,
    );
    final oneTimeSeg = _buildSegment(
      context,
      key: oneTimeSegmentKey,
      tab: V3SavingTab.oneTime,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final stackSegments = textScale > 1.55 && availWidth < 360.0;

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
                  sipSeg,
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
                  sipSeg,
                  const SizedBox(width: V3Space.xxs),
                  oneTimeSeg,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DashedSavingChipBorderPainter extends CustomPainter {
  final Color color;

  const _DashedSavingChipBorderPainter({required this.color});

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
  bool shouldRepaint(covariant _DashedSavingChipBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Dashed `36dp` squircle action chip (`"+ New"` on `CATEGORY`, `"+ New goal"`
/// on `Goal · optional`; Figma `486:25617`, `486:25683`) wrapped in a
/// `48×48dp` accessible target.
class V3DashedSavingChip extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final VoidCallback? onTap;

  const V3DashedSavingChip({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: V3Size.minTapTarget,
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                widthFactor: 1.0,
                heightFactor: 1.0,
                child: CustomPaint(
                  painter: const _DashedSavingChipBorderPainter(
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
                          Flexible(
                            child: Text(
                              label,
                              style: V3Text.secondary
                                  .copyWith(color: V3Colors.graphite)
                                  .resolveBold(context),
                            ),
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
      ),
    );
  }
}

/// Quiet CTA link (`486:8135`, `486:25593` `"Already investing? Bring it all in →"`,
/// `486:25895` `"Save and set up a SIP for it →"`): `Urbanist` SemiBold `13dp`
/// in [V3Colors.midText] + `14dp` `arrow-right` icon, `48dp` accessible target.
class V3SavingQuietLink extends StatelessWidget {
  final Key? linkKey;
  final String label;
  final Alignment alignment;
  final VoidCallback? onTap;

  const V3SavingQuietLink({
    super.key,
    this.linkKey,
    required this.label,
    this.alignment = Alignment.centerLeft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Align(
      alignment: alignment,
      child: Semantics(
        container: true,
        button: true,
        enabled: enabled,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Material(
            color: Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: linkKey,
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: V3Size.minTapTarget,
                  minHeight: V3Size.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          style: V3Text.small
                              .copyWith(
                                fontWeight: FontWeight.w600,
                                color: V3Colors.midText,
                              )
                              .resolveBold(context),
                        ),
                      ),
                      const SizedBox(width: V3Space.xs),
                      V3Icons.of(
                        V3IconKey.arrowRight,
                        size: V3Size.linkArrow,
                        color: V3Colors.midMark,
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

/// `"Who puts in?"` picker sheet (`Both`, `You`, `<Partner>`) with live even
/// split readout (`"₹5,000 each"`).
class V3SavingWhoPutsInSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_who_puts_in_sheet');
  static const ValueKey<String> helperLineKey =
      ValueKey<String>('v3_saving_who_puts_in_helper');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_who_puts_in_done');

  static ValueKey<String> whoChipKey(SavingPutInBy who) =>
      ValueKey<String>('v3_saving_who_chip_${who.wireValue}');

  final SavingPutInBy initialWhoPutsIn;
  final String partnerName;
  final bool hasPartner;
  final double? amount;
  final String currencySymbol;
  final ValueChanged<SavingPutInBy> onDone;
  final VoidCallback onCancel;

  const V3SavingWhoPutsInSheet({
    super.key,
    required this.initialWhoPutsIn,
    required this.partnerName,
    this.hasPartner = true,
    this.amount,
    this.currencySymbol = '₹',
    required this.onDone,
    required this.onCancel,
  });

  static Future<SavingPutInBy?> show({
    required BuildContext context,
    required SavingPutInBy initialWhoPutsIn,
    required String partnerName,
    bool hasPartner = true,
    double? amount,
    String currencySymbol = '₹',
  }) {
    return V3Sheet.show<SavingPutInBy>(
      context: context,
      barrierLabel: 'Dismiss who puts in picker',
      builder: (dialogContext) => V3SavingWhoPutsInSheet(
        initialWhoPutsIn: initialWhoPutsIn,
        partnerName: partnerName,
        hasPartner: hasPartner,
        amount: amount,
        currencySymbol: currencySymbol,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingWhoPutsInSheet> createState() => _V3SavingWhoPutsInSheetState();
}

class _V3SavingWhoPutsInSheetState extends State<V3SavingWhoPutsInSheet> {
  late SavingPutInBy _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.hasPartner ? widget.initialWhoPutsIn : SavingPutInBy.you;
  }

  @override
  Widget build(BuildContext context) {
    final cleanPartner = widget.partnerName.trim().isNotEmpty
        ? widget.partnerName.trim()
        : 'Partner';
    final options = widget.hasPartner
        ? const <SavingPutInBy>[
            SavingPutInBy.both,
            SavingPutInBy.you,
            SavingPutInBy.ancy,
          ]
        : const <SavingPutInBy>[SavingPutInBy.you];

    String? eachHelper;
    if (_selected == SavingPutInBy.both &&
        widget.hasPartner &&
        widget.amount != null &&
        widget.amount!.isFinite &&
        widget.amount! > 0) {
      final halfPaise = (savingAmountInPaise(widget.amount!) / 2.0).round();
      eachHelper =
          '${widget.currencySymbol}${formatCoveAmount(paiseToSavingRupees(halfPaise))} each';
    }

    return V3Sheet(
      key: V3SavingWhoPutsInSheet.sheetKey,
      title: 'Who puts in?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              for (final opt in options)
                V3Chip(
                  key: V3SavingWhoPutsInSheet.whoChipKey(opt),
                  label: switch (opt) {
                    SavingPutInBy.both => 'Both',
                    SavingPutInBy.you => 'You',
                    SavingPutInBy.ancy => cleanPartner,
                  },
                  selected: _selected == opt,
                  onSelected: (_) => setState(() => _selected = opt),
                ),
            ],
          ),
          if (eachHelper != null) ...[
            const SizedBox(height: V3Space.sm),
            V3InlineMonoText(
              key: V3SavingWhoPutsInSheet.helperLineKey,
              text: eachHelper,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.secondary.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: V3Colors.graphite,
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3SavingWhoPutsInSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(_selected),
          ),
        ],
      ),
    );
  }
}

/// `"Remind me"` picker sheet for SIPs (`No reminder`, `On the day`,
/// `1 day before`, `2 days before`, `3 days before`, `1 week before`).
class V3SavingRemindMeSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_remind_me_sheet');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_remind_me_done');

  static ValueKey<String> optionChipKey(int? daysBefore) =>
      ValueKey<String>('v3_saving_remind_opt_${daysBefore ?? 'none'}');

  static const List<int?> kOptions = <int?>[null, 0, 1, 2, 3, 7];

  final int? initialDaysBefore;
  final ValueChanged<({int? daysBefore})> onDone;
  final VoidCallback onCancel;

  const V3SavingRemindMeSheet({
    super.key,
    required this.initialDaysBefore,
    required this.onDone,
    required this.onCancel,
  });

  static Future<({int? daysBefore})?> show({
    required BuildContext context,
    required int? initialDaysBefore,
  }) {
    return V3Sheet.show<({int? daysBefore})>(
      context: context,
      barrierLabel: 'Dismiss remind me picker',
      builder: (dialogContext) => V3SavingRemindMeSheet(
        initialDaysBefore: initialDaysBefore,
        onDone: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingRemindMeSheet> createState() => _V3SavingRemindMeSheetState();
}

class _V3SavingRemindMeSheetState extends State<V3SavingRemindMeSheet> {
  int? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialDaysBefore;
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3SavingRemindMeSheet.sheetKey,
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
              for (final opt in V3SavingRemindMeSheet.kOptions)
                V3Chip(
                  key: V3SavingRemindMeSheet.optionChipKey(opt),
                  label: formatSavingRemindMeLabel(opt),
                  monoFigures: opt != null && opt >= 1,
                  selected: _selected == opt,
                  onSelected: (_) => setState(() => _selected = opt),
                ),
            ],
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3SavingRemindMeSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone((daysBefore: _selected)),
          ),
        ],
      ),
    );
  }
}

/// `"By when?"` month & year picker sheet for `V3GoalSheet` (`486:25859`
/// `"Dec 2027"`, plus `"No date"` option).
class V3GoalByWhenPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_goal_by_when_picker_sheet');
  static const ValueKey<String> noDateChipKey =
      ValueKey<String>('v3_goal_by_when_no_date');
  static const ValueKey<String> prevYearButtonKey =
      ValueKey<String>('v3_goal_by_when_prev_year');
  static const ValueKey<String> nextYearButtonKey =
      ValueKey<String>('v3_goal_by_when_next_year');
  static const ValueKey<String> yearLabelKey =
      ValueKey<String>('v3_goal_by_when_year_label');
  static const ValueKey<String> captionKey =
      ValueKey<String>('v3_goal_by_when_caption');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_goal_by_when_done');

  static ValueKey<String> monthChipKey(int month) =>
      ValueKey<String>('v3_goal_by_when_month_$month');

  final String? initialMonthKey;
  final double targetAmount;
  final double alreadySavedAmount;
  final SavingPutInBy putInBy;
  final DateTime today;
  final String? existingTargetMonth;
  final ValueChanged<({bool cleared, String? monthKey})> onDone;
  final VoidCallback onCancel;

  const V3GoalByWhenPickerSheet({
    super.key,
    required this.initialMonthKey,
    required this.targetAmount,
    this.alreadySavedAmount = 0,
    required this.putInBy,
    required this.today,
    this.existingTargetMonth,
    required this.onDone,
    required this.onCancel,
  });

  static Future<({bool cleared, String? monthKey})?> show({
    required BuildContext context,
    required String? initialMonthKey,
    required double targetAmount,
    double alreadySavedAmount = 0,
    required SavingPutInBy putInBy,
    required DateTime today,
    String? existingTargetMonth,
  }) {
    return V3Sheet.show<({bool cleared, String? monthKey})>(
      context: context,
      barrierLabel: 'Dismiss goal date picker',
      builder: (dialogContext) => V3GoalByWhenPickerSheet(
        initialMonthKey: initialMonthKey,
        targetAmount: targetAmount,
        alreadySavedAmount: alreadySavedAmount,
        putInBy: putInBy,
        today: today,
        existingTargetMonth: existingTargetMonth,
        onDone: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3GoalByWhenPickerSheet> createState() =>
      _V3GoalByWhenPickerSheetState();
}

class _V3GoalByWhenPickerSheetState extends State<V3GoalByWhenPickerSheet> {
  late bool _isNoDate;
  late int _year;
  late int _month;

  int get _minYear {
    if (widget.existingTargetMonth != null &&
        isValidSavingMonthKey(widget.existingTargetMonth)) {
      final exYear = int.parse(widget.existingTargetMonth!.substring(0, 4));
      return math.min(widget.today.year, exYear);
    }
    return widget.today.year;
  }

  int get _maxYear => widget.today.year + 25;

  @override
  void initState() {
    super.initState();
    final init = widget.initialMonthKey?.trim();
    if (init != null && isValidSavingMonthKey(init)) {
      _isNoDate = false;
      _year = int.parse(init.substring(0, 4)).clamp(_minYear, _maxYear);
      _month = int.parse(init.substring(5, 7)).clamp(1, 12);
    } else {
      _isNoDate = init == null || init.isEmpty;
      final defaultYear = widget.today.year + 1;
      _year = defaultYear.clamp(_minYear, _maxYear);
      _month = 12;
    }
  }

  String get _candidateMonthKey =>
      '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}';

  bool _isMonthAllowed(int year, int month) {
    final key =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
    if (widget.existingTargetMonth != null &&
        key == widget.existingTargetMonth) {
      return true;
    }
    final todayMonth = formatSavingMonthKey(
      DateTime(widget.today.year, widget.today.month, widget.today.day),
    );
    return key.compareTo(todayMonth) >= 0;
  }

  void _ensureValidMonthInYear(int targetYear) {
    if (_isMonthAllowed(targetYear, _month)) return;
    for (var m = 1; m <= 12; m++) {
      if (_isMonthAllowed(targetYear, m)) {
        _month = m;
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final helper = computeNewGoalHelper(
      targetAmount: widget.targetAmount,
      targetMonth: _isNoDate ? null : _candidateMonthKey,
      putInBy: widget.putInBy,
      now: widget.today,
      alreadySavedAmount: widget.alreadySavedAmount,
    );

    final canPrev = _year > _minYear;
    final canNext = _year < _maxYear;
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return V3Sheet(
      key: V3GoalByWhenPickerSheet.sheetKey,
      title: 'By when?',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: V3Chip(
              key: V3GoalByWhenPickerSheet.noDateChipKey,
              label: 'No date',
              selected: _isNoDate,
              onSelected: (_) => setState(() => _isNoDate = true),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Semantics(
                container: true,
                button: true,
                enabled: canPrev,
                label: 'Previous year',
                onTap: canPrev
                    ? () => setState(() {
                          _year--;
                          _ensureValidMonthInYear(_year);
                        })
                    : null,
                excludeSemantics: true,
                child: Opacity(
                  opacity: canPrev ? 1.0 : 0.4,
                  child: Material(
                    color: V3Colors.paper,
                    shape: pillShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: V3GoalByWhenPickerSheet.prevYearButtonKey,
                      customBorder: pillShape,
                      onTap: canPrev
                          ? () => setState(() {
                                _year--;
                                _ensureValidMonthInYear(_year);
                              })
                          : null,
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
                key: V3GoalByWhenPickerSheet.yearLabelKey,
                style: V3Text.monoCard
                    .copyWith(color: V3Colors.ink)
                    .resolveBold(context),
              ),
              Semantics(
                container: true,
                button: true,
                enabled: canNext,
                label: 'Next year',
                onTap: canNext
                    ? () => setState(() {
                          _year++;
                          _ensureValidMonthInYear(_year);
                        })
                    : null,
                excludeSemantics: true,
                child: Opacity(
                  opacity: canNext ? 1.0 : 0.4,
                  child: Material(
                    color: V3Colors.paper,
                    shape: pillShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: V3GoalByWhenPickerSheet.nextYearButtonKey,
                      customBorder: pillShape,
                      onTap: canNext
                          ? () => setState(() {
                                _year++;
                                _ensureValidMonthInYear(_year);
                              })
                          : null,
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
                  key: V3GoalByWhenPickerSheet.monthChipKey(m),
                  label: kV3SavingShortMonths[m - 1],
                  selected: !_isNoDate && _month == m,
                  onSelected: _isMonthAllowed(_year, m)
                      ? (_) => setState(() {
                            _isNoDate = false;
                            _month = m;
                          })
                      : null,
                ),
            ],
          ),
          const SizedBox(height: V3Space.cardPadding),
          V3InlineMonoText(
            key: V3GoalByWhenPickerSheet.captionKey,
            text: helper.subline,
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
            key: V3GoalByWhenPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(
              _isNoDate
                  ? (cleared: true, monthKey: null)
                  : (cleared: false, monthKey: _candidateMonthKey),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quick date shortcut chip for [V3SavingDatePickerSheet].
@immutable
class V3SavingDateShortcut {
  final String label;
  final DateTime date;

  const V3SavingDateShortcut({
    required this.label,
    required this.date,
  });
}

/// Calendar date picker bottom sheet for SIP `"Starts"`, One-time `"On"`, and
/// optional `"Matures on"` (`V3.6c` item 1).
class V3SavingDatePickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_date_picker_sheet');
  static const ValueKey<String> prevMonthKey =
      ValueKey<String>('v3_saving_date_picker_prev_month');
  static const ValueKey<String> nextMonthKey =
      ValueKey<String>('v3_saving_date_picker_next_month');
  static const ValueKey<String> clearChipKey =
      ValueKey<String>('v3_saving_date_picker_clear');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_date_picker_done');

  static ValueKey<String> dayCellKey(DateTime day) {
    final d = incomeCalendarDateUtc(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return ValueKey<String>('v3_saving_cal_day_${d.year}_${mm}_$dd');
  }

  static ValueKey<String> shortcutKey(String label) =>
      ValueKey<String>('v3_saving_cal_shortcut_$label');

  final String title;
  final DateTime initialDate;
  final DateTime today;
  final DateTime? earliestAllowedDate;
  final DateTime? latestAllowedDate;
  final bool allowClear;
  final List<V3SavingDateShortcut> shortcuts;
  final ValueChanged<({bool cleared, DateTime? date})> onDone;
  final VoidCallback onCancel;

  const V3SavingDatePickerSheet({
    super.key,
    required this.title,
    required this.initialDate,
    required this.today,
    this.earliestAllowedDate,
    this.latestAllowedDate,
    this.allowClear = false,
    this.shortcuts = const <V3SavingDateShortcut>[],
    required this.onDone,
    required this.onCancel,
  });

  static Future<({bool cleared, DateTime? date})?> show({
    required BuildContext context,
    required String title,
    required DateTime initialDate,
    required DateTime today,
    DateTime? earliestAllowedDate,
    DateTime? latestAllowedDate,
    bool allowClear = false,
    List<V3SavingDateShortcut> shortcuts = const <V3SavingDateShortcut>[],
  }) {
    return V3Sheet.show<({bool cleared, DateTime? date})>(
      context: context,
      barrierLabel: 'Dismiss date picker',
      builder: (dialogContext) => V3SavingDatePickerSheet(
        title: title,
        initialDate: initialDate,
        today: today,
        earliestAllowedDate: earliestAllowedDate,
        latestAllowedDate: latestAllowedDate,
        allowClear: allowClear,
        shortcuts: shortcuts,
        onDone: (res) => Navigator.of(dialogContext).pop(res),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingDatePickerSheet> createState() =>
      _V3SavingDatePickerSheetState();
}

class _V3SavingDatePickerSheetState extends State<V3SavingDatePickerSheet> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;

  DateTime get _today => incomeCalendarDateUtc(widget.today);
  DateTime? get _minAllowed => widget.earliestAllowedDate == null
      ? null
      : incomeCalendarDateUtc(widget.earliestAllowedDate!);
  DateTime? get _maxAllowed => widget.latestAllowedDate == null
      ? null
      : incomeCalendarDateUtc(widget.latestAllowedDate!);

  @override
  void initState() {
    super.initState();
    var init = incomeCalendarDateUtc(widget.initialDate);
    if (_minAllowed != null && init.isBefore(_minAllowed!)) {
      init = _minAllowed!;
    }
    if (_maxAllowed != null && init.isAfter(_maxAllowed!)) {
      init = _maxAllowed!;
    }
    _selectedDate = init;
    _visibleMonth = DateTime.utc(init.year, init.month, 1);
  }

  bool _isAllowed(DateTime day) {
    final clean = incomeCalendarDateUtc(day);
    if (_minAllowed != null && clean.isBefore(_minAllowed!)) return false;
    if (_maxAllowed != null && clean.isAfter(_maxAllowed!)) return false;
    return true;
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
            key: V3SavingDatePickerSheet.dayCellKey(clean),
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
    final dim = daysInCalendarMonth(
      _visibleMonth.year,
      _visibleMonth.month,
    );
    final leadingBlanks = _visibleMonth.weekday - 1;

    final prevMonthEnd = DateTime.utc(
      _visibleMonth.year,
      _visibleMonth.month,
      0,
    );
    final nextMonthStart = DateTime.utc(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      1,
    );
    final canGoPrev =
        _minAllowed == null || !prevMonthEnd.isBefore(_minAllowed!);
    final canGoNext =
        _maxAllowed == null || !nextMonthStart.isAfter(_maxAllowed!);
    final monthHeader =
        '${fullSpendMonthName(_visibleMonth.month)} ${_visibleMonth.year}';

    return V3Sheet(
      key: V3SavingDatePickerSheet.sheetKey,
      title: widget.title,
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.shortcuts.isNotEmpty || widget.allowClear) ...[
            Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                for (final sc in widget.shortcuts)
                  if (_isAllowed(sc.date))
                    V3Chip(
                      key: V3SavingDatePickerSheet.shortcutKey(sc.label),
                      label: sc.label,
                      selected:
                          incomeCalendarDateUtc(sc.date) == _selectedDate,
                      onSelected: (_) => _selectDate(sc.date),
                    ),
                if (widget.allowClear)
                  V3Chip(
                    key: V3SavingDatePickerSheet.clearChipKey,
                    label: 'Clear date',
                    selected: false,
                    onSelected: (_) =>
                        widget.onDone((cleared: true, date: null)),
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
                key: V3SavingDatePickerSheet.prevMonthKey,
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
                key: V3SavingDatePickerSheet.nextMonthKey,
                label: 'Next month',
                icon: V3IconKey.chevronRight,
                enabled: canGoNext,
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
          V3Button.primary(
            key: V3SavingDatePickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: () => widget.onDone(
              (
                cleared: false,
                date: DateTime(
                  _selectedDate.year,
                  _selectedDate.month,
                  _selectedDate.day,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Optional text editor sheet for `"Fund name"` (`486:25697`).
class V3SavingTextInputSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_text_input_sheet');
  static const ValueKey<String> inputFieldKey =
      ValueKey<String>('v3_saving_text_input_field');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_text_input_done');

  final String title;
  final String capsLabel;
  final String hintText;
  final String initialValue;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;

  const V3SavingTextInputSheet({
    super.key,
    required this.title,
    required this.capsLabel,
    required this.hintText,
    required this.initialValue,
    required this.onDone,
    required this.onCancel,
  });

  static Future<String?> show({
    required BuildContext context,
    required String title,
    required String capsLabel,
    required String hintText,
    required String initialValue,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Dismiss $title',
      builder: (dialogContext) => V3SavingTextInputSheet(
        title: title,
        capsLabel: capsLabel,
        hintText: hintText,
        initialValue: initialValue,
        onDone: (val) => Navigator.of(dialogContext).pop(val),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingTextInputSheet> createState() => _V3SavingTextInputSheetState();
}

class _V3SavingTextInputSheetState extends State<V3SavingTextInputSheet> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onDone(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3SavingTextInputSheet.sheetKey,
      title: widget.title,
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3IncomeUnderlineTextField(
            fieldKey: V3SavingTextInputSheet.inputFieldKey,
            capsLabel: widget.capsLabel,
            semanticLabel: widget.title,
            hintText: widget.hintText,
            controller: _controller,
            focusNode: _focusNode,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3SavingTextInputSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: _commit,
          ),
        ],
      ),
    );
  }
}

/// Optional amount editor sheet for `"Worth now"` and `"Already saved for it"`
/// (`486:25701`, `486:25821`, `486:25883`).
class V3SavingAmountInputSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_amount_input_sheet');
  static const ValueKey<String> inputFieldKey =
      ValueKey<String>('v3_saving_amount_input_field');
  static const ValueKey<String> errorTextKey =
      ValueKey<String>('v3_saving_amount_input_error');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_saving_amount_input_clear');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_amount_input_done');

  final String title;
  final String capsLabel;
  final String initialRawAmount;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;

  const V3SavingAmountInputSheet({
    super.key,
    required this.title,
    this.capsLabel = 'AMOUNT',
    required this.initialRawAmount,
    required this.onDone,
    required this.onCancel,
  });

  static Future<String?> show({
    required BuildContext context,
    required String title,
    String capsLabel = 'AMOUNT',
    required String initialRawAmount,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Dismiss $title',
      builder: (dialogContext) => V3SavingAmountInputSheet(
        title: title,
        capsLabel: capsLabel,
        initialRawAmount: initialRawAmount,
        onDone: (val) => Navigator.of(dialogContext).pop(val),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingAmountInputSheet> createState() =>
      _V3SavingAmountInputSheetState();
}

class _V3SavingAmountInputSheetState extends State<V3SavingAmountInputSheet> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: formatSavingPrefillAmount(widget.initialRawAmount),
    );
    _focusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final trimmed = _controller.text.replaceAll(',', '').trim();
    if (trimmed.isEmpty) {
      FocusManager.instance.primaryFocus?.unfocus();
      widget.onDone('');
      return;
    }
    final parsed = parsePositiveSavingFieldAmount(_controller.text);
    if (parsed == null) {
      setState(() => _errorText = 'Amount must be above zero.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onDone(formatSavingAmountForField(parsed));
  }

  @override
  Widget build(BuildContext context) {
    final hasInitial = widget.initialRawAmount.trim().isNotEmpty;

    return V3Sheet(
      key: V3SavingAmountInputSheet.sheetKey,
      title: widget.title,
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3IncomeAmountField(
            fieldKey: V3SavingAmountInputSheet.inputFieldKey,
            capsLabel: widget.capsLabel,
            semanticLabel: widget.title,
            controller: _controller,
            focusNode: _focusNode,
            largeFigure: true,
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              } else {
                setState(() {});
              }
            },
          ),
          if (_errorText != null) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              _errorText!,
              key: V3SavingAmountInputSheet.errorTextKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3SavingAmountInputSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: _commit,
          ),
          if (hasInitial) ...[
            const SizedBox(height: V3Space.sm),
            V3Button.secondary(
              key: V3SavingAmountInputSheet.clearButtonKey,
              label: 'Clear',
              expand: true,
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                widget.onDone('');
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Optional `"Folio number"` sheet (`486:25705`, `V3.6c` items 1 & 8):
/// accepts blank (to clear) or strictly 4 ASCII digits (`0000`..`9999`),
/// rejecting longer or non-numeric strings immediately without truncating.
class V3SavingFolioSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_folio_sheet');
  static const ValueKey<String> inputFieldKey =
      ValueKey<String>('v3_saving_folio_input');
  static const ValueKey<String> errorTextKey =
      ValueKey<String>('v3_saving_folio_error');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_saving_folio_clear');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_saving_folio_done');

  final String initialFolio;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;

  const V3SavingFolioSheet({
    super.key,
    required this.initialFolio,
    required this.onDone,
    required this.onCancel,
  });

  static Future<String?> show({
    required BuildContext context,
    required String initialFolio,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Dismiss folio number',
      builder: (dialogContext) => V3SavingFolioSheet(
        initialFolio: initialFolio,
        onDone: (val) => Navigator.of(dialogContext).pop(val),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SavingFolioSheet> createState() => _V3SavingFolioSheetState();
}

class _V3SavingFolioSheetState extends State<V3SavingFolioSheet> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _submitAttempted = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialFolio.trim());
    _focusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final eval = evaluateSavingFolioField(_controller.text);
    if (!eval.isValid) {
      setState(() => _submitAttempted = true);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onDone(eval.sanitizedLast4 ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final eval = evaluateSavingFolioField(_controller.text);
    final showError = eval.errorText != null &&
        (eval.showImmediately || _submitAttempted);
    final capsReserveTop =
        _measureSavingCapsReserveTop(context, 'LAST 4 DIGITS');
    final digitStyle = V3Text.monoCard
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    final hintStyle = V3Text.monoCard
        .copyWith(color: V3Colors.midText)
        .resolveBold(context);
    final hasInitial = widget.initialFolio.trim().isNotEmpty;

    return V3Sheet(
      key: V3SavingFolioSheet.sheetKey,
      title: 'Folio number',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Last 4 digits only. Cove never stores full folio or account numbers.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.md),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: showError ? V3Colors.burnt : V3Colors.ink,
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
                      'LAST 4 DIGITS',
                      style:
                          V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                    ),
                  ),
                ),
                Semantics(
                  label: 'Folio last 4 digits',
                  child: TextField(
                    key: V3SavingFolioSheet.inputFieldKey,
                    controller: _controller,
                    focusNode: _focusNode,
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
                      hintText: '4829',
                      hintStyle: hintStyle,
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _commit(),
                  ),
                ),
              ],
            ),
          ),
          if (showError) ...[
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              key: V3SavingFolioSheet.errorTextKey,
              text: eval.errorText!,
              proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
              monoStyle: V3Text.small.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: V3Colors.burnt,
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3SavingFolioSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: _commit,
          ),
          if (hasInitial) ...[
            const SizedBox(height: V3Space.sm),
            V3Button.secondary(
              key: V3SavingFolioSheet.clearButtonKey,
              label: 'Clear',
              expand: true,
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                widget.onDone('');
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// `"+ New"` custom saving kind sheet (`V3.6c` item 3):
/// - `NAME` (required)
/// - `"Grows at a rate a year"` (optional annual `%` rate for rate-based kinds)
/// - Writes immediately through [SavingsRepository.addCustomKind] (or
///   [onCreateOverride] in standalone previews), showing a `3.2 s` Undo toast
///   and returning the created `kindKey` so it appears as a selected chip right
///   away and in Portfolio once it has money.
class V3NewSavingKindSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_new_saving_kind_sheet');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_new_saving_kind_name_input');
  static const ValueKey<String> nameErrorKey =
      ValueKey<String>('v3_new_saving_kind_name_error');
  static const ValueKey<String> rateInputKey =
      ValueKey<String>('v3_new_saving_kind_rate_input');
  static const ValueKey<String> rateErrorKey =
      ValueKey<String>('v3_new_saving_kind_rate_error');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_new_saving_kind_save_button');

  final V3ToastHostState? toastHost;
  final Future<String?> Function(String name, double? ratePct)?
      onCreateOverride;
  final ValueChanged<String?>? onCompleted;

  const V3NewSavingKindSheet({
    super.key,
    this.toastHost,
    this.onCreateOverride,
    this.onCompleted,
  });

  static Future<String?> show({
    required BuildContext context,
    V3ToastHostState? toastHost,
    Future<String?> Function(String name, double? ratePct)? onCreateOverride,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close new kind',
      builder: (dialogContext) => _buildNewKindBackdrop(
        dialogContext: dialogContext,
        sheet: V3NewSavingKindSheet(
          toastHost: resolvedHost,
          onCreateOverride: onCreateOverride,
          onCompleted: (kindKey) => Navigator.of(dialogContext).pop(kindKey),
        ),
      ),
    );
  }

  @override
  ConsumerState<V3NewSavingKindSheet> createState() =>
      _V3NewSavingKindSheetState();
}

Widget _buildNewKindBackdrop({
  required BuildContext dialogContext,
  required Widget sheet,
}) {
  return Stack(
    fit: StackFit.expand,
    children: [
      GestureDetector(
        key: const ValueKey<String>('v3_new_saving_kind_scrim'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          V3SavingSheetShellState? found;
          void visitor(Element el) {
            if (found != null) return;
            if (el is StatefulElement && el.state is V3SavingSheetShellState) {
              found = el.state as V3SavingSheetShellState;
              return;
            }
            el.visitChildren(visitor);
          }

          dialogContext.visitChildElements(visitor);
          if (found != null) {
            found!.requestClose();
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

class _V3NewSavingKindSheetState extends ConsumerState<V3NewSavingKindSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _rateController;
  late final FocusNode _nameFocusNode;
  late final FocusNode _rateFocusNode;

  bool _submitAttempted = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _rateController = TextEditingController();
    _nameFocusNode = FocusNode()..addListener(_onFocusChange);
    _rateFocusNode = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _rateController.dispose();
    _nameFocusNode.dispose();
    _rateFocusNode.dispose();
    super.dispose();
  }

  bool get _hasUnsavedInput =>
      _nameController.text.trim().isNotEmpty ||
      _rateController.text.trim().isNotEmpty;

  void _close([String? createdKey]) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(createdKey);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(createdKey);
    }
  }

  Future<void> _handleSave(
    V3NewKindFormValidation validation,
    DateTime now,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!validation.isValid) {
      setState(() => _submitAttempted = true);
      return;
    }
    if (_busy) return;

    setState(() => _busy = true);
    try {
      if (widget.onCreateOverride != null) {
        final customKey = await widget.onCreateOverride!(
          validation.cleanName,
          validation.parsedRatePct,
        );
        if (!mounted) return;
        _close(customKey);
        return;
      }

      final repo = ref.read(savingsRepositoryProvider);
      final result = await repo.addCustomKind(
        name: validation.cleanName,
        ratePct: validation.parsedRatePct,
        nowOverride: now,
      );
      if (!mounted) return;
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
      _close(result.id);
      showV3SavingToast(
        context: mounted ? context : null,
        toastHost: host,
        message: '${validation.cleanName} added',
        onUndo: () => unawaited(result.undo()),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final validation = evaluateNewSavingKindForm(
      rawName: _nameController.text,
      rawRatePct: _rateController.text,
    );
    final showNameError = validation.nameError != null && _submitAttempted;
    final showRateError = validation.rateError != null &&
        (_submitAttempted ||
            (!_rateFocusNode.hasFocus &&
                _rateController.text.trim().isNotEmpty));

    final digitStyle = V3Text.monoAmount
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    // The rate field is itself the 48 dp tap target (V3.6j a11y).
    final rateFigureHeight = (TextPainter(
      text: TextSpan(text: '0', style: digitStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout())
        .height;
    final ratePad = math.max(
      V3Space.gridGap,
      (V3Size.minTapTarget - rateFigureHeight) / 2,
    );
    final hintStyle = V3Text.monoAmount
        .copyWith(color: V3Colors.midText)
        .resolveBold(context);

    return V3SavingSheetShell(
      key: V3NewSavingKindSheet.sheetKey,
      iconKey: V3IconKey.tag,
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: _close,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'New kind',
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.lg),
          V3IncomeUnderlineTextField(
            fieldKey: V3NewSavingKindSheet.nameInputKey,
            capsLabel: 'NAME',
            semanticLabel: 'Kind name',
            hintText: 'Recurring deposit',
            controller: _nameController,
            focusNode: _nameFocusNode,
            onChanged: (_) => setState(() {}),
          ),
          if (showNameError) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              validation.nameError!,
              key: V3NewSavingKindSheet.nameErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.lg),
          Text(
            'Grows at a rate a year',
            style: V3Text.rowTitle
                .copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink)
                .resolveBold(context),
          ),
          const SizedBox(height: V3Space.xxs),
          Text(
            'Optional. Leave blank if you type values yourself.',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _rateFocusNode.requestFocus,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: showRateError ? V3Colors.burnt : V3Colors.ink,
                      width: V3Size.hairline,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        label: 'Grows at a rate a year',
                        child: TextField(
                          key: V3NewSavingKindSheet.rateInputKey,
                          controller: _rateController,
                          focusNode: _rateFocusNode,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: false,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.]'),
                            ),
                          ],
                          textInputAction: TextInputAction.done,
                          style: digitStyle,
                          cursorColor: V3Colors.burnt,
                          decoration: InputDecoration(
                            isCollapsed: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              vertical: ratePad,
                            ),
                            hintText: '7.5',
                            hintStyle: hintStyle,
                          ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _handleSave(validation, now),
                        ),
                      ),
                    ),
                    Text(
                      '%',
                      style: V3Text.monoAmount.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showRateError) ...[
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              key: V3NewSavingKindSheet.rateErrorKey,
              text: validation.rateError!,
              proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
              monoStyle: V3Text.small.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: V3Colors.burnt,
              ),
            ),
          ],
          const SizedBox(height: V3Space.xl),
          V3Button.primary(
            key: V3NewSavingKindSheet.saveButtonKey,
            label: 'Save',
            expand: true,
            onPressed: _busy ? null : () => _handleSave(validation, now),
          ),
        ],
      ),
    );
  }
}

/// Confirmation sheet for `"Stop this SIP"` (`V3.6c` item 4 & Rule 6).
class V3StopSipConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_stop_sip_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_stop_sip_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_stop_sip_confirm_keep');

  final VoidCallback onConfirmStop;
  final VoidCallback onKeep;

  const V3StopSipConfirmSheet({
    super.key,
    required this.onConfirmStop,
    required this.onKeep,
  });

  static Future<bool> show(BuildContext context) async {
    final res = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep SIP',
      builder: (dialogContext) => V3StopSipConfirmSheet(
        onConfirmStop: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stopBtn = V3Button.primary(
      key: confirmButtonKey,
      label: 'Stop SIP',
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
      title: 'Stop this SIP?',
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Past months keep what you put in.',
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

/// Confirmation sheet before deleting an unlinked SIP, one-time saving, or goal
/// (`V3.6c` item 4 & Rule 6).
class V3DeleteSavingConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_delete_saving_confirm_sheet');
  static const ValueKey<String> confirmButtonKey =
      ValueKey<String>('v3_delete_saving_confirm_action');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_delete_saving_confirm_keep');
  static const ValueKey<String> bodyKey =
      ValueKey<String>('v3_delete_saving_confirm_body');

  final String title;

  /// Optional line under the title (`V3.10e`: what happens to a SIP's
  /// put-ins). No frame; flagged for Ancy.
  final String? body;
  final VoidCallback onConfirmDelete;
  final VoidCallback onKeep;

  const V3DeleteSavingConfirmSheet({
    super.key,
    required this.title,
    this.body,
    required this.onConfirmDelete,
    required this.onKeep,
  });

  static Future<bool> show({
    required BuildContext context,
    required String title,
    String? body,
  }) async {
    final res = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (dialogContext) => V3DeleteSavingConfirmSheet(
        title: title,
        body: body,
        onConfirmDelete: () => Navigator.of(dialogContext).pop(true),
        onKeep: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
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

    final buttons = _DeleteSavingConfirmButtons(
      deleteBtn: deleteBtn,
      keepBtn: keepBtn,
      textScale: textScale,
    );
    return V3Sheet(
      key: sheetKey,
      title: title,
      onDismiss: onKeep,
      child: body == null ? buttons : Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            body!,
            key: bodyKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          buttons,
        ],
      ),
    );
  }
}

class _DeleteSavingConfirmButtons extends StatelessWidget {
  final Widget deleteBtn;
  final Widget keepBtn;
  final double textScale;
  const _DeleteSavingConfirmButtons({
    required this.deleteBtn,
    required this.keepBtn,
    required this.textScale,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
        builder: (context, constraints) {
          final stack = textScale > 1.35 || constraints.maxWidth < 260.0;
          if (stack) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                deleteBtn,
                const SizedBox(height: V3Space.gridGap),
                keepBtn,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: deleteBtn),
              const SizedBox(width: V3Space.gridGap),
              Expanded(child: keepBtn),
            ],
          );
        },
    );
  }
}
