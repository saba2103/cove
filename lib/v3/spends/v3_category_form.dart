import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_add_sheet_frame.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'category_edits.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_spend_category_sheet.dart';

/// Words of Edit category, New category and Delete this category (V3.14g;
/// Figma `692:13363`, `692:13408`; prototype `wave7.js` `SHEETS.editCat`,
/// `SHEETS.delCat`, `ACT.catDel`).
abstract final class V3CategoryCopy {
  static const String editTitle = 'Edit category';
  static const String editLine = 'Its spends move with it.';
  // From the prototype (`SHEETS.editCat`); New category has no frame.
  static const String newTitle = 'New category';
  static const String newLine = 'For spends and bills, for both of you.';
  static const String addButton = 'Add category';
  static const String nameCaps = 'NAME';
  static const String colourCaps = 'COLOUR';
  static const String budgetCaps = 'MONTHLY BUDGET';
  static const String budgetHint = 'Leave it empty for no budget.';
  static const String delete = 'Delete this category';
  static const String taken = 'That category already exists';
  static const String saved = 'Saved changes';
  static const String question = 'Delete this category?';
  static const String yes = 'Delete';
  static const String no = 'Keep it';
  static const String swipeHint = 'Swipe a category left to edit or delete it.';
  static String added(String name) => '$name added';

  static String spends(int n) => n == 1 ? '1 spend' : '$n spends';
  static String bills(int n) => n == 1 ? '1 bill' : '$n bills';

  /// "9 spends in October are in Eating out. Move them to:"
  static String moveLine(int n, String month, String name) =>
      '${spends(n)} in $month ${n == 1 ? 'is' : 'are'} in $name. '
      'Move ${n == 1 ? 'it' : 'them'} to:';

  /// NO-FRAME: records only in other months, or bills: "Eating out has
  /// 3 spends and 1 bill. Move them to:" (from V3.10g's usage line).
  static String moveLineOlder(String name, int spendCount, int billCount) {
    final parts = [
      if (spendCount > 0) spends(spendCount),
      if (billCount > 0) bills(billCount),
    ];
    final one = spendCount + billCount == 1;
    return '$name has ${parts.join(' and ')}. Move ${one ? 'it' : 'them'} to:';
  }

  /// "Nothing in October uses it." (prototype `SHEETS.delCat`).
  static String unused(String month) => 'Nothing in $month uses it.';

  /// "Eating out deleted. 9 moved to Groceries" (prototype `ACT.catDel`).
  static String deleted(String name, int moved, String? to) =>
      moved > 0 && to != null
      ? '$name deleted. $moved moved to $to'
      : '$name deleted';
}

/// The palette of Edit category: ten circles, five to a row.
const List<V3CategorySwatch> kV3CategoryPalette = V3CategorySwatch.values;

/// Opens Edit category, New category and the Delete pop-up.
abstract final class V3CategoryEdit {
  /// The swipe's pencil: the category's sheet, straight into the form.
  static Future<void> openEdit(BuildContext context, String label) =>
      V3ItemSheet.show(
        context,
        V3SpendCategorySheet.page(categoryLabel: label),
        editFirst: true,
      );

  /// The + on Categories: the same form as a New category sheet.
  static Future<void> openNew(BuildContext context) {
    final toasts = V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => V3CategoryForm(pageToasts: toasts),
    );
  }

  /// Whether [label] can go: at least one category must stay to hold spends.
  static bool canDelete(WidgetRef ref) =>
      ref.watch(v3CategoriesProvider).length > 1;

  /// The swipe's bin and Delete this category: asks (with where its spends
  /// move when it has any), deletes, and shows the toast with Undo. `true`
  /// when it went.
  static Future<bool> delete(
    BuildContext context,
    String label, {
    V3ToastHostState? toasts,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final host = toasts ?? V3ToastHost.maybeOf(context);
    final editor = container.read(v3CategoryEditorProvider);
    final usage = await editor.usage(label);
    final now = container.homeNow();
    final month = formatBudgetMonthKey(now);
    final monthName = fullSpendMonthName(now.month);
    final key = v3CategoryKey(label);
    final inMonth = container
        .read(v3CategorySpendRowsForMonthProvider(month))
        .where((r) => v3CategoryKey(r.label) == key)
        .fold<int>(0, (n, r) => n + r.spendCount);
    final others = [
      for (final c in container.read(v3CategoriesProvider))
        if (v3CategoryKey(c.label) != key) c,
    ];
    if (others.isEmpty || !context.mounted) return false;
    final to = await V3DeleteCategoryPopup.show(
      context,
      label: label,
      line: usage.hasRecords
          ? (inMonth > 0
                ? V3CategoryCopy.moveLine(inMonth, monthName, label)
                : V3CategoryCopy.moveLineOlder(
                    label,
                    usage.spends,
                    usage.bills,
                  ))
          // PROPOSED 2 (prototype words): the plain confirm.
          : V3CategoryCopy.unused(monthName),
      options: usage.hasRecords ? [for (final o in others) o.label] : null,
    );

    if (to == null) return false;
    final undo = await editor.remove(
      label,
      moveTo: usage.hasRecords ? to : null,
    );
    host?.show(
      CoveToastEntry(
        message: V3CategoryCopy.deleted(
          label,
          usage.spends,
          usage.hasRecords ? to : null,
        ),
        undoLabel: 'Undo',
        onUndo: () => unawaited(undo.undo()),
      ),
    );
    return true;
  }
}

/// Delete this category? (Figma `692:13408`, prototype `SHEETS.delCat`): the
/// caps question, the category with its colour, where its spends move (the
/// other categories as chips, the first picked) and Delete · Keep it. With
/// no spends it is the plain confirm (PROPOSED 2). Pops the category picked,
/// `''` when there was nothing to move, `null` on Keep it.
class V3DeleteCategoryPopup extends StatefulWidget {
  static const ValueKey<String> popupKey = ValueKey<String>(
    'v3_delete_category_popup',
  );
  static const ValueKey<String> yesKey = ValueKey<String>(
    'v3_delete_category_yes',
  );
  static const ValueKey<String> noKey = ValueKey<String>(
    'v3_delete_category_keep',
  );
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_delete_category_line',
  );
  static ValueKey<String> toKey(String label) =>
      ValueKey<String>('v3_delete_category_to_${label.toLowerCase()}');

  final String label;
  final String line;

  /// Where the spends can go; `null` when there is nothing to move.
  final List<String>? options;

  const V3DeleteCategoryPopup({
    super.key = popupKey,
    required this.label,
    required this.line,
    this.options,
  });

  /// Asks; the category picked, `''` with nothing to move, `null` on Keep it.
  static Future<String?> show(
    BuildContext context, {
    required String label,
    required String line,
    List<String>? options,
  }) => V3Popup.show<String>(
    context: context,
    barrierLabel: V3CategoryCopy.no,
    builder: (_) =>
        V3DeleteCategoryPopup(label: label, line: line, options: options),
  );

  @override
  State<V3DeleteCategoryPopup> createState() => _V3DeleteCategoryPopupState();
}

class _V3DeleteCategoryPopupState extends State<V3DeleteCategoryPopup> {
  late String? _to = widget.options?.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    return V3ConfirmPopup(
      question: V3CategoryCopy.question,
      titleWidget: Row(
        children: [
          V3CategorySquare(label: widget.label),
          const SizedBox(width: V3Space.sm),
          Flexible(
            child: Text(
              widget.label,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
        ],
      ),
      lineWidget: V3InlineMonoText(
        key: V3DeleteCategoryPopup.lineKey,
        text: widget.line,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
      extra: options == null
          ? null
          : Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.sm,
              children: [
                for (final o in options)
                  V3Chip(
                    key: V3DeleteCategoryPopup.toKey(o),
                    label: o,
                    selected: _to == o,
                    onSelected: (_) => setState(() => _to = o),
                  ),
              ],
            ),
      yesLabel: V3CategoryCopy.yes,
      noLabel: V3CategoryCopy.no,
      yesKey: V3DeleteCategoryPopup.yesKey,
      noKey: V3DeleteCategoryPopup.noKey,
      onYes: () => Navigator.of(context).pop(options == null ? '' : _to),
      onNo: () => Navigator.of(context).pop(),
    );
  }
}

/// A category's 12 colour square.
class V3CategorySquare extends StatelessWidget {
  final String label;
  const V3CategorySquare({super.key, required this.label});

  @override
  Widget build(BuildContext context) => Container(
    width: V3Space.gridGap,
    height: V3Space.gridGap,
    decoration: CoveShape.decoration(
      V3Radius.candle,
      color: resolveV3SpendCategoryMarkColor(label),
      smoothing: V3Radius.smoothing,
    ),
  );
}

/// Edit category (Figma `692:13363`, in the item sheet's Cancel · Edit
/// category · Save bar) and New category (the same form in its own sheet,
/// prototype `SHEETS.editCat` with no category): name, ten colours, monthly
/// budget, and Delete this category at the end of Edit.
class V3CategoryForm extends ConsumerStatefulWidget {
  static const ValueKey<String> formKey = ValueKey<String>('v3_category_form');
  static const ValueKey<String> nameKey = ValueKey<String>(
    'v3_category_form_name',
  );
  static const ValueKey<String> budgetKey = ValueKey<String>(
    'v3_category_form_budget',
  );
  static const ValueKey<String> addKey = ValueKey<String>(
    'v3_category_form_add',
  );
  static const ValueKey<String> deleteKey = ValueKey<String>(
    'v3_category_form_delete',
  );
  static const ValueKey<String> takenKey = ValueKey<String>(
    'v3_category_form_taken',
  );
  static ValueKey<String> swatchKey(V3CategorySwatch s) =>
      ValueKey<String>('v3_category_form_swatch_${s.id}');

  /// The category being edited; `null` for New category.
  final String? label;

  /// The item sheet's form (Edit); `null` for New category.
  final V3ItemForm? form;

  /// New category: the page's toasts.
  final V3ToastHostState? pageToasts;

  const V3CategoryForm({super.key, this.label, this.form, this.pageToasts});

  @override
  ConsumerState<V3CategoryForm> createState() => _V3CategoryFormState();
}

class _V3CategoryFormState extends ConsumerState<V3CategoryForm> {
  late final TextEditingController _name;
  late final TextEditingController _budget;
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _budgetFocus = FocusNode();
  late final String _name0;
  late final String _budget0;
  late final V3CategorySwatch? _swatch0;
  V3CategorySwatch? _swatch;
  bool _taken = false;
  bool _saving = false;

  bool get _isNew => widget.label == null;

  @override
  void initState() {
    super.initState();
    final label = widget.label;
    final settings = ref.read(v3CategorySettingsProvider);
    if (label == null) {
      final worn = {
        for (final c in ref.read(v3CategoriesProvider)) c.markColor,
      };
      _swatch0 = kV3CategoryPalette.firstWhere(
        (s) => !worn.contains(s.markColor),
        orElse: () => V3CategorySwatch.brown,
      );
      _budget0 = '';
    } else {
      final canonical = resolveV3SpendCategory(label);
      _swatch0 =
          settings.swatchOf(label) ??
          (canonical == null ? null : V3CategorySwatch.of(canonical));
      final amount = lookupCategoryBudget(
        ref.read(v3CurrentMonthBudgetProvider),
        rawLabel: label,
      );
      // Input prefill: grouped, digits only once edited.
      _budget0 = amount == null || amount <= 0 ? '' : formatCoveAmount(amount);
    }
    _name0 = label ?? '';
    _swatch = _swatch0;
    _name = TextEditingController(text: _name0);
    _budget = TextEditingController(text: _budget0);
  }

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    _nameFocus.dispose();
    _budgetFocus.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _name.text.trim() != _name0 ||
      _swatch != _swatch0 ||
      _budget.text.trim() != _budget0;

  double? get _budgetValue {
    final digits = _budget.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    final v = double.parse(digits);
    return v > 0 ? v : null;
  }

  bool get _canSave =>
      !_saving && _name.text.trim().isNotEmpty && (_isNew || _dirty);

  Future<void> _save() async {
    final existing = [for (final c in ref.read(v3CategoriesProvider)) c.label];
    final problem = checkV3CategoryName(
      _name.text,
      existing: existing,
      renaming: widget.label,
    );
    if (problem != null) {
      setState(() => _taken = problem == V3CategoryNameProblem.taken);
      return;
    }
    final name = cleanV3CategoryName(_name.text);
    setState(() => _saving = true);
    final editor = ref.read(v3CategoryEditorProvider);
    final swatch = _swatch ?? V3CategorySwatch.brown;
    if (_isNew) {
      final ok = await ref
          .read(v3CategorySettingsProvider.notifier)
          .addCustom(name, swatch, existing: existing);
      if (ok && _budgetValue != null) {
        await editor.edit(
          name,
          name: name,
          swatch: swatch,
          budget: _budgetValue,
        );
      }
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _saving = false;
          _taken = true;
        });
        return;
      }
      widget.pageToasts?.show(
        CoveToastEntry(message: V3CategoryCopy.added(name)),
      );
      Navigator.of(context).pop();
      return;
    }
    final form = widget.form!;
    final toasts = form.toastHost;
    await editor.edit(
      widget.label!,
      name: name,
      swatch: swatch,
      budget: _budgetValue,
    );
    if (!mounted) return;
    toasts?.show(const CoveToastEntry(message: V3CategoryCopy.saved));
    form.saved(
      replaceWith: name == widget.label
          ? null
          : V3SpendCategorySheet.page(categoryLabel: name),
    );
  }

  Future<void> _delete() async {
    final form = widget.form!;
    final gone = await V3CategoryEdit.delete(
      context,
      widget.label!,
      toasts: form.pageToastHost,
    );
    if (gone) form.closeSheet();
  }

  Widget _caps(String text) =>
      Text(text, style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite));

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required FocusNode focus,
    required String semanticLabel,
    required TextStyle style,
    Widget? prefix,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: focus.requestFocus,
      child: Container(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: V3Colors.ink, width: V3Size.hairline),
          ),
        ),
        padding: const EdgeInsets.only(bottom: V3Space.sm),
        child: Row(
          children: [
            ?prefix,
            Expanded(
              child: Semantics(
                label: semanticLabel,
                child: TextField(
                  key: key,
                  controller: controller,
                  focusNode: focus,
                  keyboardType: keyboard,
                  inputFormatters: formatters,
                  textCapitalization: TextCapitalization.sentences,
                  style: style,
                  cursorColor: V3Colors.burnt,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    constraints: BoxConstraints(minHeight: V3Size.minTapTarget),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() => _taken = false),
                ),
              ),
            ),
            const SizedBox(width: V3Space.sm),
            V3Icons.of(
              V3IconKey.edit,
              size: V3Size.deleteLinkIcon,
              color: V3Colors.ink,
              excludeFromSemantics: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _swatchButton(V3CategorySwatch s) {
    final on = _swatch == s;
    return Semantics(
      button: true,
      selected: on,
      // NO-FRAME: the colours have no names in the frame; read by place.
      label:
          'Colour ${kV3CategoryPalette.indexOf(s) + 1} of '
          '${kV3CategoryPalette.length}',
      excludeSemantics: true,
      child: InkResponse(
        key: V3CategoryForm.swatchKey(s),
        onTap: () => setState(() => _swatch = s),
        radius: V3Size.minTapTarget / 2,
        child: SizedBox.square(
          dimension: V3Size.minTapTarget,
          child: Center(
            child: Container(
              width: V3Size.categorySwatch,
              height: V3Size.categorySwatch,
              // The picked one: a 3 grey gap, then a 2 ink ring
              // (prototype `.ec-col.on`).
              decoration: CoveShape.decoration(
                V3Size.categorySwatch / 2,
                color: s.color,
                shadows: on
                    ? const [
                        BoxShadow(color: V3Colors.ink, spreadRadius: 5),
                        BoxShadow(color: V3Colors.bg, spreadRadius: 3),
                      ]
                    : null,
                smoothing: V3Radius.smoothing,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final monoInput = V3Text.monoRow.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.ink,
    );
    return Column(
      key: V3CategoryForm.formKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _isNew ? V3CategoryCopy.newLine : V3CategoryCopy.editLine,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.lg),
        _caps(V3CategoryCopy.nameCaps),
        const SizedBox(height: V3Space.xs),
        _field(
          key: V3CategoryForm.nameKey,
          controller: _name,
          focus: _nameFocus,
          semanticLabel: 'Category name',
          style: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w400,
            letterSpacing: 0,
            color: V3Colors.ink,
          ),
        ),
        if (_taken) ...[
          const SizedBox(height: V3Space.sm),
          Text(
            V3CategoryCopy.taken,
            key: V3CategoryForm.takenKey,
            style: V3Text.secondary.copyWith(color: V3Colors.burnt),
          ),
        ],
        const SizedBox(height: V3Space.lg),
        _caps(V3CategoryCopy.colourCaps),
        const SizedBox(height: V3Space.xs),
        // Five to a row, each centred in its fifth (prototype `.ec-cols`).
        for (var r = 0; r < kV3CategoryPalette.length; r += 5)
          Row(
            children: [
              for (final s in kV3CategoryPalette.skip(r).take(5))
                Expanded(child: Center(child: _swatchButton(s))),
            ],
          ),
        const SizedBox(height: V3Space.lg),
        _caps(V3CategoryCopy.budgetCaps),
        const SizedBox(height: V3Space.xs),
        _field(
          key: V3CategoryForm.budgetKey,
          controller: _budget,
          focus: _budgetFocus,
          semanticLabel: 'Monthly budget in rupees',
          style: monoInput,
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
          prefix: Text('₹', style: monoInput),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          V3CategoryCopy.budgetHint,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        if (_isNew) ...[
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3CategoryForm.addKey,
            label: V3CategoryCopy.addButton,
            expand: true,
            onPressed: _canSave ? () => unawaited(_save()) : null,
          ),
        ] else if (V3CategoryEdit.canDelete(ref)) ...[
          const SizedBox(height: V3Space.lg),
          V3DeleteLink(
            buttonKey: V3CategoryForm.deleteKey,
            label: V3CategoryCopy.delete,
            onPressed: _saving ? null : () => unawaited(_delete()),
          ),
        ],
        const SizedBox(height: V3Space.lg),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    if (form != null) {
      form.isChanged = () => _dirty;
      form.setSave(_canSave ? () => unawaited(_save()) : null);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: _body(),
      );
    }
    // NO-FRAME: New category (Categories › +), the Edit category form with
    // the prototype's New category words.
    return V3AddSheetFrame(
      headerTitle: V3CategoryCopy.newTitle,
      hasUnsavedInput: _name.text.trim().isNotEmpty,
      onCloseConfirmed: () => Navigator.of(context).pop(),
      child: _body(),
    );
  }
}
