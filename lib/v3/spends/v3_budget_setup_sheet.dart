import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../core/widgets/cove_toast.dart' show CoveToastHost;
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// Formats non-negative rupee digits with Indian grouping (`50000 -> '50,000'`,
/// `145907 -> '1,45,907'`) while typing inside [V3BudgetSetupSheet].
class _IndianBudgetInputFormatter extends TextInputFormatter {
  const _IndianBudgetInputFormatter();

  static const int _kMaxDigits = 9;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawDigits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (rawDigits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final trimmedLeading = rawDigits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final capped = trimmedLeading.length > _kMaxDigits
        ? trimmedLeading.substring(0, _kMaxDigits)
        : trimmedLeading;
    final parsed = int.tryParse(capped);
    if (parsed == null) return oldValue;
    if (parsed == 0) {
      return const TextEditingValue(
        text: '0',
        selection: TextSelection.collapsed(offset: 1),
      );
    }

    final formatted = formatCoveAmount(parsed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

double? _parseBudgetInputText(String raw) {
  final clean = raw.replaceAll(RegExp(r'[^0-9.]'), '');
  if (clean.isEmpty) return null;
  final val = double.tryParse(clean);
  return normalizeBudgetTotal(val);
}

String _formatInitialBudgetInput(double? amount) {
  final norm = normalizeBudgetTotal(amount);
  if (norm == null) return '';
  return formatCoveAmount(norm);
}

TextStyle _rowMediumStyle({required Color color}) => V3Text.rowTitle.copyWith(
      fontWeight: FontWeight.w500,
      color: color,
    );

/// Budget setup bottom sheet (`V3.2k` items 1 & 2; Figma `486:14304`
/// `Cove · Spends · Budget setup (October)` and `03-prototype/src/spends.js`
/// `SHEETS.budget`):
///
/// - Opened from `"Edit budget"` on `V3SpendsBudgetCard`, Day-one step `02`
///   (`"Set a monthly budget"`), and Category detail (`"Edit budget"` /
///   `"Set a budget"`).
/// - Edits the monthly total (`MONTHLY BUDGET`) and optional per-category
///   amounts (`BUDGET PER CATEGORY · OPTIONAL`: the eight v3 categories first
///   in `486:14304` order, then any other existing categories ordered by spend
///   count descending).
/// - Live white summary card (`TO STAY ON BUDGET` / `BY CATEGORY`) showing the
///   daily allowance, running category sum, and unallocated gap (`"A day in
///   October. ₹20,000 is free for anything else."`, or burnt `"₹X over budget."`
///   when categories exceed the monthly total).
/// - Suggests **no numbers** when unbudgeted (`"Add"` placeholder, never
///   invented defaults); offers a `"Last month’s budget · ₹..."` shortcut chip
///   only when a prior month's positive budget exists and the current draft is
///   empty.
/// - `"From your pay"` is omitted in Phase 2 (`PROMPTS-V3-PHASE2.md` Decision #2:
///   Income arrives in Phase 3).
/// - Saves strictly to the target/current month through `V3.2a`
///   ([BudgetMonthsController.setMonthBudget]), leaving past months untouched.
///   Zero or empty monthly total means `"no budget"`.
/// - Shows a `3.2s` toast (`"Budget set: ₹50,000 a month"` or `"Budget cleared"`)
///   with `Undo` restoring the exact prior state, and guards unsaved edits with
///   `"Discard this?"` ([V3DiscardConfirmSheet]).
class V3BudgetSetupSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_budget_setup_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_budget_setup_title');
  static const ValueKey<String> monthlyFieldRowKey =
      ValueKey<String>('v3_budget_setup_monthly_row');
  static const ValueKey<String> monthlyInputKey =
      ValueKey<String>('v3_budget_setup_monthly_input');
  static const ValueKey<String> lastMonthShortcutKey =
      ValueKey<String>('v3_budget_setup_last_month_shortcut');
  static const ValueKey<String> fromYourPaySectionKey =
      ValueKey<String>('v3_budget_setup_from_your_pay');
  static const ValueKey<String> repeatsRowKey =
      ValueKey<String>('v3_budget_setup_repeats_row');

  static ValueKey<String> fromYourPayOptionKey(int rupees) =>
      ValueKey<String>('v3_budget_setup_pay_option_$rupees');
  static const ValueKey<String> warnAtRowKey =
      ValueKey<String>('v3_budget_setup_warn_at_row');
  static const ValueKey<String> summaryCardKey =
      ValueKey<String>('v3_budget_setup_summary_card');
  static const ValueKey<String> dailyAllowanceKey =
      ValueKey<String>('v3_budget_setup_daily_allowance');
  static const ValueKey<String> categorySumKey =
      ValueKey<String>('v3_budget_setup_category_sum');
  static const ValueKey<String> summaryCaptionKey =
      ValueKey<String>('v3_budget_setup_summary_caption');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_budget_setup_save_button');

  static ValueKey<String> warnAtChipKey(int percent) =>
      ValueKey<String>('v3_budget_setup_warn_chip_$percent');

  static ValueKey<String> categoryRowKey(String label) =>
      ValueKey<String>('v3_budget_setup_cat_row_$label');

  static ValueKey<String> categoryInputKey(String label) =>
      ValueKey<String>('v3_budget_setup_cat_input_$label');

  /// Optional `'YYYY-MM'` month override. Defaults to the current calendar
  /// month from [homeClockNowProvider] (`V3.2k` item 1: saves to current month).
  final String? monthOverride;

  /// Optional category label to focus immediately when opened from Category
  /// detail's `"Set a budget"` or a monthly report suggestion card.
  final String? initialFocusCategoryLabel;

  /// Optional prefilled monthly total (e.g. from the monthly report's
  /// `"Set <Month> budget"` suggestion card, `V3.3g`).
  final double? initialTotalOverride;

  /// Optional prefilled per-category budget map (e.g. from the monthly report's
  /// `"Set <Month> budget"` suggestion card, `V3.3g`).
  final Map<String, double>? initialCategoriesOverride;

  /// Optional host context used to locate [V3ToastHost] above the sheet route.
  final BuildContext? hostContext;

  const V3BudgetSetupSheet({
    super.key,
    this.monthOverride,
    this.initialFocusCategoryLabel,
    this.initialTotalOverride,
    this.initialCategoriesOverride,
    this.hostContext,
  });

  /// Opens [V3BudgetSetupSheet] inside [V3Sheet.show] and resolves to `true`
  /// when saved (`false` when dismissed).
  static Future<bool> show({
    required BuildContext context,
    String? monthOverride,
    String? initialFocusCategoryLabel,
    double? initialTotalOverride,
    Map<String, double>? initialCategoriesOverride,
  }) async {
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Close budget setup',
      builder: (_) => V3BudgetSetupSheet(
        monthOverride: monthOverride,
        initialFocusCategoryLabel: initialFocusCategoryLabel,
        initialTotalOverride: initialTotalOverride,
        initialCategoriesOverride: initialCategoriesOverride,
        hostContext: context,
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3BudgetSetupSheet> createState() => _V3BudgetSetupSheetState();
}

class _V3BudgetSetupSheetState extends ConsumerState<V3BudgetSetupSheet> {
  late final String _targetMonth;
  late final double? _initialTotal;
  late final Map<String, double> _initialCategories;
  late final int _initialWarnAtPercent;

  late final TextEditingController _monthlyController;
  late final FocusNode _monthlyFocusNode;

  final Map<String, TextEditingController> _catControllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _catFocusNodes = <String, FocusNode>{};

  double? _draftTotal;
  late Map<String, double> _draftCategories;
  late int _draftWarnAtPercent;
  String? _editingCategoryLabel;
  bool _warnPickerExpanded = false;
  bool _discardDialogOpen = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(homeClockNowProvider);
    final rawMonth = widget.monthOverride;
    _targetMonth = (rawMonth != null && isValidBudgetMonthKey(rawMonth))
        ? rawMonth
        : formatBudgetMonthKey(now);

    final initialBudget = ref.read(v3BudgetForMonthProvider(_targetMonth));
    _initialTotal = initialBudget.effectiveTotal;
    _initialCategories = _canonicalizeCategoryMap(initialBudget);
    _initialWarnAtPercent = ref.read(v3BudgetWarnAtPercentProvider);

    _draftTotal = widget.initialTotalOverride != null
        ? normalizeBudgetTotal(widget.initialTotalOverride)
        : _initialTotal;
    if (widget.initialCategoriesOverride != null) {
      final overridden = <String, double>{};
      for (final entry in widget.initialCategoriesOverride!.entries) {
        final norm = normalizeBudgetTotal(entry.value);
        if (norm == null) continue;
        overridden[resolveSpendCategoryLabel(entry.key)] = norm;
      }
      _draftCategories = overridden;
    } else {
      _draftCategories = Map<String, double>.from(_initialCategories);
    }
    _draftWarnAtPercent = _initialWarnAtPercent;

    _monthlyController = TextEditingController(
      text: _formatInitialBudgetInput(_draftTotal),
    );
    _monthlyFocusNode = FocusNode()
      ..addListener(() {
        if (mounted) setState(() {});
      });

    final initialFocusCat = widget.initialFocusCategoryLabel?.trim();
    if (initialFocusCat != null && initialFocusCat.isNotEmpty) {
      final resolved = resolveSpendCategoryLabel(initialFocusCat);
      _editingCategoryLabel = resolved;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusNodeForCategory(resolved).requestFocus();
      });
    }
  }

  Map<String, double> _canonicalizeCategoryMap(MonthBudget budget) {
    final result = <String, double>{};
    for (final entry in budget.categories.entries) {
      final norm = normalizeBudgetTotal(entry.value);
      if (norm == null) continue;
      final label = resolveSpendCategoryLabel(entry.key);
      result[label] = norm;
    }
    return result;
  }

  TextEditingController _controllerForCategory(String label) {
    return _catControllers.putIfAbsent(
      label,
      () => TextEditingController(
        text: _formatInitialBudgetInput(_draftCategories[label]),
      ),
    );
  }

  FocusNode _focusNodeForCategory(String label) {
    return _catFocusNodes.putIfAbsent(label, () {
      final node = FocusNode();
      node.addListener(() {
        if (!mounted) return;
        if (!node.hasFocus && _editingCategoryLabel == label) {
          setState(() {
            _editingCategoryLabel = null;
          });
        } else {
          setState(() {});
        }
      });
      return node;
    });
  }

  @override
  void dispose() {
    _monthlyController.dispose();
    _monthlyFocusNode.dispose();
    for (final c in _catControllers.values) {
      c.dispose();
    }
    for (final n in _catFocusNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  bool get _hasUnsavedChanges {
    if (normalizeBudgetTotal(_draftTotal) !=
        normalizeBudgetTotal(_initialTotal)) {
      return true;
    }
    if (encodeBudgetCategoryMap(_draftCategories) !=
        encodeBudgetCategoryMap(_initialCategories)) {
      return true;
    }
    if (_draftWarnAtPercent != _initialWarnAtPercent) {
      return true;
    }
    return false;
  }

  Future<void> _requestClose() async {
    if (_discardDialogOpen || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();

    if (!_hasUnsavedChanges) {
      if (mounted) Navigator.of(context).pop(false);
      return;
    }

    _discardDialogOpen = true;
    final shouldDiscard = await V3DiscardConfirmSheet.show(context);
    _discardDialogOpen = false;
    if (shouldDiscard && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  void _handleMonthlyChanged(String value) {
    setState(() {
      _draftTotal = _parseBudgetInputText(value);
    });
  }

  void _handleCategoryChanged(String label, String value) {
    final parsed = _parseBudgetInputText(value);
    setState(() {
      if (parsed == null) {
        _draftCategories.remove(label);
      } else {
        _draftCategories[label] = parsed;
      }
    });
  }

  void _startEditingCategory(String label) {
    final ctrl = _controllerForCategory(label);
    ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
    setState(() {
      _editingCategoryLabel = label;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNodeForCategory(label).requestFocus();
    });
  }

  void _applyLastMonthShortcut(MonthBudget prev) {
    final total = prev.effectiveTotal;
    if (total == null) return;
    final cats = _canonicalizeCategoryMap(prev);
    final formattedTotal = formatCoveAmount(total);
    _monthlyController.value = TextEditingValue(
      text: formattedTotal,
      selection: TextSelection.collapsed(offset: formattedTotal.length),
    );
    for (final entry in _catControllers.entries) {
      final val = cats[entry.key];
      final txt = _formatInitialBudgetInput(val);
      entry.value.value = TextEditingValue(
        text: txt,
        selection: TextSelection.collapsed(offset: txt.length),
      );
    }
    setState(() {
      _draftTotal = total;
      _draftCategories = Map<String, double>.from(cats);
    });
  }

  void _applyFromYourPayOption(double optionAmount) {
    FocusManager.instance.primaryFocus?.unfocus();
    final formatted = formatCoveAmount(optionAmount);
    _monthlyController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    setState(() {
      _draftTotal = normalizeBudgetTotal(optionAmount);
    });
  }

  static List<double> _computeFromYourPayOptions(double regularPay) {
    if (moneyAmountInPaise(regularPay) <= 0) return const <double>[];
    final double step = regularPay >= 50000.0
        ? 5000.0
        : (regularPay >= 10000.0 ? 1000.0 : 100.0);
    final seenPaise = <int>{};
    final result = <double>[];
    for (final pct in const <int>[10, 15, 20]) {
      final raw = regularPay * pct / 100.0;
      final rounded = (raw / step).round() * step;
      final effective = rounded > 0.0 ? rounded : raw.roundToDouble();
      final paise = moneyAmountInPaise(effective);
      if (paise > 0 && seenPaise.add(paise)) {
        result.add(paiseToRupees(paise));
      }
    }
    return List<double>.unmodifiable(result);
  }

  Widget _buildFromYourPaySection(BuildContext context, PayPlan payPlan) {
    if (!payPlan.hasRegularPay) return const SizedBox.shrink();

    final leftAfterCommitments = payPlan.regularPay -
        payPlan.bills -
        payPlan.loans -
        payPlan.savings -
        payPlan.extraAllocatedPerMonth;
    final leftPaise = moneyAmountInPaise(leftAfterCommitments);
    final options = leftPaise > 0
        ? _computeFromYourPayOptions(payPlan.regularPay)
        : const <double>[];
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final normalizedDraft = normalizeBudgetTotal(_draftTotal);

    final subtitleText = leftPaise > 0
        ? '${formatCoveCurrency(leftAfterCommitments, '₹', compact: false)} is left after bills, loans and savings. Pick a budget. Save the rest.'
        : 'Bills and loans already use your regular pay.';

    return Column(
      key: V3BudgetSetupSheet.fromYourPaySectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.lg),
        Text(
          'FROM YOUR PAY',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.navPadding),
        V3InlineMonoText(
          text: subtitleText,
          proseStyle: V3Text.small.copyWith(
            color: leftPaise > 0 ? V3Colors.graphite : V3Colors.burnt,
          ),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: leftPaise > 0 ? V3Colors.graphite : V3Colors.burnt,
          ),
        ),
        if (options.isNotEmpty) ...[
          const SizedBox(height: V3Space.sm),
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0)
              const ColoredBox(
                color: V3Colors.line,
                child: SizedBox(
                  height: V3Size.hairline,
                  width: double.infinity,
                ),
              ),
            _buildFromYourPayOptionRow(
              context,
              optionAmount: options[i],
              regularPay: payPlan.regularPay,
              leftAfterCommitments: leftAfterCommitments,
              selected: normalizedDraft != null &&
                  areSameMoneyAmounts(normalizedDraft, options[i]),
              textScale: textScale,
            ),
          ],
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(
              height: V3Size.hairline,
              width: double.infinity,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFromYourPayOptionRow(
    BuildContext context, {
    required double optionAmount,
    required double regularPay,
    required double leftAfterCommitments,
    required bool selected,
    required double textScale,
  }) {
    final leftToSave = leftAfterCommitments - optionAmount;
    final leftToSavePaise = moneyAmountInPaise(leftToSave);
    final sharePct = regularPay > 0
        ? ((optionAmount / regularPay) * 100.0).round()
        : 0;
    final subline = leftToSavePaise >= 0
        ? '${formatCoveCurrency(leftToSave, '₹', compact: false)} a month left to save'
        : '${formatCoveCurrency(-leftToSave, '₹', compact: false)} over what is left';
    final sublineColor =
        leftToSavePaise >= 0 ? V3Colors.graphite : V3Colors.burnt;

    final radioCircle = Container(
      width: V3Size.avatarSmall,
      height: V3Size.avatarSmall,
      decoration: CoveShape.decoration(
        V3Radius.pill,
        color: selected ? V3Colors.good : Colors.transparent,
        side: selected
            ? BorderSide.none
            : const BorderSide(
                color: V3Colors.midMark,
                width: V3Size.hairline,
              ),
        smoothing: V3Radius.smoothing,
      ),
      child: selected
          ? Center(
              child: V3Icons.of(
                V3IconKey.tick,
                size: V3Size.chevron,
                color: V3Colors.paper,
                excludeFromSemantics: true,
              ),
            )
          : null,
    );

    final shareWidget = V3InlineMonoText(
      text: '$sharePct% of pay',
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final spokenAmount = formatCoveCurrency(optionAmount, '₹', compact: false);

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '$spokenAmount, $sharePct% of pay, $subline',
      excludeSemantics: true,
      child: GestureDetector(
        key: V3BudgetSetupSheet.fromYourPayOptionKey(optionAmount.round()),
        behavior: HitTestBehavior.opaque,
        onTap: () => _applyFromYourPayOption(optionAmount),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: CoveReflowRow(
              allowStack: textScale > 1.35,
              stackGap: V3Space.xs,
              trailingGap: V3Space.gridGap,
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  radioCircle,
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CoveAmount(
                          amount: optionAmount,
                          compact: false,
                          style: V3Text.monoAmount,
                          color: V3Colors.ink,
                        ),
                        const SizedBox(height: V3Space.xxs),
                        V3InlineMonoText(
                          text: subline,
                          proseStyle: V3Text.small.copyWith(
                            color: sublineColor,
                          ),
                          monoStyle: V3Text.monoSmall.copyWith(
                            fontWeight: FontWeight.w400,
                            color: sublineColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              trailing: shareWidget,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);

    final container = ProviderScope.containerOf(context, listen: false);
    final effectiveTotal = normalizeBudgetTotal(_draftTotal);
    // Prompt item 1: "A budget of zero or empty means 'no budget': the card
    // shows spent only and the live notes stay quiet."
    final effectiveCategories = effectiveTotal == null
        ? const <String, double>{}
        : <String, double>{
            for (final e in _draftCategories.entries)
              if (normalizeBudgetTotal(e.value) != null)
                e.key: normalizeBudgetTotal(e.value)!,
          };

    final homeId = container.read(activeHomeIdProvider);
    final existingRows = container.read(v3EffectiveBudgetMonthsProvider);
    LocalBudgetMonth? previousExplicitRow =
        existingRows.where((r) => r.month == _targetMonth).firstOrNull;
    if (previousExplicitRow == null && homeId != null && homeId.isNotEmpty) {
      try {
        final db = container.read(appDatabaseProvider);
        previousExplicitRow = await db.getBudgetMonth(homeId, _targetMonth);
      } catch (_) {
        // Fallback to provider snapshot in isolated tests without SQLite.
      }
    }
    final previousLegacyBudget =
        container.read(activeHomeProvider).value?.monthlyBudget ??
            container.read(monthlyBudgetProvider);
    final previousWarnAt = _initialWarnAtPercent;

    final hostState = (widget.hostContext != null && widget.hostContext!.mounted)
        ? V3ToastHost.maybeOf(widget.hostContext!)
        : (mounted ? V3ToastHost.maybeOf(context) : null);
    final legacyHostState =
        (widget.hostContext != null && widget.hostContext!.mounted)
            ? CoveToastHost.maybeOf(widget.hostContext!)
            : null;

    if (_draftWarnAtPercent != _initialWarnAtPercent) {
      await container
          .read(v3BudgetWarnAtPercentProvider.notifier)
          .setPercent(_draftWarnAtPercent);
    }

    await container.read(budgetMonthsControllerProvider).setMonthBudget(
          month: _targetMonth,
          total: effectiveTotal,
          categories: effectiveCategories,
        );

    if (mounted) {
      Navigator.of(context).pop(true);
    }

    final toastMessage = effectiveTotal != null
        ? 'Budget set: ₹${formatCoveAmount(effectiveTotal)} a month'
        : 'Budget cleared';

    void performUndo() {
      if (previousWarnAt != _draftWarnAtPercent) {
        container
            .read(v3BudgetWarnAtPercentProvider.notifier)
            .setPercent(previousWarnAt);
      }
      final ctrl = container.read(budgetMonthsControllerProvider);
      if (previousExplicitRow != null) {
        ctrl.setMonthBudget(
          month: _targetMonth,
          total: previousExplicitRow.total,
          categories: decodeBudgetCategoryMap(previousExplicitRow.categoryJson),
        );
      } else {
        ctrl.deleteMonthBudget(
          month: _targetMonth,
          previousLegacyMonthlyBudget: previousLegacyBudget,
          hasPreviousLegacyMonthlyBudget: true,
        );
      }
    }

    final entry = CoveToastEntry(
      message: toastMessage,
      onUndo: performUndo,
    );
    if (hostState != null && hostState.mounted) {
      hostState.show(entry);
    } else if (legacyHostState != null && legacyHostState.mounted) {
      legacyHostState.show(entry);
    }
  }

  Widget _buildMonthlyBudgetField(
    BuildContext context, {
    required MonthBudget? lastMonthShortcut,
  }) {
    final showCurrencyPrefix =
        _monthlyFocusNode.hasFocus || _monthlyController.text.isNotEmpty;
    final showLastMonthChip = normalizeBudgetTotal(_draftTotal) == null &&
        lastMonthShortcut != null &&
        lastMonthShortcut.hasTotal;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rawExtraPad = (V3Size.minTapTarget -
            V3Space.sheetTopPadding -
            (V3Space.pageMargin * textScale)) /
        2;
    final extraPad = rawExtraPad > 0.0 ? rawExtraPad : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'MONTHLY BUDGET',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.navPadding),
        GestureDetector(
          key: V3BudgetSetupSheet.monthlyFieldRowKey,
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: () => _monthlyFocusNode.requestFocus(),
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
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showCurrencyPrefix)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: V3Space.sheetTopPadding,
                      ),
                      child: ExcludeSemantics(
                        child: Text(
                          '₹',
                          style: V3Text.monoAmount
                              .copyWith(color: V3Colors.ink)
                              .resolveBold(context),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Semantics(
                      label: 'Monthly budget',
                      child: TextField(
                        key: V3BudgetSetupSheet.monthlyInputKey,
                        controller: _monthlyController,
                        focusNode: _monthlyFocusNode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: false,
                          signed: false,
                        ),
                        textInputAction: TextInputAction.done,
                        inputFormatters: const <TextInputFormatter>[
                          _IndianBudgetInputFormatter(),
                        ],
                        style: V3Text.monoAmount
                            .copyWith(color: V3Colors.ink)
                            .resolveBold(context),
                        cursorColor: V3Colors.burnt,
                        decoration: InputDecoration(
                          isDense: textScale > 1.0,
                          isCollapsed: textScale <= 1.0,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.only(
                            top: extraPad,
                            bottom: V3Space.sheetTopPadding + extraPad,
                          ),
                          hintText: showCurrencyPrefix ? '0' : 'Add',
                          hintStyle: (showCurrencyPrefix
                                  ? V3Text.monoAmount.copyWith(
                                      color: V3Colors.midText,
                                    )
                                  : _rowMediumStyle(color: V3Colors.midText))
                              .resolveBold(context),
                        ),
                        onChanged: _handleMonthlyChanged,
                      ),
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  Padding(
                    padding: const EdgeInsets.only(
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
            ),
          ),
        ),
        if (showLastMonthChip) ...[
          const SizedBox(height: V3Space.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: _V3ShortcutPill(
              key: V3BudgetSetupSheet.lastMonthShortcutKey,
              label:
                  'Last month’s budget · ₹${formatCoveAmount(lastMonthShortcut.effectiveTotal!)}',
              onTap: () => _applyLastMonthShortcut(lastMonthShortcut),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRepeatsSection(BuildContext context) {
    return Column(
      key: V3BudgetSetupSheet.repeatsRowKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: V3Space.xs,
            bottom: V3Space.xs,
          ),
          child: CoveReflowRow(
            allowStack: true,
            trailingGap: V3Space.sm,
            stackGap: V3Space.xxs,
            body: Text(
              'Repeats',
              style: _rowMediumStyle(color: V3Colors.ink).resolveBold(context),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Every month',
                  style: _rowMediumStyle(color: V3Colors.graphite)
                      .resolveBold(context),
                ),
                const SizedBox(width: V3Space.xs),
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
        ),
        V3InlineMonoText(
          text: 'Starts on the 1st. Leftover doesn’t carry over.',
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
  }

  Widget _buildWarnAtSection(BuildContext context) {
    final rowShape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            button: true,
            label: 'Warn me at $_draftWarnAtPercent% spent',
            child: Material(
              color: Colors.transparent,
              shape: rowShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: V3BudgetSetupSheet.warnAtRowKey,
                customBorder: rowShape,
                onTap: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => _warnPickerExpanded = !_warnPickerExpanded);
                },
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: V3Size.rowMinHeight),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: V3Space.gridGap),
                    child: CoveReflowRow(
                      allowStack: true,
                      trailingGap: V3Space.sm,
                      stackGap: V3Space.xxs,
                      body: Text(
                        'Warn me at',
                        style: _rowMediumStyle(color: V3Colors.ink)
                            .resolveBold(context),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          V3InlineMonoText(
                            text: '$_draftWarnAtPercent% spent',
                            proseStyle:
                                _rowMediumStyle(color: V3Colors.graphite)
                                    .resolveBold(context),
                            monoStyle: V3Text.monoAmount
                                .copyWith(color: V3Colors.graphite)
                                .resolveBold(context),
                          ),
                          const SizedBox(width: V3Space.xs),
                          V3Icons.of(
                            _warnPickerExpanded
                                ? V3IconKey.chevronDown
                                : V3IconKey.chevronRight,
                            size: V3Size.addHeaderChevron,
                            color: V3Colors.graphite,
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
          if (_warnPickerExpanded)
            Padding(
              padding: const EdgeInsets.only(bottom: V3Space.gridGap),
              child: Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.sm,
                children: [
                  for (final pct in kBudgetWarnAtPercentOptions)
                    _V3WarnPercentChip(
                      key: V3BudgetSetupSheet.warnAtChipKey(pct),
                      percent: pct,
                      selected: _draftWarnAtPercent == pct,
                      onTap: () => setState(() => _draftWarnAtPercent = pct),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, BudgetSetupSummary summary) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackColumns =
        textScale > 1.35 || MediaQuery.sizeOf(context).width < 340.0;

    final leftCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TO STAY ON BUDGET',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.navPadding),
        CoveAmount(
          key: V3BudgetSetupSheet.dailyAllowanceKey,
          amount: summary.dailyAllowance.toDouble(),
          style: V3Text.monoCard,
          color: V3Colors.ink,
        ),
      ],
    );

    final rightCol = Column(
      crossAxisAlignment:
          stackColumns ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          'BY CATEGORY',
          textAlign: stackColumns ? TextAlign.start : TextAlign.end,
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.navPadding),
        CoveAmount(
          key: V3BudgetSetupSheet.categorySumKey,
          amount: summary.categorySum,
          style: V3Text.monoCard,
          color: summary.isOverAllocated ? V3Colors.burnt : V3Colors.ink,
          textAlign: stackColumns ? TextAlign.start : TextAlign.end,
        ),
      ],
    );

    final proseLeadStyle =
        V3Text.small.copyWith(color: V3Colors.graphite).resolveBold(context);
    final gapColor =
        summary.isOverAllocated ? V3Colors.burnt : V3Colors.graphite;
    final proseGapStyle = V3Text.small
        .copyWith(
          color: gapColor,
          fontWeight:
              summary.isOverAllocated ? FontWeight.w600 : FontWeight.w500,
        )
        .resolveBold(context);
    final monoGapStyle = V3Text.monoSmall
        .copyWith(
          fontWeight: FontWeight.w400,
          color: gapColor,
        )
        .resolveBold(context);

    return DecoratedBox(
      key: V3BudgetSetupSheet.summaryCardKey,
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stackColumns) ...[
              leftCol,
              const SizedBox(height: V3Space.gridGap),
              rightCol,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: leftCol),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(child: rightCol),
                ],
              ),
            const SizedBox(height: V3Space.sm),
            Text.rich(
              key: V3BudgetSetupSheet.summaryCaptionKey,
              TextSpan(
                style: proseLeadStyle,
                children: [
                  TextSpan(
                    text: summary.captionLead,
                    style: proseLeadStyle,
                  ),
                  if (summary.captionGapText != null)
                    TextSpan(
                      style: proseGapStyle,
                      children: V3InlineMonoText.buildSpans(
                        input: summary.captionGapText!,
                        prose: proseGapStyle,
                        mono: monoGapStyle,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryRow(
    BuildContext context, {
    required V3SpendCategoryOption option,
    required bool showTopDivider,
  }) {
    final label = option.label;
    final isEditing = _editingCategoryLabel == label;
    final currentAmount = _draftCategories[label];
    final hasAmount = currentAmount != null && currentAmount > 0.0;

    final Widget trailing;
    if (isEditing) {
      final ctrl = _controllerForCategory(label);
      final focus = _focusNodeForCategory(label);
      trailing = SizedBox(
        width: V3Size.illustrationMedium,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Text(
                '₹',
                style: V3Text.monoAmount
                    .copyWith(color: V3Colors.ink)
                    .resolveBold(context),
              ),
            ),
            Expanded(
              child: Semantics(
                label: '$label budget',
                child: TextField(
                  key: V3BudgetSetupSheet.categoryInputKey(label),
                  controller: ctrl,
                  focusNode: focus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: false,
                    signed: false,
                  ),
                  textInputAction: TextInputAction.done,
                  textAlign: TextAlign.end,
                  inputFormatters: const <TextInputFormatter>[
                    _IndianBudgetInputFormatter(),
                  ],
                  style: V3Text.monoAmount
                      .copyWith(color: V3Colors.ink)
                      .resolveBold(context),
                  cursorColor: V3Colors.burnt,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: V3Space.cardPadding,
                    ),
                    hintText: '0',
                    hintStyle: V3Text.monoAmount
                        .copyWith(color: V3Colors.midText)
                        .resolveBold(context),
                  ),
                  onChanged: (val) => _handleCategoryChanged(label, val),
                  onSubmitted: (_) => focus.unfocus(),
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasAmount)
            CoveAmount(
              amount: currentAmount,
              style: V3Text.monoAmount,
              color: V3Colors.graphite,
            )
          else
            Text(
              'Add',
              style: _rowMediumStyle(color: V3Colors.midText)
                  .resolveBold(context),
            ),
          const SizedBox(width: V3Space.xs),
          V3Icons.of(
            V3IconKey.chevronRight,
            size: V3Size.addHeaderChevron,
            color: hasAmount ? V3Colors.graphite : V3Colors.midMark,
            excludeFromSemantics: true,
          ),
        ],
      );
    }

    final semanticLabel = hasAmount
        ? '$label budget, ₹${formatCoveAmount(currentAmount)}'
        : 'Add $label budget';

    return DecoratedBox(
      decoration: BoxDecoration(
        border: showTopDivider
            ? const Border(
                top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              )
            : null,
      ),
      child: Semantics(
        container: true,
        button: !isEditing,
        label: isEditing ? null : semanticLabel,
        child: GestureDetector(
          key: V3BudgetSetupSheet.categoryRowKey(label),
          behavior: HitTestBehavior.opaque,
          onTap: isEditing ? null : () => _startEditingCategory(label),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: CoveReflowRow(
                allowStack: true,
                trailingGap: V3Space.gridGap,
                stackGap: V3Space.xs,
                body: Text(
                  label,
                  style:
                      _rowMediumStyle(color: V3Colors.ink).resolveBold(context),
                ),
                trailing: trailing,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parsedMonth = parseSpendMonthKey(_targetMonth);
    final monthName = fullSpendMonthName(parsedMonth.month);
    final categories = visibleV3Categories(
      ref.watch(v3CategoriesProvider),
      keep: _draftCategories.keys,
    );
    final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
    final lastMonthShortcut = resolveLastMonthBudgetShortcut(
      month: _targetMonth,
      budgetRows: budgetRows,
    );
    final payPlan = ref.watch(v3PayPlanForMonthProvider(_targetMonth));
    final summary = computeBudgetSetupSummary(
      month: _targetMonth,
      draftTotal: _draftTotal,
      draftCategories: _draftCategories,
    );

    final sheet = V3Sheet(
      key: V3BudgetSetupSheet.sheetKey,
      onDismiss: _requestClose,
      topBar: const Align(
        alignment: Alignment.centerLeft,
        child: V3PrimaryIcon(
          icon: V3PrimaryIconKey.budget,
          size: V3Size.primaryIcon,
          excludeFromSemantics: true,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.md),
          Semantics(
            header: true,
            child: Text(
              '$monthName budget',
              key: V3BudgetSetupSheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          Text(
            'Set it once. Cove warns you before it runs out.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xl),
          _buildMonthlyBudgetField(
            context,
            lastMonthShortcut: lastMonthShortcut,
          ),
          _buildFromYourPaySection(context, payPlan),
          SizedBox(
            height: payPlan.hasRegularPay ? V3Space.gridGap : V3Space.lg,
          ),
          _buildRepeatsSection(context),
          const SizedBox(height: V3Space.gridGap),
          _buildWarnAtSection(context),
          const SizedBox(height: V3Space.md),
          _buildSummaryCard(context, summary),
          const SizedBox(height: V3Space.xl),
          Text(
            'BUDGET PER CATEGORY · OPTIONAL',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          for (var i = 0; i < categories.length; i++)
            _buildCategoryRow(
              context,
              option: categories[i],
              showTopDivider: i > 0,
            ),
          const SizedBox(height: V3Space.xl),
          V3Button.primary(
            key: V3BudgetSetupSheet.saveButtonKey,
            label: 'Save budget',
            expand: true,
            onPressed: _saving ? null : _handleSave,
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

class _V3ShortcutPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _V3ShortcutPill({
    super.key,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.chip,
      side: const BorderSide(color: V3Colors.midMark, width: V3Size.hairline),
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1.0,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: V3Colors.paper,
                shape: shape,
              ),
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(minHeight: V3Size.chipHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.cardPadding,
                    vertical: V3Space.navPadding,
                  ),
                  child: V3InlineMonoText(
                    text: label,
                    proseStyle: V3Text.pill
                        .copyWith(color: V3Colors.ink)
                        .resolveBold(context),
                    monoStyle: V3Text.monoRow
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
      ),
    );
  }
}

class _V3WarnPercentChip extends StatelessWidget {
  final int percent;
  final bool selected;
  final VoidCallback onTap;

  const _V3WarnPercentChip({
    super.key,
    required this.percent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected ? V3Colors.ink : V3Colors.paper;
    final fg = selected ? V3Colors.paper : V3Colors.ink;
    final shape = CoveShape.border(
      V3Radius.chip,
      side: selected
          ? BorderSide.none
          : const BorderSide(color: V3Colors.midMark, width: V3Size.hairline),
      smoothing: V3Radius.smoothing,
    );
    final label = '$percent% spent';

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: bg,
                shape: shape,
              ),
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(minHeight: V3Size.chipHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.cardPadding,
                    vertical: V3Space.navPadding,
                  ),
                  child: V3InlineMonoText(
                    text: label,
                    proseStyle: V3Text.pill
                        .copyWith(color: fg)
                        .resolveBold(context),
                    monoStyle: V3Text.monoRow
                        .copyWith(
                          fontWeight: FontWeight.w400,
                          color: fg,
                        )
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
