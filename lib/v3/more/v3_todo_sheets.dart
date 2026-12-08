import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../sync/db/app_database.dart';
import '../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../time/habits/habits_data.dart' show formatDayMonth;
import '../widgets/v3_widgets.dart';
import 'todo_data.dart';

// The To-do sheets (`V3.8c`): the V3.2c sheet pattern (caps labels, chips,
// one burnt button) and rule 6. The list name, list menu and delete-list
// confirm are pop-ups (V3.14a).

class _Caps extends StatelessWidget {
  final String text;
  const _Caps(this.text);

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    ),
  );
}

/// A list's name: "New list" (from the "+ New list" chip) or "Rename".
/// Returns the trimmed name, or null when closed. A pop-up (V3.14a; frames
/// `692:46154` and `692:46171`) that asks "Discard this?" once touched.
class V3TodoListNameSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_list_name_sheet');
  static const ValueKey<String> fieldKey = ValueKey('v3_todo_list_name_field');
  static const ValueKey<String> saveKey = ValueKey('v3_todo_list_name_save');

  final String? initial;
  const V3TodoListNameSheet({super.key, this.initial});

  static Future<String?> show(BuildContext context, {String? initial}) =>
      V3Popup.show<String>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3TodoListNameSheet(initial: initial),
      );

  @override
  State<V3TodoListNameSheet> createState() => _V3TodoListNameSheetState();
}

class _V3TodoListNameSheetState extends State<V3TodoListNameSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial ?? '',
  );
  final FocusNode _focus = FocusNode();

  bool get _isNew => widget.initial == null;
  String get _value => _name.text.trim();
  bool get _canSave =>
      _value.isNotEmpty && _value != (widget.initial ?? '').trim();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _isNew ? 'New list' : 'Rename list';
    return V3DiscardGuard(
      isChanged: () => _value != (widget.initial ?? '').trim(),
      child: V3Popup(
        key: V3TodoListNameSheet.sheetKey,
        semanticLabel: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Caps(label),
            const SizedBox(height: V3Space.sm),
            Text(
              _isNew ? 'What’s the list for?' : widget.initial!,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
            const SizedBox(height: V3Space.md),
            V3IncomeUnderlineTextField(
              fieldKey: V3TodoListNameSheet.fieldKey,
              capsLabel: 'NAME',
              semanticLabel: 'List name',
              hintText: _isNew ? 'Groceries, Diwali, Goa trip' : 'List name',
              controller: _name,
              focusNode: _focus,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: V3Space.pageMargin),
            V3Button.primary(
              key: V3TodoListNameSheet.saveKey,
              label: _isNew ? 'Add list' : 'Save',
              expand: true,
              onPressed: _canSave
                  ? () => Navigator.of(context).pop(_value)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// What the list menu chose.
enum V3TodoListAction { rename, archive, delete, archived }

/// The list menu: Rename, Archive, Delete this list, and Archived at the foot.
/// A pop-up (V3.14a; frame `692:46186`). The "Archived" row is V3.9f
/// (PROPOSED, d26).
class V3TodoListMenuSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_list_menu');
  static ValueKey<String> actionKey(V3TodoListAction a) =>
      ValueKey('v3_todo_list_menu_${a.name}');

  final String listName;
  const V3TodoListMenuSheet({super.key, required this.listName});

  static Future<V3TodoListAction?> show(
    BuildContext context, {
    required String listName,
  }) => V3Popup.show<V3TodoListAction>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => V3TodoListMenuSheet(listName: listName),
  );

  @override
  Widget build(BuildContext context) {
    Widget row(
      V3TodoListAction a,
      String label, {
      Color color = V3Colors.ink,
    }) => V3Row(
      key: actionKey(a),
      title: label,
      titleWidget: Text(label, style: V3Text.rowTitle.copyWith(color: color)),
      showSeparator: a != V3TodoListAction.archived,
      onTap: () => Navigator.of(context).pop(a),
    );
    return V3Popup(
      key: sheetKey,
      semanticLabel: listName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Caps(listName),
          const SizedBox(height: V3Space.sm),
          row(V3TodoListAction.rename, 'Rename list'),
          V3Row(
            key: actionKey(V3TodoListAction.archive),
            title: 'Archive list',
            subLine: 'Done with it? It moves to Archived.',
            onTap: () => Navigator.of(context).pop(V3TodoListAction.archive),
          ),
          row(V3TodoListAction.delete, 'Delete list', color: V3Colors.burnt),
          row(V3TodoListAction.archived, 'Archived'),
        ],
      ),
    );
  }
}

/// "Delete this list?" asks once and says what happens to its to-dos
/// (rule 6). A [V3ConfirmPopup] (V3.14a; frame `692:46201`).
class V3TodoDeleteListSheet extends StatelessWidget {
  static const ValueKey<String> popupKey = ValueKey(
    'v3_todo_delete_list_popup',
  );
  static const ValueKey<String> confirmKey = ValueKey('v3_todo_delete_list');
  static const ValueKey<String> keepKey = ValueKey('v3_todo_keep_list');

  final String listName;
  final int itemCount;
  final String? partnerName;

  const V3TodoDeleteListSheet({
    super.key,
    required this.listName,
    required this.itemCount,
    this.partnerName,
  });

  /// "Its 3 to-dos go too, for both of you." / "It has no to-dos."
  static String bodyFor(int itemCount, String? partnerName) {
    if (itemCount == 0) return 'It has no to-dos.';
    final what = itemCount == 1
        ? 'Its 1 to-do goes'
        : 'Its $itemCount to-dos go';
    final who = (partnerName == null || partnerName.trim().isEmpty)
        ? ''
        : ', for both of you';
    return '$what too$who.';
  }

  static Future<bool> show(
    BuildContext context, {
    required String listName,
    required int itemCount,
    String? partnerName,
  }) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (_) => V3TodoDeleteListSheet(
        listName: listName,
        itemCount: itemCount,
        partnerName: partnerName,
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
    key: popupKey,
    question: 'Delete this list?',
    title: listName,
    line: bodyFor(itemCount, partnerName),
    yesLabel: 'Delete list',
    noLabel: 'Keep it',
    yesKey: confirmKey,
    noKey: keepKey,
  );
}

/// Who a to-do is for, in the item sheet.
enum V3TodoWho { you, partner, nobody }

/// What the item sheet returns.
@immutable
class V3TodoItemEdit {
  final bool delete;
  final String title;
  final String notes;
  final DateTime? dueDate;

  /// The new `owner` value; [ownerChanged] false keeps the stored one (a v2
  /// "both" or "either" stays as it was).
  final String? owner;
  final bool ownerChanged;
  final int? estimateMinutes;
  final String listId;

  const V3TodoItemEdit({
    this.delete = false,
    required this.title,
    required this.notes,
    required this.dueDate,
    required this.owner,
    required this.ownerChanged,
    required this.estimateMinutes,
    required this.listId,
  });

  const V3TodoItemEdit.deleted()
    : delete = true,
      title = '',
      notes = '',
      dueDate = null,
      owner = null,
      ownerChanged = false,
      estimateMinutes = null,
      listId = '';
}

/// The item sheet: title, notes, due date, who, "Takes", list, delete.
// NO-FRAME: to-do detail sheet (restyled from the v2 ListItemDetailSheet; the
// prototype's "Hold a to-do" sheet has only the title, List chips, Save and
// "Delete this to-do"). Notes, Due, Who and Takes have no frame.
class V3TodoItemSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_item_sheet');
  static const ValueKey<String> titleKey = ValueKey('v3_todo_item_title');
  static const ValueKey<String> notesKey = ValueKey('v3_todo_item_notes');
  static const ValueKey<String> dueKey = ValueKey('v3_todo_item_due');
  static const ValueKey<String> noDueKey = ValueKey('v3_todo_item_no_due');
  static const ValueKey<String> otherKey = ValueKey('v3_todo_item_takes_other');
  static const ValueKey<String> otherFieldKey = ValueKey(
    'v3_todo_item_takes_other_field',
  );
  static const ValueKey<String> saveKey = ValueKey('v3_todo_item_save');
  static const ValueKey<String> deleteKey = ValueKey('v3_todo_item_delete');
  static ValueKey<String> takesKey(int m) => ValueKey('v3_todo_item_takes_$m');
  static ValueKey<String> whoKey(V3TodoWho w) =>
      ValueKey('v3_todo_item_who_${w.name}');
  static ValueKey<String> listKey(String id) =>
      ValueKey('v3_todo_item_list_$id');

  final LocalListItem item;
  final List<LocalList> lists;
  final String viewerId;
  final String? partnerId;
  final String? partnerName;

  /// "you" or the partner's name, for the caps line.
  final String addedBy;
  final DateTime today;

  /// V3.14j: the form inside the to-do's item sheet ([V3TodoItem]): the
  /// bar's Save replaces the burnt button, and Delete asks once first.
  final V3ItemForm? form;
  final Future<void> Function(V3TodoItemEdit edit)? onSave;
  final Future<void> Function()? onDelete;

  const V3TodoItemSheet({
    super.key,
    required this.item,
    required this.lists,
    required this.viewerId,
    required this.partnerId,
    required this.partnerName,
    required this.addedBy,
    required this.today,
    this.form,
    this.onSave,
    this.onDelete,
  });

  @override
  State<V3TodoItemSheet> createState() => _V3TodoItemSheetState();
}

class _V3TodoItemSheetState extends State<V3TodoItemSheet> {
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.item.title,
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.item.notes ?? '',
  );
  late final TextEditingController _other = TextEditingController(
    text: _isChoice(widget.item.estimateMinutes)
        ? ''
        : (widget.item.estimateMinutes?.toString() ?? ''),
  );
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _notesFocus = FocusNode();
  final FocusNode _otherFocus = FocusNode();

  late DateTime? _due = widget.item.dueDate?.toLocal();
  late String? _owner = widget.item.owner;
  bool _ownerChanged = false;
  late int? _estimate = widget.item.estimateMinutes;
  late bool _otherOn =
      widget.item.estimateMinutes != null &&
      !_isChoice(widget.item.estimateMinutes);
  late String _listId = widget.item.listId;

  static bool _isChoice(int? m) =>
      m != null && kTodoEstimateChoices.contains(m);

  bool get _hasPartner =>
      widget.partnerName != null && widget.partnerName!.trim().isNotEmpty;

  V3TodoWho? get _who {
    final o = _owner?.trim();
    if (o == null || o.isEmpty) return V3TodoWho.nobody;
    if (o == widget.viewerId || o == 'me' || o == 'local_user') {
      return V3TodoWho.you;
    }
    if (o == widget.partnerId || o == 'partner') return V3TodoWho.partner;
    return null; // "both" / "either" from v2: no single chip.
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _other.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    _otherFocus.dispose();
    super.dispose();
  }

  void _setWho(V3TodoWho w) => setState(() {
    _ownerChanged = true;
    _owner = switch (w) {
      V3TodoWho.you => widget.viewerId,
      V3TodoWho.partner => widget.partnerId ?? 'partner',
      V3TodoWho.nobody => null,
    };
  });

  Future<void> _pickDue() async {
    final first = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? first,
      firstDate: (_due != null && _due!.isBefore(first)) ? _due! : first,
      lastDate: DateTime(first.year + 5, first.month, first.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _due = DateTime(picked.year, picked.month, picked.day));
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    var estimate = _estimate;
    if (_otherOn) {
      final v = int.tryParse(_other.text.trim());
      estimate = (v == null || v <= 0)
          ? null
          : v.clamp(1, kTodoEstimateMaxMinutes);
    }
    final edit = V3TodoItemEdit(
      title: title,
      notes: _notes.text.trim(),
      dueDate: _due,
      owner: _owner,
      ownerChanged: _ownerChanged,
      estimateMinutes: estimate,
      listId: _listId,
    );
    final form = widget.form;
    if (form == null) {
      Navigator.of(context).pop(edit);
      return;
    }
    unawaited(_saveInSheet(form, edit));
  }

  bool _saving = false;

  Future<void> _saveInSheet(V3ItemForm form, V3TodoItemEdit edit) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave?.call(edit);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    form.saved();
  }

  /// Delete this to-do: asks once (PROPOSED 2), then the page deletes it
  /// with Undo in its toast.
  Future<void> _delete() async {
    final form = widget.form;
    if (form == null) {
      Navigator.of(context).pop(const V3TodoItemEdit.deleted());
      return;
    }
    final title = widget.item.title.trim();
    final ok = await V3DeleteConfirm.ask(
      context,
      kind: V3DeleteKind.todo,
      name: title,
    );
    if (!ok || !mounted) return;
    form.closeSheet();
    await widget.onDelete?.call();
  }

  bool get _changed =>
      _title.text != widget.item.title ||
      _notes.text != (widget.item.notes ?? '');

  @override
  Widget build(BuildContext context) {
    final who = _who;
    final form = widget.form;
    if (form != null) {
      form.isChanged = () => _changed;
      form.setSave(_title.text.trim().isEmpty || _saving ? null : _save);
      return Padding(
        key: V3TodoItemSheet.sheetKey,
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: _fields(who),
      );
    }
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _changed,
      child: _buildSheet(who),
    );
  }

  Widget _buildSheet(V3TodoWho? who) {
    return V3Sheet(
      key: V3TodoItemSheet.sheetKey,
      capsLabel: 'To-do · added by ${widget.addedBy}',
      onDismiss: () => _guard.currentState?.requestClose(),
      child: _fields(who),
    );
  }

  Widget _fields(V3TodoWho? who) {
    final inSheet = widget.form != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3IncomeUnderlineTextField(
          fieldKey: V3TodoItemSheet.titleKey,
          capsLabel: 'TO-DO',
          semanticLabel: 'To-do',
          hintText: 'What needs doing?',
          controller: _title,
          focusNode: _titleFocus,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),
        V3IncomeUnderlineTextField(
          fieldKey: V3TodoItemSheet.notesKey,
          capsLabel: 'NOTES',
          semanticLabel: 'Notes',
          hintText: 'Notes (optional)',
          controller: _notes,
          focusNode: _notesFocus,
        ),
        const SizedBox(height: V3Space.lg),
        const _Caps('Due'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          children: [
            V3Chip(
              key: V3TodoItemSheet.noDueKey,
              label: 'No date',
              selected: _due == null,
              onSelected: (_) => setState(() => _due = null),
            ),
            V3Chip(
              key: V3TodoItemSheet.dueKey,
              label: _due == null ? 'Pick a date' : formatDayMonth(_due!),
              monoFigures: true,
              selected: _due != null,
              onSelected: (_) => _pickDue(),
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        const _Caps('Who'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          children: [
            V3Chip(
              key: V3TodoItemSheet.whoKey(V3TodoWho.you),
              label: 'You',
              selected: who == V3TodoWho.you,
              onSelected: (_) => _setWho(V3TodoWho.you),
            ),
            if (_hasPartner)
              V3Chip(
                key: V3TodoItemSheet.whoKey(V3TodoWho.partner),
                label: widget.partnerName!.trim(),
                selected: who == V3TodoWho.partner,
                onSelected: (_) => _setWho(V3TodoWho.partner),
              ),
            V3Chip(
              key: V3TodoItemSheet.whoKey(V3TodoWho.nobody),
              label: 'Nobody',
              selected: who == V3TodoWho.nobody,
              onSelected: (_) => _setWho(V3TodoWho.nobody),
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        const _Caps('Takes'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          children: [
            for (final m in kTodoEstimateChoices)
              V3Chip(
                key: V3TodoItemSheet.takesKey(m),
                label: '$m min',
                monoFigures: true,
                selected: !_otherOn && _estimate == m,
                onSelected: (_) => setState(() {
                  _otherOn = false;
                  _estimate = _estimate == m ? null : m;
                }),
              ),
            V3Chip(
              key: V3TodoItemSheet.otherKey,
              label: 'Other',
              selected: _otherOn,
              onSelected: (_) {
                setState(() => _otherOn = !_otherOn);
                if (_otherOn) _otherFocus.requestFocus();
              },
            ),
          ],
        ),
        if (_otherOn) ...[
          const SizedBox(height: V3Space.xs),
          Semantics(
            label: 'Minutes',
            child: TextField(
              key: V3TodoItemSheet.otherFieldKey,
              controller: _other,
              focusNode: _otherFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: V3Text.monoSmall.copyWith(color: V3Colors.ink),
              cursorColor: V3Colors.burnt,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'min',
                hintStyle: V3Text.secondary.copyWith(color: V3Colors.midText),
                suffixText: 'min',
                suffixStyle: V3Text.secondary.copyWith(
                  color: V3Colors.graphite,
                ),
              ),
            ),
          ),
        ],
        if (widget.lists.length > 1) ...[
          const SizedBox(height: V3Space.md),
          const _Caps('List'),
          const SizedBox(height: V3Space.xs),
          Wrap(
            spacing: V3Space.sm,
            children: [
              for (final l in widget.lists)
                V3Chip(
                  key: V3TodoItemSheet.listKey(l.id),
                  label: l.name,
                  selected: _listId == l.id,
                  onSelected: (_) => setState(() => _listId = l.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: V3Space.pageMargin),
        if (!inSheet) ...[
          V3Button.primary(
            key: V3TodoItemSheet.saveKey,
            label: 'Save',
            expand: true,
            onPressed: _title.text.trim().isEmpty ? null : _save,
          ),
          const SizedBox(height: V3Space.xs),
        ],
        V3DeleteLink(
          buttonKey: V3TodoItemSheet.deleteKey,
          label: 'Delete this to-do',
          onPressed: () => unawaited(_delete()),
        ),
      ],
    );
  }
}

/// V3.14j (changes 27 and 34): a to-do as an item sheet over the To-do page.
/// The view is read only; the pencil turns the same sheet into the to-do's
/// form (Cancel · Edit to-do · Save) with Delete this to-do at its end,
/// which asks once and leaves Undo in the page's toast.
// NO-FRAME: the to-do view (no frame shows a to-do opened). Built from the
// form's own fields as V3ViewRow rows; the form is the V3.8c sheet's.
abstract final class V3TodoItem {
  static const String editTitle = 'Edit to-do';
  static const ValueKey<String> viewKey = ValueKey<String>('v3_todo_view');
  static const ValueKey<String> editKey = ValueKey<String>('v3_todo_edit');

  /// [onSave] writes the edit and returns the item as it now is (the view
  /// shows it); [onDelete] deletes with Undo on the page.
  static V3ItemPage page({
    required LocalListItem item,
    required List<LocalList> lists,
    required String viewerId,
    required String? partnerId,
    required String? partnerName,
    required String addedBy,
    required DateTime today,
    required Future<({LocalListItem item, String message})?> Function(
      V3TodoItemEdit edit,
    )
    onSave,
    required Future<void> Function() onDelete,
  }) {
    final live = ValueNotifier<LocalListItem>(item);
    return V3ItemPage(
      id: 'todo:${item.id}',
      name: item.title.trim().isEmpty ? 'To-do' : item.title.trim(),
      editTitle: editTitle,
      editKey: editKey,
      view: (_) => ValueListenableBuilder<LocalListItem>(
        valueListenable: live,
        builder: (_, i, _) => V3TodoView(
          item: i,
          lists: lists,
          viewerId: viewerId,
          partnerId: partnerId,
          partnerName: partnerName,
          addedBy: addedBy,
        ),
      ),
      edit: (_, form) => V3TodoItemSheet(
        key: ValueKey<String>('v3_todo_form_${item.id}'),
        item: live.value,
        lists: lists,
        viewerId: viewerId,
        partnerId: partnerId,
        partnerName: partnerName,
        addedBy: addedBy,
        today: today,
        form: form,
        onSave: (edit) async {
          final res = await onSave(edit);
          if (res == null) return;
          live.value = res.item;
          form.toastHost?.show(CoveToastEntry(message: res.message));
        },
        onDelete: onDelete,
      ),
    );
  }
}

/// The read-only to-do: who added it, its title, then one row per field.
class V3TodoView extends StatelessWidget {
  final LocalListItem item;
  final List<LocalList> lists;
  final String viewerId;
  final String? partnerId;
  final String? partnerName;
  final String addedBy;

  const V3TodoView({
    super.key,
    required this.item,
    required this.lists,
    required this.viewerId,
    required this.partnerId,
    required this.partnerName,
    required this.addedBy,
  });

  String? get _who {
    final o = item.owner?.trim();
    if (o == null || o.isEmpty) return 'Nobody';
    if (o == viewerId || o == 'me' || o == 'local_user') return 'You';
    if (o == partnerId || o == 'partner') {
      final p = partnerName?.trim() ?? '';
      return p.isEmpty ? null : p;
    }
    return 'Both';
  }

  @override
  Widget build(BuildContext context) {
    final due = item.dueDate?.toLocal();
    final list = lists.where((l) => l.id == item.listId).firstOrNull;
    final notes = item.notes?.trim();
    return Column(
      key: V3TodoItem.viewKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Caps('To-do · added by $addedBy'),
        const SizedBox(height: V3Space.xs),
        Semantics(
          header: true,
          child: Text(
            item.title,
            style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.md),
        V3ViewRow(label: 'Notes', value: notes),
        V3ViewRow(
          label: 'Due',
          value: due == null ? 'No date' : formatDayMonth(due),
          mono: due != null,
        ),
        V3ViewRow(label: 'Who', value: _who),
        V3ViewRow(
          label: 'Takes',
          value: item.estimateMinutes == null
              ? null
              : '${item.estimateMinutes} min',
          mono: true,
        ),
        V3ViewRow(label: 'List', value: list?.name, last: true),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}
