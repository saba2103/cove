import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../shell/v3_nav.dart';
import '../../spends/spend_maths.dart';
import '../../spends/category_edits.dart';
import '../../spends/spend_providers.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart' show V3TimeSwitch;
import '../../widgets/v3_widgets.dart';
import 'v3_category_edit_sheets.dart';
import 'v3_profile_pages.dart' show V3SettingsPageShell;

// `V3.9g`, PROPOSED (l01). Every string here is NO-FRAME (Ancy confirms).
// `V3.10g`, PROPOSED: the pencil on each row after the eight (rename,
// remove) and the named screen-reader actions. NO-FRAME.

/// Words on the Categories page and the New category sheet.
abstract final class V3CategoriesCopy {
  static const String title = 'Categories';
  static const String line = 'For spends and bills';
  static const String builtIn = 'Built in';
  static const String others = 'Others';
  static const String add = 'Add a category';
  static const String note =
      'A hidden category stays in totals and old spends. '
      'These choices stay on this phone.';
  static const String sheetTitle = 'New category';
  static const String nameCaps = 'NAME';
  static const String colourCaps = 'COLOUR';
  static const String addButton = 'Add';
  static const String taken = 'That category already exists';
  static const String grey = 'Grey';
  static String count(int n) => switch (n) {
    0 => 'No spends',
    1 => '1 spend',
    _ => '$n spends',
  };
  static String sub(int n, bool hidden) =>
      hidden ? '${count(n)} · Hidden' : count(n);
  static String added(String name) => '$name added';

  // `V3.10g`, PROPOSED: remove and rename (NO-FRAME, Ancy confirms).
  static const String rename = 'Rename';
  static const String remove = 'Remove';
  static const String renameTitle = 'Rename category';
  static const String save = 'Save';
  static const String moveTitle = 'Where should these go?';
  static const String moveCaps = 'MOVE TO';
  static const String moveButton = 'Move and remove';
  static const String cancel = 'Cancel';
  static const String budgetGoes = 'Its budget goes with it.';
  static String bills(int n) => n == 1 ? '1 bill' : '$n bills';
  static String usageLine(String name, int spends, int billCount) {
    final parts = [
      if (spends > 0) count(spends),
      if (billCount > 0) bills(billCount),
    ];
    return '$name has ${parts.join(' and ')}.';
  }

  static String removed(String name) => '$name removed';
  static String renamed(String name) => 'Renamed to $name';
  static String renameAction(String name) => 'Rename $name';
  static String removeAction(String name) => 'Remove $name';
  static String editButton(String name) => 'Rename or remove $name';
  static String hiddenToast(String name) => '$name hidden';
  static String shownToast(String name) => '$name shown';
}

/// NO-FRAME: Categories page (Profile and settings › Categories): every
/// category from [v3CategoriesProvider], hide or show, reorder the ones after
/// the eight, add a custom one. Built from the settings pages (V3Section,
/// V3Row, the Reminders switch).
class V3CategoriesPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_categories_page');
  static const ValueKey<String> addKey = ValueKey('v3_categories_add');
  static ValueKey<String> rowKey(String label) =>
      ValueKey('v3_categories_row_${label.toLowerCase()}');
  static ValueKey<String> upKey(String label) =>
      ValueKey('v3_categories_up_${label.toLowerCase()}');
  static ValueKey<String> downKey(String label) =>
      ValueKey('v3_categories_down_${label.toLowerCase()}');
  static ValueKey<String> editKey(String label) =>
      ValueKey('v3_categories_edit_${label.toLowerCase()}');

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3CategoriesPage({super.key, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: '/v3/profile/categories'),
      builder: (_) => V3CategoriesPage(onSelectNavPlace: onSelectNavPlace),
    ),
  );

  void _toggle(BuildContext context, WidgetRef ref, V3SpendCategoryOption c) {
    final notifier = ref.read(v3CategorySettingsProvider.notifier);
    final hide = !c.hidden;
    unawaited(notifier.setHidden(c.label, hide));
    V3ToastHost.maybeOf(context)?.show(
      CoveToastEntry(
        message: hide
            ? V3CategoriesCopy.hiddenToast(c.label)
            : V3CategoriesCopy.shownToast(c.label),
        undoLabel: 'Undo',
        onUndo: () => unawaited(notifier.setHidden(c.label, !hide)),
      ),
    );
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    V3SpendCategoryOption c,
  ) async {
    final toast = V3ToastHost.maybeOf(context);
    final to = await V3RenameCategorySheet.show(
      context,
      label: c.label,
      existing: [for (final o in ref.read(v3CategoriesProvider)) o.label],
    );
    if (to == null) return;
    final undo = await ref.read(v3CategoryEditorProvider).rename(c.label, to);
    if (undo == null) return;
    toast?.show(
      CoveToastEntry(
        message: V3CategoriesCopy.renamed(to),
        undoLabel: 'Undo',
        onUndo: () => unawaited(undo.undo()),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    V3SpendCategoryOption c,
  ) async {
    final toast = V3ToastHost.maybeOf(context);
    final editor = ref.read(v3CategoryEditorProvider);
    final usage = await editor.usage(c.label);
    String? to;
    if (usage.hasRecords) {
      if (!context.mounted) return;
      to = await V3MoveCategorySheet.show(
        context,
        label: c.label,
        usage: usage,
        options: ref.read(v3PickerCategoriesProvider),
      );
      if (to == null) return;
    }
    final undo = await editor.remove(c.label, moveTo: to);
    toast?.show(
      CoveToastEntry(
        message: V3CategoriesCopy.removed(c.label),
        undoLabel: 'Undo',
        onUndo: () => unawaited(undo.undo()),
      ),
    );
  }

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    V3SpendCategoryOption c,
  ) async {
    final action = await V3CategoryActionsSheet.show(context, c.label);
    if (action == null || !context.mounted) return;
    await switch (action) {
      V3CategoryAction.rename => _rename(context, ref, c),
      V3CategoryAction.remove => _remove(context, ref, c),
    };
  }

  void _move(WidgetRef ref, List<String> others, int from, int to) {
    final next = [...others];
    next.insert(to, next.removeAt(from));
    unawaited(ref.read(v3CategorySettingsProvider.notifier).setOrder(next));
  }

  Widget _arrow({
    required Key key,
    required V3IconKey icon,
    required String label,
    required VoidCallback? onTap,
  }) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      key: key,
      onTap: onTap,
      radius: V3Size.minTapTarget / 2,
      child: SizedBox.square(
        dimension: V3Size.minTapTarget,
        child: Center(
          child: V3Icons.of(
            icon,
            size: V3Size.chevron,
            color: onTap == null ? V3Colors.ghost : V3Colors.graphite,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );

  Widget _row(
    BuildContext context,
    WidgetRef ref,
    V3SpendCategoryOption c, {
    required bool last,
    Widget? arrows,
  }) => V3Row(
    key: rowKey(c.label),
    title: c.label,
    subLine: V3CategoriesCopy.sub(c.spendCount, c.hidden),
    leading: Container(
      width: V3Space.md,
      height: V3Space.md,
      decoration: BoxDecoration(color: c.markColor, shape: BoxShape.circle),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?arrows,
        V3TimeSwitch(on: !c.hidden),
      ],
    ),
    showSeparator: !last,
    customSemanticsActions: c.isCanonicalV3
        ? null
        : {
            CustomSemanticsAction(
              label: V3CategoriesCopy.renameAction(c.label),
            ): () =>
                unawaited(_rename(context, ref, c)),
            CustomSemanticsAction(
              label: V3CategoriesCopy.removeAction(c.label),
            ): () =>
                unawaited(_remove(context, ref, c)),
          },
    excludeTextWhenLabeled: true,
    semanticLabel:
        '${c.label}, ${V3CategoriesCopy.sub(c.spendCount, c.hidden)}, '
        '${c.hidden ? 'hidden' : 'shown'}',
    onTap: () => _toggle(context, ref, c),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(v3CategoriesProvider);
    final eight = [
      for (final c in all)
        if (c.isCanonicalV3) c,
    ];
    final others = [
      for (final c in all)
        if (!c.isCanonicalV3) c,
    ];
    final otherLabels = [for (final c in others) c.label];
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: V3CategoriesCopy.title,
      line: V3CategoriesCopy.line,
      onSelectNavPlace: onSelectNavPlace,
      children: [
        const V3Section(label: V3CategoriesCopy.builtIn),
        for (var i = 0; i < eight.length; i++)
          _row(context, ref, eight[i], last: i == eight.length - 1),
        if (others.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          const V3Section(label: V3CategoriesCopy.others),
          for (var i = 0; i < others.length; i++)
            _row(
              context,
              ref,
              others[i],
              last: i == others.length - 1,
              arrows: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _arrow(
                    key: upKey(others[i].label),
                    icon: V3IconKey.chevronUp,
                    label: 'Move ${others[i].label} up',
                    onTap: i == 0
                        ? null
                        : () => _move(ref, otherLabels, i, i - 1),
                  ),
                  _arrow(
                    key: downKey(others[i].label),
                    icon: V3IconKey.chevronDown,
                    label: 'Move ${others[i].label} down',
                    onTap: i == others.length - 1
                        ? null
                        : () => _move(ref, otherLabels, i, i + 1),
                  ),
                  _arrow(
                    key: editKey(others[i].label),
                    icon: V3IconKey.edit,
                    label: V3CategoriesCopy.editButton(others[i].label),
                    onTap: () => unawaited(_actions(context, ref, others[i])),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: V3Space.lg),
        V3Button.secondary(
          key: addKey,
          label: V3CategoriesCopy.add,
          expand: true,
          onPressed: () => unawaited(V3NewCategorySheet.show(context)),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          V3CategoriesCopy.note,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

/// The palette a custom category picks from: the eight v3 colours, then the
/// neutral `mid` token (`null`). Never an invented hue.
const List<V3SpendCategory?> kV3CategoryPalette = <V3SpendCategory?>[
  ...V3SpendCategory.chipOrder,
  null,
];

/// NO-FRAME: New category sheet (Categories › Add a category): a name and one
/// colour from [kV3CategoryPalette].
class V3NewCategorySheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_new_category_sheet');
  static const ValueKey<String> nameKey = ValueKey('v3_new_category_name');
  static const ValueKey<String> addKey = ValueKey('v3_new_category_add');
  static ValueKey<String> swatchKey(V3SpendCategory? s) =>
      ValueKey('v3_new_category_swatch_${s?.id ?? 'mid'}');

  const V3NewCategorySheet({super.key});

  static Future<void> show(BuildContext context) async {
    final name = await V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => const V3NewCategorySheet(),
    );
    if (name != null && context.mounted) {
      V3ToastHost.maybeOf(
        context,
      )?.show(CoveToastEntry(message: V3CategoriesCopy.added(name)));
    }
  }

  @override
  ConsumerState<V3NewCategorySheet> createState() => _V3NewCategorySheetState();
}

class _V3NewCategorySheetState extends ConsumerState<V3NewCategorySheet> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _focus = FocusNode();
  V3SpendCategory? _swatch;
  bool _error = false;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  Future<void> _close() async => _guard.currentState?.requestClose();

  Future<void> _add() async {
    final name = _name.text.trim();
    final ok = await ref
        .read(v3CategorySettingsProvider.notifier)
        .addCustom(
          name,
          _swatch,
          existing: [for (final c in ref.read(v3CategoriesProvider)) c.label],
        );
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = true);
      return;
    }
    Navigator.of(context).pop(name);
  }

  Widget _swatchButton(V3SpendCategory? s) {
    final selected = _swatch == s;
    final label = s?.label ?? V3CategoriesCopy.grey;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        key: V3NewCategorySheet.swatchKey(s),
        onTap: () => setState(() => _swatch = s),
        radius: V3Size.minTapTarget / 2,
        child: SizedBox.square(
          dimension: V3Size.minTapTarget,
          child: Center(
            child: Container(
              width: V3Space.xl,
              height: V3Space.xl,
              decoration: BoxDecoration(
                color: s?.color ?? V3Colors.mid,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: V3Colors.ink, width: 2)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _name.text.trim().isNotEmpty,
      child: _buildSheet(),
    );
  }

  Widget _buildSheet() {
    return V3Sheet(
      key: V3NewCategorySheet.sheetKey,
      title: V3CategoriesCopy.sheetTitle,
      onDismiss: _close,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3IncomeUnderlineTextField(
            fieldKey: V3NewCategorySheet.nameKey,
            capsLabel: V3CategoriesCopy.nameCaps,
            semanticLabel: 'Category name',
            hintText: 'Name',
            controller: _name,
            focusNode: _focus,
            onChanged: (_) => setState(() => _error = false),
          ),
          if (_error) ...[
            const SizedBox(height: V3Space.sm),
            Text(
              V3CategoriesCopy.taken,
              style: V3Text.secondary.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.lg),
          Text(
            V3CategoriesCopy.colourCaps,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          Wrap(
            children: [for (final s in kV3CategoryPalette) _swatchButton(s)],
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3NewCategorySheet.addKey,
            label: V3CategoriesCopy.addButton,
            expand: true,
            onPressed: _name.text.trim().isEmpty
                ? null
                : () => unawaited(_add()),
          ),
        ],
      ),
    );
  }
}
