import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/cove_reflow_row.dart';
import '../home/home_headline.dart';
import '../money/money_providers.dart';
import '../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../spends/budget_months.dart';
import '../spends/spend_category_guess.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_keypad.dart';
import '../widgets/v3_primary_icons.dart';
import 'v3_add_sheet_frame.dart';
import 'v3_inline_mono_text.dart';
import 'v3_spend_category_tiles.dart';

/// Validated Step 1 Spend draft passed to Step 2 (`V3.2d` -> `V3.2e`).
@immutable
class V3SpendStep1Draft {
  /// Raw keypad buffer (`'842'`, `'842.50'`, `'12420'`).
  final String rawAmount;

  /// Positive rupee-and-paise amount (`> 0` and `<= ₹1 crore`).
  final double amount;

  /// Chosen category label (`'Groceries'`, `'Gifts'`, `'Entertainment'`, ...).
  final String category;

  /// What was it? (change 20): the spend's name, `''` when left blank.
  final String name;

  const V3SpendStep1Draft({
    required this.rawAmount,
    required this.amount,
    required this.category,
    this.name = '',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SpendStep1Draft &&
          rawAmount == other.rawAmount &&
          areSameSpendAmounts(amount, other.amount) &&
          category == other.category &&
          name == other.name;

  @override
  int get hashCode =>
      Object.hash(rawAmount, spendAmountInPaise(amount), category, name);
}

/// Step 1 (`"How much?"`) of the v3 Add a spend flow (`V3.2d`, V3.16d;
/// Figma 692:18504, change 20; `wave6.js`):
///
/// 1. `64dp` `SpaceMonoCove` amount readout from the 50-high keypad.
/// 2. The live note ([resolveAddSpendHint]): over budget (692:17093), the
///    category over its budget (692:17156), or a big spend, a small pause
///    (692:18941); then `"Money left"`.
/// 3. `WHAT WAS IT?`: the name field. As it is typed Cove guesses the
///    category (PROPOSED order, p16a item 4): the last spend with that name,
///    words it knows, else the time of day. Tapping a category stops it.
/// 4. `CATEGORY`: the five most used this month in a 3 x 2 grid with
///    `More ›` ([V3SpendCategoryMoreSheet]); a guess outside the five takes
///    the fifth square.
/// 5. Primary `burnt` `"Next"`, disabled until `amount > 0` and a category.
/// 6. Rule 6 via [V3AddSheetFrame]: closing with something typed asks
///    `"Discard this?"`.
class V3AddSpendStep1Sheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_spend_step1_sheet');
  static const ValueKey<String> liveNoteKey =
      ValueKey<String>('v3_add_spend_live_note');
  static const ValueKey<String> moneyLeftRowKey =
      ValueKey<String>('v3_add_spend_money_left_row');
  static const ValueKey<String> moneyLeftValueKey =
      ValueKey<String>('v3_add_spend_money_left_value');
  static const ValueKey<String> categoryGridKey =
      ValueKey<String>('v3_add_spend_category_grid');
  static const ValueKey<String> moreTileKey =
      ValueKey<String>('v3_add_spend_category_more');
  static const ValueKey<String> guessLineKey =
      ValueKey<String>('v3_add_spend_category_guess_line');
  static const ValueKey<String> nameFieldKey =
      ValueKey<String>('v3_add_spend_name_field');
  static const ValueKey<String> nextButtonKey =
      ValueKey<String>('v3_add_spend_next_button');

  /// The prototype's opening category before the guess (`spends.js:248`).
  static const String defaultInitialCategory = 'Groceries';

  static ValueKey<String> categoryChipKey(String label) =>
      ValueKey<String>('v3_add_spend_category_chip_$label');

  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final ValueChanged<V3SpendStep1Draft>? onNext;
  final String initialRawAmount;
  final String initialName;

  /// The category already chosen (coming back from step 2). `null` lets Cove
  /// guess it.
  final String? initialCategory;

  /// Forces the `500ms` caret blink timer inside `flutter_test` when verifying
  /// blink behaviour.
  final bool debugForceCaretBlink;

  const V3AddSpendStep1Sheet({
    super.key,
    this.onBack,
    this.onClose,
    this.onNext,
    this.initialRawAmount = '',
    this.initialName = '',
    this.initialCategory,
    this.debugForceCaretBlink = false,
  });

  @override
  ConsumerState<V3AddSpendStep1Sheet> createState() =>
      _V3AddSpendStep1SheetState();
}

class _V3AddSpendStep1SheetState extends ConsumerState<V3AddSpendStep1Sheet> {
  late String _rawAmount;
  late final TextEditingController _nameController;
  final FocusNode _nameFocus = FocusNode();

  /// The category tapped (or carried back from step 2); once set, Cove stops
  /// guessing for this spend.
  String? _pickedCategory;
  int _shakeTrigger = 0;

  @override
  void initState() {
    super.initState();
    _rawAmount = widget.initialRawAmount;
    _nameController = TextEditingController(text: widget.initialName);
    final initCat = widget.initialCategory?.trim();
    _pickedCategory = (initCat != null && initCat.isNotEmpty)
        ? resolveSpendCategoryLabel(initCat)
        : null;
  }

  @override
  void didUpdateWidget(covariant V3AddSpendStep1Sheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRawAmount != oldWidget.initialRawAmount) {
      _rawAmount = widget.initialRawAmount;
    }
    if (widget.initialCategory != oldWidget.initialCategory) {
      final initCat = widget.initialCategory?.trim();
      _pickedCategory = (initCat != null && initCat.isNotEmpty)
          ? resolveSpendCategoryLabel(initCat)
          : null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  double get _amount => parseV3KeypadAmount(_rawAmount);

  bool get _hasPositiveAmount => spendAmountInPaise(_amount) > 0;

  /// Cove's guess while nothing is tapped (change 20).
  V3SpendCategoryGuess? _guess(List<String> ranked) {
    if (_pickedCategory != null) return null;
    final byName = guessV3SpendCategoryFromName(
      name: _nameController.text,
      expenses: ref.watch(v3AllDayToDaySpendsProvider),
      available: ranked,
    );
    return byName ??
        timeOfDayV3SpendCategory(
          now: ref.watch(homeClockNowProvider),
          ranked: ranked,
        );
  }

  void _handleDigit(int digit) {
    _nameFocus.unfocus();
    final result = applyV3KeypadDigit(_rawAmount, digit);
    if (result.exceededMax) {
      setState(() => _shakeTrigger += 1);
      return;
    }
    if (result.raw != _rawAmount) {
      setState(() => _rawAmount = result.raw);
    }
  }

  void _handleDecimal() {
    _nameFocus.unfocus();
    final next = applyV3KeypadDecimalPoint(_rawAmount);
    if (next != _rawAmount) {
      setState(() => _rawAmount = next);
    }
  }

  void _handleBackspace() {
    _nameFocus.unfocus();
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

  void _pick(String label) {
    setState(() => _pickedCategory = label);
  }

  Future<void> _openMore(String? current) async {
    _nameFocus.unfocus();
    final picked = await V3SpendCategoryMoreSheet.show(
      context,
      selected: current,
    );
    if (!mounted || picked == null) return;
    _pick(picked);
  }

  void _handleNext(String? category) {
    if (!_hasPositiveAmount || category == null) return;
    widget.onNext?.call(
      V3SpendStep1Draft(
        rawAmount: _rawAmount,
        amount: _amount,
        category: category,
        name: _nameController.text.trim(),
      ),
    );
  }

  Widget _buildLiveNote(BuildContext context, String? category) {
    if (!_hasPositiveAmount) return const SizedBox.shrink();

    final now = ref.watch(homeClockNowProvider);
    final monthKey = formatBudgetMonthKey(now);
    final monthSpends = ref.watch(v3MonthSpendsProvider(monthKey));
    final monthBudget = ref.watch(v3BudgetForMonthProvider(monthKey));

    final hint = resolveAddSpendHint(
      amount: _amount,
      monthSpends: monthSpends,
      monthBudget: monthBudget,
      month: monthKey,
      selectedCategory: category,
    );
    if (hint == null) return const SizedBox.shrink();

    final TextStyle proseStyle;
    final TextStyle monoStyle;
    if (hint.isWarning) {
      // Over-budget notes (`486:14414` & `486:14477`): burnt Medium 15dp (snapped from 14px).
      proseStyle = V3Text.secondary.copyWith(color: V3Colors.burnt);
      monoStyle = V3Text.secondary.copyWith(
        fontFamily: V3Text.monoFamily,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: FontWeight.w400,
        color: V3Colors.burnt,
      );
    } else {
      // Big spend, small pause (`486:15924` & `wave1.js:264`): ink SemiBold 17dp (snapped from 16px).
      proseStyle = V3Text.cardTitle.copyWith(color: V3Colors.ink);
      monoStyle = V3Text.cardTitle.copyWith(
        fontFamily: V3Text.monoFamily,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: FontWeight.w400,
        color: V3Colors.ink,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xs),
      child: Semantics(
        liveRegion: true,
        child: V3InlineMonoText(
          key: V3AddSpendStep1Sheet.liveNoteKey,
          text: hint.text,
          proseStyle: proseStyle,
          monoStyle: monoStyle,
        ),
      ),
    );
  }

  /// `"Money left"` live before -> after row (`V3.3h` Part 3; Figma `486:15483`
  /// inside `486:15469`, `spends.js:274`), hidden when no income has landed
  /// this month (`!pair.hasIncome`).
  Widget _buildMoneyLeftRow(BuildContext context) {
    final pair = ref.watch(v3KeypadMoneyLeftPairProvider(_amount));
    if (!pair.hasIncome) return const SizedBox.shrink();

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);
    final beforeText = pair.formattedBefore();
    final afterText = pair.formattedAfter();

    final monoBase = V3Text.monoAmount.copyWith(fontWeight: FontWeight.w400);
    final arrowStyle = V3Text.secondary
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);

    final Widget valueWidget;
    final String semanticReadout;
    if (_hasPositiveAmount) {
      valueWidget = Text.rich(
        key: V3AddSpendStep1Sheet.moneyLeftValueKey,
        textAlign: TextAlign.right,
        TextSpan(
          children: [
            TextSpan(
              text: beforeText,
              style: monoBase
                  .copyWith(
                    color: pair.isBeforeNegative
                        ? V3Colors.burnt
                        : V3Colors.graphite,
                  )
                  .withBoldText(boldText),
            ),
            TextSpan(
              text: ' → ',
              style: arrowStyle,
            ),
            TextSpan(
              text: afterText,
              style: monoBase
                  .copyWith(
                    color: pair.isAfterNegative
                        ? V3Colors.burnt
                        : V3Colors.ink,
                  )
                  .withBoldText(boldText),
            ),
          ],
        ),
      );
      semanticReadout = 'Money left $beforeText to $afterText';
    } else {
      valueWidget = Text(
        beforeText,
        key: V3AddSpendStep1Sheet.moneyLeftValueKey,
        textAlign: TextAlign.right,
        style: monoBase
            .copyWith(
              color: pair.isBeforeNegative ? V3Colors.burnt : V3Colors.ink,
            )
            .withBoldText(boldText),
      );
      semanticReadout = 'Money left $beforeText';
    }

    return Padding(
      key: V3AddSpendStep1Sheet.moneyLeftRowKey,
      padding: const EdgeInsets.only(top: V3Space.sheetTopPadding),
      child: Semantics(
        container: true,
        liveRegion: true,
        label: semanticReadout,
        excludeSemantics: true,
        child: CoveReflowRow(
          allowStack: textScale > 1.2,
          stackGap: V3Space.xxs,
          trailingGap: V3Space.sm,
          body: Text(
            'Money left',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          trailing: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: valueWidget,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryGrid(
    BuildContext context, {
    required List<String> ranked,
    required String? selected,
    required V3SpendCategoryGuess? guess,
  }) {
    final top = topFiveV3SpendCategories(ranked, picked: selected);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final tiles = <Widget>[
      for (final label in top)
        V3SpendCategoryTile(
          key: V3AddSpendStep1Sheet.categoryChipKey(label),
          label: label,
          selected: selected != null &&
              v3CategoryKey(selected) == v3CategoryKey(label),
          suggested: guess != null &&
              v3CategoryKey(guess.category) == v3CategoryKey(label),
          onTap: () => _pick(label),
        ),
      V3SpendCategoryMoreTile(
        key: V3AddSpendStep1Sheet.moreTileKey,
        onTap: () => _openMore(selected),
      ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'CATEGORY',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        // Three across as the frame; two at 320 wide and one at large text,
        // so no name is cut and nothing scrolls sideways (change 20).
        LayoutBuilder(
          builder: (context, constraints) => V3SpendCategoryGrid(
            key: V3AddSpendStep1Sheet.categoryGridKey,
            columns: textScale > 1.35
                ? 1
                : constraints.maxWidth < V3Size.categoryGridThreeAcross
                ? 2
                : 3,
            children: tiles,
          ),
        ),
        if (guess != null)
          V3InlineMonoText(
            key: V3AddSpendStep1Sheet.guessLineKey,
            text: guess.line(_nameController.text),
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ranked = ref.watch(v3RankedSpendCategoriesProvider);
    final guess = _guess(ranked);
    final category = _pickedCategory ?? guess?.category;
    final canProceed = _hasPositiveAmount && category != null;

    return V3AddSheetFrame(
      key: V3AddSpendStep1Sheet.sheetKey,
      typeIcon: V3PrimaryIconKey.spend,
      headerTitle: 'New spend',
      stepLabel: '1/2',
      hasUnsavedInput:
          _rawAmount.isNotEmpty || _nameController.text.trim().isNotEmpty,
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
          const SizedBox(height: V3Space.xs),
          V3KeypadAmountReadout(
            rawAmount: _rawAmount,
            shakeTrigger: _shakeTrigger,
            debugForceBlink: widget.debugForceCaretBlink,
          ),
          _buildLiveNote(context, category),
          _buildMoneyLeftRow(context),
          const SizedBox(height: V3Space.md),
          V3IncomeUnderlineTextField(
            fieldKey: V3AddSpendStep1Sheet.nameFieldKey,
            capsLabel: 'WHAT WAS IT?',
            semanticLabel: 'What was it?',
            hintText: 'Swiggy, dinner',
            controller: _nameController,
            focusNode: _nameFocus,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.md),
          _buildCategoryGrid(
            context,
            ranked: ranked,
            selected: category,
            guess: guess,
          ),
          const SizedBox(height: V3Space.xs),
          V3Keypad(
            onDigit: _handleDigit,
            onDecimalPoint: _handleDecimal,
            onBackspace: _handleBackspace,
            onClearAll: _handleClearAll,
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.primary(
            key: V3AddSpendStep1Sheet.nextButtonKey,
            label: 'Next',
            expand: true,
            onPressed: canProceed ? () => _handleNext(category) : null,
          ),
        ],
      ),
    );
  }
}
