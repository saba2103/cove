import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_chip.dart';
import '../widgets/v3_sheet.dart';

/// Maximum number of recent category spend notes offered as quick chips on
/// [V3SpendNoteSheet] (`486:15782`, `spends.js:291`).
const int kMaxRecentSpendNoteChips = 4;

/// Computes up to [limit] deduplicated recent spend titles in [category] from
/// [expenses] (newest first, excluding bare category-name fallback titles).
List<String> recentCategorySpendNotes({
  required String category,
  required Iterable<LocalExpense> expenses,
  int limit = kMaxRecentSpendNoteChips,
}) {
  if (limit <= 0) return const <String>[];

  final targetCanonical = resolveV3SpendCategory(category);
  final targetNorm = normalizeSpendTitleForComparison(category);
  final sorted = sortSpendsByDateDesc(expenses);

  final seen = <String>{};
  final results = <String>[];

  for (final exp in sorted) {
    if (!isDayToDaySpend(exp)) continue;

    final sameCategory = targetCanonical != null
        ? resolveV3SpendCategory(exp.category) == targetCanonical
        : normalizeSpendTitleForComparison(
              resolveSpendCategoryLabel(exp.category),
            ) ==
            targetNorm;
    if (!sameCategory) continue;

    final trimmedTitle = exp.title.trim();
    final normTitle = normalizeSpendTitleForComparison(trimmedTitle);
    if (normTitle.isEmpty || normTitle == targetNorm) continue;
    if (!seen.add(normTitle)) continue;

    results.add(trimmedTitle);
    if (results.length >= limit) break;
  }

  return List<String>.unmodifiable(results);
}

/// Note bottom sheet opened from the `Note` row on Step 2 of Add a spend
/// (`V3.2e` item 4; Figma `486:15713` / `486:15769` `Picker sheet · Note`,
/// `spends.js:300–301`).
///
/// - `Note` is the spend's `title` (`LocalExpenses.title`). When left empty,
///   saving Step 2 falls back to the chosen category name as the spend's title.
/// - Shows `"Add a note"` (`V3Text.sheetTitle`), `NOTE` caps label, `22dp`
///   Medium `Urbanist` text field (`"Where, or what for"` placeholder, `1.5dp`
///   `burnt` cursor, `1.5dp` `ink` underline), and `RECENT` category chips.
class V3SpendNoteSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spend_note_sheet');
  static const ValueKey<String> textFieldKey =
      ValueKey<String>('v3_spend_note_input');

  static ValueKey<String> recentChipKey(String note) =>
      ValueKey<String>('v3_spend_note_recent_$note');

  final String initialNote;
  final String category;
  final ValueChanged<String> onSubmit;
  final bool autofocus;

  const V3SpendNoteSheet({
    super.key,
    required this.initialNote,
    required this.category,
    required this.onSubmit,
    this.autofocus = true,
  });

  /// Presents [V3SpendNoteSheet] over [V3Colors.scrim] and resolves to the
  /// trimmed note string when submitted, picked from `RECENT`, or dismissed.
  static Future<String?> show({
    required BuildContext context,
    required String initialNote,
    required String category,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Save note',
      builder: (dialogContext) => V3SpendNoteSheet(
        initialNote: initialNote,
        category: category,
        onSubmit: (value) => Navigator.of(dialogContext).pop(value),
      ),
    );
  }

  @override
  ConsumerState<V3SpendNoteSheet> createState() => _V3SpendNoteSheetState();
}

class _V3SpendNoteSheetState extends ConsumerState<V3SpendNoteSheet> {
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

  void _commit(String rawValue) {
    if (_submitted) return;
    _submitted = true;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onSubmit(rawValue.trim());
  }

  void _commitCurrentText() => _commit(_controller.text);

  @override
  Widget build(BuildContext context) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final recentNotes = recentCategorySpendNotes(
      category: widget.category,
      expenses: allSpends,
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final wrapRecent = textScale > 1.35;

    final inputTextStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.ink,
        )
        .resolveBold(context);

    final hintTextStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.midText,
        )
        .resolveBold(context);

    return V3Sheet(
      key: V3SpendNoteSheet.sheetKey,
      onDismiss: _commitCurrentText,
      childHorizontalPadding: 0.0,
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
                    'Add a note',
                    style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.md),
                Container(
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
                            style: V3Text.widgetCaps
                                .copyWith(color: V3Colors.graphite),
                          ),
                        ),
                      ),
                      Semantics(
                        label: 'Note',
                        child: TextField(
                          key: V3SpendNoteSheet.textFieldKey,
                          controller: _controller,
                          autofocus: widget.autofocus,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          maxLines: textScale > 1.0 ? null : 1,
                          cursorColor: V3Colors.burnt,
                          cursorWidth: V3Size.iconStroke,
                          style: inputTextStyle,
                          decoration: InputDecoration(
                            isCollapsed: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            contentPadding: EdgeInsets.only(
                              top: V3Text.widgetCaps.fontSize! *
                                      V3Text.widgetCaps.height! *
                                      textScale +
                                  V3Space.navPadding,
                              bottom: V3Space.sheetTopPadding,
                            ),
                            hintText: 'Where, or what for',
                            hintStyle: hintTextStyle,
                          ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _commitCurrentText(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (recentNotes.isNotEmpty) ...[
            const SizedBox(height: V3Space.md),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
              child: Text(
                'RECENT',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            const SizedBox(height: V3Space.sm),
            if (wrapRecent)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
                child: Wrap(
                  spacing: V3Space.sm,
                  runSpacing: V3Space.xs,
                  children: [
                    for (final recent in recentNotes)
                      _buildRecentChip(recent),
                  ],
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
                child: Row(
                  children: [
                    for (var i = 0; i < recentNotes.length; i++) ...[
                      if (i > 0) const SizedBox(width: V3Space.sm),
                      _buildRecentChip(recentNotes[i]),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentChip(String recent) {
    final isSelected = normalizeSpendTitleForComparison(_controller.text) ==
        normalizeSpendTitleForComparison(recent);
    return V3Chip(
      key: V3SpendNoteSheet.recentChipKey(recent),
      label: recent,
      selected: isSelected,
      onSelected: (_) => _commit(recent),
    );
  }
}
