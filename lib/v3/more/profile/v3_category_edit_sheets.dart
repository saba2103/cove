import 'package:flutter/material.dart';

import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../spends/category_edits.dart';
import '../../spends/spend_maths.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart' show V3TimeSheetActions;
import '../../widgets/v3_widgets.dart';
import 'v3_categories_page.dart' show V3CategoriesCopy;

// `V3.10g`, PROPOSED (findings 12 and 14). Every string is NO-FRAME (Ancy
// confirms). Built from the rule 6 sheet pattern (V3Sheet, caps label,
// underline field, V3TimeSheetActions) as on the New category sheet.

enum V3CategoryAction { rename, remove }

/// NO-FRAME: category actions sheet (Categories › the pencil on a row after
/// the eight): Rename and Remove.
class V3CategoryActionsSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_category_actions');
  static const ValueKey<String> renameKey = ValueKey(
    'v3_category_actions_rename',
  );
  static const ValueKey<String> removeKey = ValueKey(
    'v3_category_actions_remove',
  );

  final String label;
  const V3CategoryActionsSheet({super.key, required this.label});

  static Future<V3CategoryAction?> show(BuildContext context, String label) =>
      V3Sheet.show<V3CategoryAction>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3CategoryActionsSheet(label: label),
      );

  @override
  Widget build(BuildContext context) => V3Sheet(
    key: sheetKey,
    title: label,
    onDismiss: () => Navigator.of(context).pop(),
    child: V3TimeSheetActions(
      first: V3Button.secondary(
        key: renameKey,
        label: V3CategoriesCopy.rename,
        size: V3ButtonSize.compact,
        expand: true,
        onPressed: () => Navigator.of(context).pop(V3CategoryAction.rename),
      ),
      second: V3Button.secondary(
        key: removeKey,
        label: V3CategoriesCopy.remove,
        size: V3ButtonSize.compact,
        expand: true,
        onPressed: () => Navigator.of(context).pop(V3CategoryAction.remove),
      ),
    ),
  );
}

/// NO-FRAME: Rename sheet (Categories › Rename): the name field, prefilled.
/// A blank name keeps Save off; a name another category has (case and
/// spaces ignored) shows "That category already exists".
class V3RenameCategorySheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_rename_category');
  static const ValueKey<String> nameKey = ValueKey('v3_rename_category_name');
  static const ValueKey<String> saveKey = ValueKey('v3_rename_category_save');

  final String label;
  final List<String> existing;

  const V3RenameCategorySheet({
    super.key,
    required this.label,
    required this.existing,
  });

  /// The new name, or `null` when closed.
  static Future<String?> show(
    BuildContext context, {
    required String label,
    required List<String> existing,
  }) => V3Sheet.show<String>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => V3RenameCategorySheet(label: label, existing: existing),
  );

  @override
  State<V3RenameCategorySheet> createState() => _V3RenameCategorySheetState();
}

class _V3RenameCategorySheetState extends State<V3RenameCategorySheet> {
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.label,
  );
  final FocusNode _focus = FocusNode();
  bool _taken = false;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save() {
    final problem = checkV3CategoryName(
      _name.text,
      existing: widget.existing,
      renaming: widget.label,
    );
    if (problem != null) {
      setState(() => _taken = problem == V3CategoryNameProblem.taken);
      return;
    }
    Navigator.of(context).pop(cleanV3CategoryName(_name.text));
  }

  @override
  Widget build(BuildContext context) => V3DiscardGuard(
    key: _guard,
    isChanged: () => _name.text != widget.label,
    child: _buildSheet(),
  );

  Widget _buildSheet() => V3Sheet(
    key: V3RenameCategorySheet.sheetKey,
    title: V3CategoriesCopy.renameTitle,
    onDismiss: () => _guard.currentState?.requestClose(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3IncomeUnderlineTextField(
          fieldKey: V3RenameCategorySheet.nameKey,
          capsLabel: V3CategoriesCopy.nameCaps,
          semanticLabel: 'Category name',
          hintText: 'Name',
          controller: _name,
          focusNode: _focus,
          onChanged: (_) => setState(() => _taken = false),
        ),
        if (_taken) ...[
          const SizedBox(height: V3Space.sm),
          Text(
            V3CategoriesCopy.taken,
            style: V3Text.secondary.copyWith(color: V3Colors.burnt),
          ),
        ],
        const SizedBox(height: V3Space.pageMargin),
        V3Button.primary(
          key: V3RenameCategorySheet.saveKey,
          label: V3CategoriesCopy.save,
          expand: true,
          onPressed: _name.text.trim().isEmpty ? null : _save,
        ),
      ],
    ),
  );
}

/// "Where should these go?" (Categories › Remove, on a category that has
/// spends or bills): how many records use it, the other categories to move
/// them to, "Move and remove" and "Cancel". A pop-up (V3.14a; Figma
/// `692:13408` draws it; its words stay NO-FRAME until Ancy confirms).
class V3MoveCategorySheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_move_category');
  static const ValueKey<String> moveKey = ValueKey('v3_move_category_go');
  static const ValueKey<String> cancelKey = ValueKey('v3_move_category_cancel');
  static ValueKey<String> chipKey(String label) =>
      ValueKey('v3_move_category_to_${label.toLowerCase()}');

  final String label;
  final V3CategoryUsage usage;
  final List<V3SpendCategoryOption> options;

  const V3MoveCategorySheet({
    super.key,
    required this.label,
    required this.usage,
    required this.options,
  });

  /// The category the records go to, or `null` on Cancel.
  static Future<String?> show(
    BuildContext context, {
    required String label,
    required V3CategoryUsage usage,
    required List<V3SpendCategoryOption> options,
  }) => V3Popup.show<String>(
    context: context,
    barrierLabel: V3CategoriesCopy.cancel,
    builder: (_) => V3MoveCategorySheet(
      label: label,
      usage: usage,
      options: [
        for (final o in options)
          if (v3CategoryKey(o.label) != v3CategoryKey(label)) o,
      ],
    ),
  );

  @override
  State<V3MoveCategorySheet> createState() => _V3MoveCategorySheetState();
}

class _V3MoveCategorySheetState extends State<V3MoveCategorySheet> {
  String? _to;

  @override
  Widget build(BuildContext context) {
    final u = widget.usage;
    return V3Popup(
      key: V3MoveCategorySheet.sheetKey,
      semanticLabel: V3CategoriesCopy.moveTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              V3CategoriesCopy.moveTitle,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          Text(
            V3CategoriesCopy.usageLine(widget.label, u.spends, u.bills),
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          if (u.budgetMonths > 0) ...[
            const SizedBox(height: V3Space.sm),
            Text(
              V3CategoriesCopy.budgetGoes,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
          const SizedBox(height: V3Space.lg),
          Text(
            V3CategoriesCopy.moveCaps,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.xs,
            children: [
              for (final o in widget.options)
                V3Chip(
                  key: V3MoveCategorySheet.chipKey(o.label),
                  label: o.label,
                  selected: _to == o.label,
                  onSelected: (_) => setState(() => _to = o.label),
                ),
            ],
          ),
          const SizedBox(height: V3Space.pageMargin),
          // Stacked: side by side, "Move and remove" wraps at 393.
          V3Button.primary(
            key: V3MoveCategorySheet.moveKey,
            label: V3CategoriesCopy.moveButton,
            size: V3ButtonSize.compact,
            expand: true,
            onPressed: _to == null
                ? null
                : () => Navigator.of(context).pop(_to),
          ),
          const SizedBox(height: V3Space.sm),
          V3Button.secondary(
            key: V3MoveCategorySheet.cancelKey,
            label: V3CategoriesCopy.cancel,
            size: V3ButtonSize.compact,
            expand: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
