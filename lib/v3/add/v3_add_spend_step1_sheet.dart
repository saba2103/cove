import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../home/home_headline.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_chip.dart';
import '../widgets/v3_keypad.dart';
import '../widgets/v3_primary_icons.dart';
import 'v3_add_sheet_frame.dart';
import 'v3_inline_mono_text.dart';

/// Validated Step 1 Spend draft passed to Step 2 (`V3.2d` -> `V3.2e`).
@immutable
class V3SpendStep1Draft {
  /// Raw keypad buffer (`'842'`, `'842.50'`, `'12420'`).
  final String rawAmount;

  /// Positive rupee-and-paise amount (`> 0` and `<= ₹1 crore`).
  final double amount;

  /// Chosen category label (`'Groceries'`, `'Gifts'`, `'Entertainment'`, ...).
  final String category;

  const V3SpendStep1Draft({
    required this.rawAmount,
    required this.amount,
    required this.category,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SpendStep1Draft &&
          rawAmount == other.rawAmount &&
          areSameSpendAmounts(amount, other.amount) &&
          category == other.category;

  @override
  int get hashCode =>
      Object.hash(rawAmount, spendAmountInPaise(amount), category);
}

/// Step 1 (`"How much?"`) of the v3 Add a spend flow (`V3.2d`; Figma
/// `486:15469`, `486:14414`, `486:14477`, `486:15924`; `03-prototype/src/spends.js`
/// & `wave1.js`):
///
/// 1. `64dp` `SpaceMonoCove` amount readout with Indian grouping, `50%` `₹`,
///    blinking `2×44dp` burnt caret, max `2` decimal places (paise kept),
///    leading-zero and second-point ignore, and a quiet horizontal shake (no
///    extra copy) when refusing amounts strictly above `₹1 crore`.
/// 2. Single-row horizontal scrolling category chips with each category's
///    colour dot (`8×8dp` `r2` squircle), selected chip outlined (`paper` +
///    `1.5dp` `ink`), defaulting to `'Groceries'` (`spends.js:248`), covering
///    every category via [v3SpendCategoriesProvider] (the eight v3 categories
///    in the frame's order first, then all others by spend count).
/// 3. Single live note line under the amount from `V3.2b` ([resolveAddSpendHint]):
///    category over-budget (`burnt`, wins when both apply), month over-budget
///    (`burnt`), or big-spend pause (`ink` SemiBold), hidden when no budget is
///    set. `"Money left"` is absent (Phase 3 Income).
/// 4. Primary `burnt` `"Next"` button, disabled until `amount > 0` and a
///    category is selected.
/// 5. Rule 6 behaviour via [V3AddSheetFrame]: `<` returns to the `+` picker;
///    closing with an amount typed prompts `"Discard this?"`.
class V3AddSpendStep1Sheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_spend_step1_sheet');
  static const ValueKey<String> liveNoteKey =
      ValueKey<String>('v3_add_spend_live_note');
  static const ValueKey<String> categoryScrollKey =
      ValueKey<String>('v3_add_spend_category_scroll');
  static const ValueKey<String> nextButtonKey =
      ValueKey<String>('v3_add_spend_next_button');

  /// Default category selected on open (`spends.js:248` & `486:15469`).
  static const String defaultInitialCategory = 'Groceries';

  static ValueKey<String> categoryChipKey(String label) =>
      ValueKey<String>('v3_add_spend_category_chip_$label');

  static ValueKey<String> categoryDotKey(String label) =>
      ValueKey<String>('v3_add_spend_category_dot_$label');

  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final ValueChanged<V3SpendStep1Draft>? onNext;
  final String initialRawAmount;

  /// Initial selected category label. Defaults to [defaultInitialCategory]
  /// (`'Groceries'`); pass `null` to start with no category selected.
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
    this.initialCategory = defaultInitialCategory,
    this.debugForceCaretBlink = false,
  });

  @override
  ConsumerState<V3AddSpendStep1Sheet> createState() =>
      _V3AddSpendStep1SheetState();
}

class _V3AddSpendStep1SheetState extends ConsumerState<V3AddSpendStep1Sheet> {
  late String _rawAmount;
  String? _selectedCategory;
  int _shakeTrigger = 0;

  final ScrollController _chipScrollController = ScrollController();
  final Map<String, GlobalKey> _chipItemKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _rawAmount = widget.initialRawAmount;
    final initCat = widget.initialCategory?.trim();
    _selectedCategory = (initCat != null && initCat.isNotEmpty)
        ? resolveSpendCategoryLabel(initCat)
        : null;

    if (_selectedCategory != null &&
        _selectedCategory != V3AddSpendStep1Sheet.defaultInitialCategory) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollCategoryIntoView(_selectedCategory!, animate: false);
      });
    }
  }

  @override
  void didUpdateWidget(covariant V3AddSpendStep1Sheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRawAmount != oldWidget.initialRawAmount) {
      _rawAmount = widget.initialRawAmount;
    }
    if (widget.initialCategory != oldWidget.initialCategory) {
      final initCat = widget.initialCategory?.trim();
      _selectedCategory = (initCat != null && initCat.isNotEmpty)
          ? resolveSpendCategoryLabel(initCat)
          : null;
      if (_selectedCategory != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollCategoryIntoView(_selectedCategory!, animate: false);
        });
      }
    }
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    super.dispose();
  }

  double get _amount => parseV3KeypadAmount(_rawAmount);

  bool get _hasPositiveAmount => spendAmountInPaise(_amount) > 0;

  bool get _hasSelectedCategory =>
      _selectedCategory != null && _selectedCategory!.trim().isNotEmpty;

  bool get _canProceed => _hasPositiveAmount && _hasSelectedCategory;

  GlobalKey _keyForCategory(String label) =>
      _chipItemKeys.putIfAbsent(label, GlobalKey.new);

  void _scrollCategoryIntoView(String label, {required bool animate}) {
    if (!mounted || !_chipScrollController.hasClients) return;
    final chipContext = _chipItemKeys[label]?.currentContext;
    if (chipContext == null) return;
    final chipBox = chipContext.findRenderObject();
    final scrollBox = _chipScrollController
        .position
        .context
        .storageContext
        .findRenderObject();
    if (chipBox is! RenderBox || scrollBox is! RenderBox) return;

    final viewportWidth = scrollBox.size.width;
    const minVisibleX = V3Space.pageMargin;
    final maxVisibleX = viewportWidth - V3Space.pageMargin;
    if (maxVisibleX <= minVisibleX) return;

    final chipLeft = chipBox.localToGlobal(Offset.zero, ancestor: scrollBox).dx;
    final chipRight = chipLeft + chipBox.size.width;

    var delta = 0.0;
    if (chipLeft < minVisibleX) {
      delta = chipLeft - minVisibleX;
    } else if (chipRight > maxVisibleX) {
      delta = chipRight - maxVisibleX;
    }
    if (delta.abs() < 0.5) return;

    final position = _chipScrollController.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final duration = animate
        ? V3Motion.resolve(context, V3Motion.quick)
        : Duration.zero;
    if (duration == Duration.zero) {
      _chipScrollController.jumpTo(target);
    } else {
      _chipScrollController.animateTo(
        target,
        duration: duration,
        curve: V3Motion.easing,
      );
    }
  }

  void _handleDigit(int digit) {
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

  void _handleSelectCategory(String label, bool selected) {
    setState(() {
      _selectedCategory = selected ? label : null;
    });
    if (selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollCategoryIntoView(label, animate: true);
      });
    }
  }

  void _handleNext() {
    if (!_canProceed) return;
    widget.onNext?.call(
      V3SpendStep1Draft(
        rawAmount: _rawAmount,
        amount: _amount,
        category: _selectedCategory!,
      ),
    );
  }

  Widget _buildLiveNote(BuildContext context) {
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
      selectedCategory: _selectedCategory,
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

  Widget _buildCategoryChips(List<V3SpendCategoryOption> categories) {
    return SingleChildScrollView(
      key: V3AddSpendStep1Sheet.categoryScrollKey,
      controller: _chipScrollController,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
      child: Row(
        children: [
          for (var i = 0; i < categories.length; i++) ...[
            if (i > 0) const SizedBox(width: V3Space.sm),
            KeyedSubtree(
              key: _keyForCategory(categories[i].label),
              child: _buildCategoryChip(categories[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryChip(V3SpendCategoryOption option) {
    final isSelected = _selectedCategory != null &&
        _selectedCategory!.toLowerCase() == option.label.toLowerCase();

    return V3Chip(
      key: V3AddSpendStep1Sheet.categoryChipKey(option.label),
      label: option.label,
      selected: isSelected,
      onSelected: (nextSelected) =>
          _handleSelectCategory(option.label, nextSelected),
      leading: Container(
        key: V3AddSpendStep1Sheet.categoryDotKey(option.label),
        width: V3Space.sm,
        height: V3Space.sm,
        decoration: CoveShape.decoration(
          V3Space.xxs,
          color: option.color,
          smoothing: V3Radius.smoothing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(v3SpendCategoriesProvider);

    return V3AddSheetFrame(
      key: V3AddSpendStep1Sheet.sheetKey,
      typeIcon: V3PrimaryIconKey.spend,
      headerTitle: 'New spend',
      stepLabel: '1/2',
      hasUnsavedInput: _rawAmount.isNotEmpty,
      onBack: widget.onBack,
      onCloseConfirmed: widget.onClose,
      bodyHorizontalPadding: 0.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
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
                _buildLiveNote(context),
              ],
            ),
          ),
          const SizedBox(height: V3Space.md),
          _buildCategoryChips(categories),
          const SizedBox(height: V3Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                  onPressed: _canProceed ? _handleNext : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Temporary `kDebugMode`-only placeholder for Step 2 (`"New spend · 2/2"`,
/// `V3.2d` item 4: *"for now push a stub that says 'step 2' in debug only"*),
/// replaced by the full Step 2 & Save sheet in `V3.2e`.
class V3AddSpendStep2DebugStub extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_spend_step2_debug_stub');

  final V3SpendStep1Draft draft;
  final VoidCallback onBack;
  final VoidCallback? onClose;

  const V3AddSpendStep2DebugStub({
    super.key,
    required this.draft,
    required this.onBack,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const SizedBox.shrink();
    }
    return V3AddSheetFrame(
      key: sheetKey,
      typeIcon: V3PrimaryIconKey.spend,
      headerTitle: 'New spend',
      stepLabel: '2/2',
      hasUnsavedInput: true,
      onBack: onBack,
      onCloseConfirmed: onClose,
      child: Text(
        'step 2',
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
    );
  }
}
