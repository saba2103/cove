import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/add/add_draft.dart';
import '../../features/add/add_flow.dart';
import '../../sync/db/app_database.dart';
import '../home/v3_home_data.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_keypad.dart';
import '../widgets/v3_primary_icons.dart';
import '../widgets/v3_section.dart';
import '../widgets/v3_sheet.dart';
import '../widgets/v3_toast.dart';
import 'v3_add_again_spend_sheet.dart';
import 'v3_add_sheet_frame.dart';
import 'v3_inline_mono_text.dart';

/// Maximum number of deduplicated recent spends shown under `"Add again"` on
/// the `+` picker sheet (`486:11898`).
const int kMaxPickerAddAgainSpends = 3;

/// The four top-level types on the v3 `+` picker (`486:11898` `Cove · Add · Picker`).
enum V3AddType {
  spend(
    tileLabel: 'Spend',
    headerTitle: 'New spend',
    primaryIcon: V3PrimaryIconKey.spend,
  ),
  saving(
    tileLabel: 'Saving',
    headerTitle: 'New saving',
    primaryIcon: V3PrimaryIconKey.savings,
  ),
  plan(
    tileLabel: 'Plan',
    headerTitle: 'New plan',
    primaryIcon: V3PrimaryIconKey.plan,
  ),
  todo(
    tileLabel: 'To-do',
    headerTitle: 'New to-do',
    primaryIcon: V3PrimaryIconKey.todo,
  );

  final String tileLabel;
  final String headerTitle;
  final V3PrimaryIconKey primaryIcon;

  const V3AddType({
    required this.tileLabel,
    required this.headerTitle,
    required this.primaryIcon,
  });

  ValueKey<String> get tileKey =>
      ValueKey<String>('v3_add_picker_tile_$name');
}

/// Pure `+` picker sheet (`486:11898` `Cove · Add · Picker`):
/// - `V3Sheet` (`24dp` top squircle, `36×4dp` drag handle).
/// - Heading: `"What are you adding?"` ([V3Text.sheetTitle]).
/// - Four white `120dp` `r14` squircle tiles (`Spend`, `Saving`, `Plan`, `To-do`)
///   with `54×54dp` isometric primary icons (reflowing cleanly to 2×2 at large
///   text scales).
/// - `"Add again"` section ([V3Section] + recent repeatable spends from
///   [v3RepeatableSpendsProvider], hidden when empty on Day one).
class V3AddPickerSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_picker_sheet');

  final ValueChanged<V3AddType> onSelectType;
  final ValueChanged<LocalExpense> onSelectRepeatSpend;
  final VoidCallback? onDismiss;

  const V3AddPickerSheet({
    super.key,
    required this.onSelectType,
    required this.onSelectRepeatSpend,
    this.onDismiss,
  });

  static ValueKey<String> repeatRowKey(String expenseId) =>
      ValueKey<String>('v3_add_again_row_$expenseId');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repeatable = ref.watch(v3RepeatableSpendsProvider);
    final visibleRepeats = repeatable.length > kMaxPickerAddAgainSpends
        ? repeatable.sublist(0, kMaxPickerAddAgainSpends)
        : repeatable;
    final header = ref.watch(v3HomeHeaderProvider);

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final useTwoByTwo =
        textScale >= 1.35 || (viewportWidth / textScale) < 280.0;

    return V3Sheet(
      key: sheetKey,
      onDismiss: onDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'What are you adding?',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.pickerGap),
          if (useTwoByTwo) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _V3AddPickerTile(
                    type: V3AddType.spend,
                    onTap: () => onSelectType(V3AddType.spend),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: _V3AddPickerTile(
                    type: V3AddType.saving,
                    onTap: () => onSelectType(V3AddType.saving),
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _V3AddPickerTile(
                    type: V3AddType.plan,
                    onTap: () => onSelectType(V3AddType.plan),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: _V3AddPickerTile(
                    type: V3AddType.todo,
                    onTap: () => onSelectType(V3AddType.todo),
                  ),
                ),
              ],
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < V3AddType.values.length; i++) ...[
                  if (i > 0) const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: _V3AddPickerTile(
                      type: V3AddType.values[i],
                      onTap: () => onSelectType(V3AddType.values[i]),
                    ),
                  ),
                ],
              ],
            ),
          if (visibleRepeats.isNotEmpty) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            V3Section(
              label: 'Add again',
              readout: '${visibleRepeats.length}',
            ),
            for (var i = 0; i < visibleRepeats.length; i++)
              _V3AddAgainPickerRow(
                key: repeatRowKey(visibleRepeats[i].id),
                expense: visibleRepeats[i],
                header: header,
                showSeparator: i < visibleRepeats.length - 1,
                onTap: () => onSelectRepeatSpend(visibleRepeats[i]),
              ),
          ],
        ],
      ),
    );
  }
}

class _V3AddPickerTile extends StatelessWidget {
  final V3AddType type;
  final VoidCallback onTap;

  const _V3AddPickerTile({
    required this.type,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      label: type.tileLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.pickerTileHeight,
        ),
        child: Material(
          color: V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: type.tileKey,
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.xs,
                vertical: V3Space.md,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3PrimaryIcon(
                    icon: type.primaryIcon,
                    size: V3Size.pickerTileIcon,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: V3Space.sheetTopPadding),
                  Text(
                    type.tileLabel,
                    textAlign: TextAlign.center,
                    style: V3Text.pill.copyWith(color: V3Colors.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3AddAgainPickerRow extends StatelessWidget {
  final LocalExpense expense;
  final V3HomeHeaderData header;
  final bool showSeparator;
  final VoidCallback onTap;

  const _V3AddAgainPickerRow({
    super.key,
    required this.expense,
    required this.header,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final meta = formatV3SpendRepeatMeta(expense, header: header);
    final lastFormatted = formatCoveAmount(expense.amount);
    final lastText = 'Last ₹$lastFormatted';

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          expense.title,
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: meta,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final trailing = V3InlineMonoText(
      text: lastText,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Align(
              alignment: Alignment.centerLeft,
              child: CoveReflowRow(
                leading: const V3Icon(
                  icon: V3IconKey.repeat,
                  size: V3Space.pageMargin,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
                leadingGap: V3Space.gridGap,
                trailingGap: V3Space.gridGap,
                stackGap: V3Space.xs,
                allowStack: textScale > 1.25,
                body: body,
                trailing: trailing,
              ),
            ),
          ),
        ),
        if (showSeparator)
          Container(
            height: V3Size.hairline,
            color: V3Colors.line,
          ),
      ],
    );

    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      label: '${expense.title}, $meta, $lastText',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}

/// Step 1 shell for `"New spend · 1/2"` (`V3.2c` item 2; expanded in `V3.2d`
/// with category chips, ₹1 crore shake, and live budget notes).
class V3AddSpendStep1Shell extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_spend_step1_shell');
  static const ValueKey<String> nextButtonKey =
      ValueKey<String>('v3_add_spend_next_button');

  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final String initialRawAmount;

  const V3AddSpendStep1Shell({
    super.key,
    this.onBack,
    this.onClose,
    this.initialRawAmount = '',
  });

  @override
  State<V3AddSpendStep1Shell> createState() => _V3AddSpendStep1ShellState();
}

class _V3AddSpendStep1ShellState extends State<V3AddSpendStep1Shell> {
  late String _rawAmount;

  @override
  void initState() {
    super.initState();
    _rawAmount = widget.initialRawAmount;
  }

  double get _amount => parseV3KeypadAmount(_rawAmount);

  void _handleDigit(int digit) {
    final result = applyV3KeypadDigit(_rawAmount, digit);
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

  @override
  Widget build(BuildContext context) {
    return V3AddSheetFrame(
      key: V3AddSpendStep1Shell.sheetKey,
      typeIcon: V3PrimaryIconKey.spend,
      headerTitle: 'New spend',
      stepLabel: '1/2',
      hasUnsavedInput: _rawAmount.isNotEmpty,
      onBack: widget.onBack,
      onCloseConfirmed: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'How much?',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3KeypadAmountReadout(rawAmount: _rawAmount),
          const SizedBox(height: V3Space.md),
          V3Keypad(
            onDigit: _handleDigit,
            onDecimalPoint: _handleDecimal,
            onBackspace: _handleBackspace,
            onClearAll: _handleClearAll,
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.primary(
            key: V3AddSpendStep1Shell.nextButtonKey,
            label: 'Next',
            expand: true,
            onPressed: _amount > 0.0 ? () {} : null,
          ),
        ],
      ),
    );
  }
}

/// Hosts the existing v2 [AddFlow] (`Saving` -> `commitment`, `Plan` -> `event`,
/// `To-do` -> `task`) inside [V3AddSheetFrame] until their respective v3 phases
/// (`V3.2c` item 1).
class V3LegacyAddFlowSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_legacy_add_flow_sheet');

  final V3AddType type;
  final DateTime? anchor;
  final VoidCallback? onBackToPicker;
  final VoidCallback? onClose;

  const V3LegacyAddFlowSheet({
    super.key,
    required this.type,
    this.anchor,
    this.onBackToPicker,
    this.onClose,
  });

  static AddKind legacyKindFor(V3AddType type) {
    return switch (type) {
      V3AddType.saving => AddKind.commitment,
      V3AddType.plan => AddKind.event,
      V3AddType.todo => AddKind.task,
      V3AddType.spend => AddKind.expense,
    };
  }

  @override
  State<V3LegacyAddFlowSheet> createState() => _V3LegacyAddFlowSheetState();
}

class _V3LegacyAddFlowSheetState extends State<V3LegacyAddFlowSheet> {
  final V3EmbeddedAddFlowController _embeddedController =
      V3EmbeddedAddFlowController();
  bool _isDirty = false;
  int _stepNumber = 1;
  int _totalSteps = 1;
  bool _canStepBackInside = false;

  void _handleEmbeddedState({
    required bool isDirty,
    required int stepNumber,
    required int totalSteps,
    required bool canStepBackInside,
  }) {
    if (_isDirty == isDirty &&
        _stepNumber == stepNumber &&
        _totalSteps == totalSteps &&
        _canStepBackInside == canStepBackInside) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _isDirty = isDirty;
        _stepNumber = stepNumber;
        _totalSteps = totalSteps;
        _canStepBackInside = canStepBackInside;
      });
    });
  }

  void _handleHeaderBack() {
    if (_canStepBackInside && _embeddedController.goBack()) {
      return;
    }
    if (widget.onBackToPicker != null) {
      widget.onBackToPicker!();
    } else if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stepReadout =
        _totalSteps > 1 ? '$_stepNumber/$_totalSteps' : null;

    return V3AddSheetFrame(
      key: V3LegacyAddFlowSheet.sheetKey,
      typeIcon: widget.type.primaryIcon,
      headerTitle: widget.type.headerTitle,
      stepLabel: stepReadout,
      hasUnsavedInput: _isDirty,
      onBack: _handleHeaderBack,
      onTryStepBack: () =>
          _canStepBackInside && _embeddedController.goBack(),
      onCloseConfirmed: widget.onClose,
      child: AddFlow(
        initialKind: V3LegacyAddFlowSheet.legacyKindFor(widget.type),
        anchor: widget.anchor,
        embeddedInV3Frame: true,
        embeddedController: _embeddedController,
        onEmbeddedBackFromRoot: widget.onBackToPicker,
        onEmbeddedStateChanged: _handleEmbeddedState,
      ),
    );
  }
}

enum _V3AddRoutePage {
  picker,
  spendStep1,
  addAgainSpend,
  legacyV2,
}

/// Top-level v3 `+` modal sheet flow (`V3.2c`) replacing `AddFlow.show` when
/// `v3ShellProvider` is `true`.
class V3AddFlow extends StatefulWidget {
  static const ValueKey<String> flowKey = ValueKey<String>('v3_add_flow');

  final DateTime? anchor;
  final V3AddType? initialType;
  final LocalExpense? initialRepeatExpense;
  final V3ToastHostState? toastHost;

  const V3AddFlow({
    super.key,
    this.anchor,
    this.initialType,
    this.initialRepeatExpense,
    this.toastHost,
  });

  /// Presents the v3 `+` picker (or an initial destination) over [V3Colors.scrim].
  static Future<String?> show(
    BuildContext context, {
    DateTime? anchor,
    V3AddType? initialType,
    LocalExpense? initialRepeatExpense,
  }) {
    final capturedToastHost = V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss sheet',
      builder: (dialogContext) => V3AddFlow(
        key: flowKey,
        anchor: anchor,
        initialType: initialType,
        initialRepeatExpense: initialRepeatExpense,
        toastHost: capturedToastHost,
      ),
    );
  }

  @override
  State<V3AddFlow> createState() => _V3AddFlowState();
}

class _V3AddFlowState extends State<V3AddFlow> {
  late _V3AddRoutePage _page;
  V3AddType? _selectedType;
  LocalExpense? _repeatExpense;

  @override
  void initState() {
    super.initState();
    if (widget.initialRepeatExpense != null) {
      _page = _V3AddRoutePage.addAgainSpend;
      _repeatExpense = widget.initialRepeatExpense;
    } else if (widget.initialType != null) {
      _selectedType = widget.initialType;
      _page = widget.initialType == V3AddType.spend
          ? _V3AddRoutePage.spendStep1
          : _V3AddRoutePage.legacyV2;
    } else {
      _page = _V3AddRoutePage.picker;
    }
  }

  bool get _openedAtPicker =>
      widget.initialType == null && widget.initialRepeatExpense == null;

  void _returnToPicker() {
    setState(() {
      _page = _V3AddRoutePage.picker;
      _selectedType = null;
      _repeatExpense = null;
    });
  }

  void _selectType(V3AddType type) {
    setState(() {
      _selectedType = type;
      _page = type == V3AddType.spend
          ? _V3AddRoutePage.spendStep1
          : _V3AddRoutePage.legacyV2;
    });
  }

  void _selectRepeatSpend(LocalExpense expense) {
    setState(() {
      _repeatExpense = expense;
      _page = _V3AddRoutePage.addAgainSpend;
    });
  }

  void _closeDialog([String? result]) {
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    switch (_page) {
      case _V3AddRoutePage.picker:
        return V3AddPickerSheet(
          onSelectType: _selectType,
          onSelectRepeatSpend: _selectRepeatSpend,
          onDismiss: _closeDialog,
        );
      case _V3AddRoutePage.spendStep1:
        return V3AddSpendStep1Shell(
          onBack: _openedAtPicker ? _returnToPicker : null,
          onClose: _closeDialog,
        );
      case _V3AddRoutePage.addAgainSpend:
        return V3AddAgainSpendSheet(
          sourceExpense: _repeatExpense!,
          onBack: _openedAtPicker ? _returnToPicker : null,
          onClose: _closeDialog,
          toastHost: widget.toastHost,
        );
      case _V3AddRoutePage.legacyV2:
        return V3LegacyAddFlowSheet(
          type: _selectedType!,
          anchor: widget.anchor,
          onBackToPicker: _openedAtPicker ? _returnToPicker : null,
          onClose: _closeDialog,
        );
    }
  }
}
