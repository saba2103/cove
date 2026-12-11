import 'dart:async';

import 'package:flutter/material.dart';

import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../pickers/picker_maths.dart'
    show pickerTakesName, pickerWeekdayDayMonth;
import '../pickers/v3_choice_pickers.dart' show V3WhoPick, showV3WhoPicker;
import '../pickers/v3_row_pickers.dart' show showV3TakesPicker;
import '../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import '../time/add_plan/v3_pick_a_day_sheet.dart' show AddPlanRow;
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

/// Most characters a list name may hold (V3.19h).
const int kTodoListNameMax = 40;

/// Why a list name cannot be saved, or null when it can (V3.19h): empty,
/// longer than [kTodoListNameMax], or the name of another list (any case).
enum V3TodoListNameProblem { empty, tooLong, taken }

V3TodoListNameProblem? todoListNameProblem(
  String name, {
  Iterable<String> otherNames = const [],
}) {
  final v = name.trim();
  if (v.isEmpty) return V3TodoListNameProblem.empty;
  if (v.characters.length > kTodoListNameMax) {
    return V3TodoListNameProblem.tooLong;
  }
  final low = v.toLowerCase();
  if (otherNames.any((n) => n.trim().toLowerCase() == low)) {
    return V3TodoListNameProblem.taken;
  }
  return null;
}

/// A list's name: "New list" (from the "+ New list" chip) or "Rename list".
/// Returns the trimmed name, or null when closed. A pop-up (V3.14a; frames
/// `692:46154` and `692:46171`, prototype `wave9.js` `dv_newList`) that asks
/// "Discard this?" once touched.
class V3TodoListNameSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_list_name_sheet');
  static const ValueKey<String> fieldKey = ValueKey('v3_todo_list_name_field');
  static const ValueKey<String> saveKey = ValueKey('v3_todo_list_name_save');
  static const ValueKey<String> lineKey = ValueKey('v3_todo_list_name_line');
  static const ValueKey<String> takenKey = ValueKey('v3_todo_list_name_taken');

  /// The frame's line under the field.
  static const String line = 'Both of you see it and can add to it.';

  // PROPOSED (V3.19h, no frame): the duplicate-name line, from Edit
  // category's "That category already exists".
  static const String taken = 'That list already exists';

  final String? initial;

  /// The names of the home's other lists (shown and archived): a name
  /// already used cannot be saved.
  final Iterable<String> otherNames;

  const V3TodoListNameSheet({
    super.key,
    this.initial,
    this.otherNames = const [],
  });

  static Future<String?> show(
    BuildContext context, {
    String? initial,
    Iterable<String> otherNames = const [],
  }) => V3Popup.show<String>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) =>
        V3TodoListNameSheet(initial: initial, otherNames: otherNames),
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
  V3TodoListNameProblem? get _problem => todoListNameProblem(
    _value,
    otherNames: widget.otherNames.where(
      (n) =>
          n.trim().toLowerCase() != (widget.initial ?? '').trim().toLowerCase(),
    ),
  );
  bool get _canSave =>
      _problem == null && _value != (widget.initial ?? '').trim();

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
    final taken = _problem == V3TodoListNameProblem.taken;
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
              hintText: 'Groceries, Diwali, Goa trip',
              controller: _name,
              focusNode: _focus,
              maxLength: kTodoListNameMax,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: V3Space.gridGap),
            if (taken)
              Text(
                V3TodoListNameSheet.taken,
                key: V3TodoListNameSheet.takenKey,
                style: V3Text.secondary.copyWith(color: V3Colors.burnt),
              )
            else
              Text(
                V3TodoListNameSheet.line,
                key: V3TodoListNameSheet.lineKey,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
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
enum V3TodoListAction { rename, archive, archived, delete }

/// The list menu (V3.19h; frame `692:46186`, prototype `wave9.js`
/// `dv_listMenu`): the list's name and open count in caps, Rename list,
/// Archive list with its line, then Delete list in burnt, last. Each row is
/// at least 48 high.
class V3TodoListMenuSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_list_menu');
  static ValueKey<String> actionKey(V3TodoListAction a) =>
      ValueKey('v3_todo_list_menu_${a.name}');

  /// The frame's line under Archive list.
  static const String archiveLine = 'Done with it? It moves to Archived.';

  final String listName;
  final int openCount;
  const V3TodoListMenuSheet({
    super.key,
    required this.listName,
    this.openCount = 0,
  });

  /// "Home · 2 open" (the frame's caps line).
  static String capsFor(String name, int open) => '$name · $open open';

  static Future<V3TodoListAction?> show(
    BuildContext context, {
    required String listName,
    int openCount = 0,
  }) => V3Popup.show<V3TodoListAction>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) =>
        V3TodoListMenuSheet(listName: listName, openCount: openCount),
  );

  @override
  Widget build(BuildContext context) {
    Widget row(
      V3TodoListAction a,
      String label, {
      Color color = V3Colors.ink,
      String? subLine,
      String? semanticLabel,
      bool separator = true,
    }) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: V3Row(
        key: actionKey(a),
        title: label,
        titleWidget: Text(label, style: V3Text.rowTitle.copyWith(color: color)),
        subLine: subLine,
        semanticLabel: semanticLabel,
        excludeSemanticsWhenLabeled: semanticLabel != null,
        showSeparator: separator,
        onTap: () => Navigator.of(context).pop(a),
      ),
    );
    return V3Popup(
      key: sheetKey,
      semanticLabel: listName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3InlineMonoText(
            text: capsFor(listName, openCount).toUpperCase(),
            proseStyle: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          row(V3TodoListAction.rename, 'Rename list'),
          row(V3TodoListAction.archive, 'Archive list', subLine: archiveLine),
          // NO-FRAME: "Archived lists" in the list menu (frame 692:46186 has
          // no way to the Archived page; kept from V3.9f, above Delete so the
          // destructive row stays last).
          row(V3TodoListAction.archived, 'Archived lists'),
          row(
            V3TodoListAction.delete,
            'Delete list',
            color: V3Colors.burnt,
            semanticLabel: 'Delete list, destructive',
            separator: false,
          ),
        ],
      ),
    );
  }
}

/// "Delete this list?" asks once and says how many open to-dos go (V3.14a;
/// frame `692:46201`, prototype `CONF.delList`).
class V3TodoDeleteListSheet extends StatelessWidget {
  static const ValueKey<String> popupKey = ValueKey(
    'v3_todo_delete_list_popup',
  );
  static const ValueKey<String> confirmKey = ValueKey('v3_todo_delete_list');
  static const ValueKey<String> keepKey = ValueKey('v3_todo_keep_list');

  final String listName;
  final int openCount;
  final int itemCount;
  final String? partnerName;

  const V3TodoDeleteListSheet({
    super.key,
    required this.listName,
    required this.openCount,
    required this.itemCount,
    this.partnerName,
  });

  /// "Its 2 open to-dos go too, for both of you." (frame). With none open
  /// but some done: "Its to-dos go too, for both of you." (PROPOSED, the
  /// frame's sentence without the count); with none at all: "It has no
  /// to-dos." (V3.8c).
  static String bodyFor({
    required int openCount,
    required int itemCount,
    String? partnerName,
  }) {
    if (itemCount <= 0) return 'It has no to-dos.';
    final who = (partnerName == null || partnerName.trim().isEmpty)
        ? ''
        : ', for both of you';
    final what = switch (openCount) {
      <= 0 => 'Its to-dos go',
      1 => 'Its 1 open to-do goes',
      _ => 'Its $openCount open to-dos go',
    };
    return '$what too$who.';
  }

  static Future<bool> show(
    BuildContext context, {
    required String listName,
    required int openCount,
    required int itemCount,
    String? partnerName,
  }) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (_) => V3TodoDeleteListSheet(
        listName: listName,
        openCount: openCount,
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
    line: bodyFor(
      openCount: openCount,
      itemCount: itemCount,
      partnerName: partnerName,
    ),
    yesLabel: 'Delete list',
    noLabel: 'Keep it',
    yesKey: confirmKey,
    noKey: keepKey,
  );
}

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

/// The to-do's details (V3.19h; frame "A to-do's details" `692:46267`,
/// prototype `wave9.js` `dv_todoDetail`): the title, Notes, then Due, Who,
/// Takes and List as rows that open the Phase 14 pickers, Save changes and
/// the bin "Delete this to-do". Inside the item sheet ([form]) the bar's Save
/// stands in for Save changes (V3.14j).
class V3TodoItemSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_todo_item_sheet');
  static const ValueKey<String> titleKey = ValueKey('v3_todo_item_title');
  static const ValueKey<String> notesKey = ValueKey('v3_todo_item_notes');
  static const ValueKey<String> dueKey = ValueKey('v3_todo_item_due');
  static const ValueKey<String> whoKey = ValueKey('v3_todo_item_who');
  static const ValueKey<String> takesKey = ValueKey('v3_todo_item_takes');
  static const ValueKey<String> listKey = ValueKey('v3_todo_item_list');
  static const ValueKey<String> saveKey = ValueKey('v3_todo_item_save');
  static const ValueKey<String> deleteKey = ValueKey('v3_todo_item_delete');

  final LocalListItem item;
  final List<LocalList> lists;
  final String viewerId;
  final String? partnerId;
  final String? partnerName;

  /// The faces of the Who picker; [you] falls back to "You".
  final V3AvatarPerson? you;
  final V3AvatarPerson? partner;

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
    this.you,
    this.partner,
    this.form,
    this.onSave,
    this.onDelete,
  });

  @override
  State<V3TodoItemSheet> createState() => _V3TodoItemSheetState();
}

/// Who a to-do is for, in words: the person's name, "Both" or "Nobody"
/// (the frame shows the name, "Saba").
String todoWhoValue({
  required String? owner,
  required String viewerId,
  required String? partnerId,
  required String youName,
  required String? partnerName,
}) {
  final o = owner?.trim();
  if (o == null || o.isEmpty) return 'Nobody';
  if (o == viewerId || o == 'me' || o == 'local_user') return youName;
  final p = partnerName?.trim() ?? '';
  if (p.isNotEmpty && (o == partnerId || o == 'partner')) return p;
  return 'Both';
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
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _notesFocus = FocusNode();

  late DateTime? _due = widget.item.dueDate?.toLocal();
  late String? _owner = widget.item.owner;
  bool _ownerChanged = false;
  late int? _estimate = widget.item.estimateMinutes;
  late String _listId = widget.item.listId;
  bool _picked = false;

  bool get _hasPartner =>
      widget.partnerName != null && widget.partnerName!.trim().isNotEmpty;

  String get _youName {
    final n = widget.you?.name.trim() ?? '';
    return n.isEmpty ? 'You' : n;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  DateTime get _today =>
      DateTime(widget.today.year, widget.today.month, widget.today.day);

  Future<void> _pickDue() async {
    final first = _today;
    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Due',
      initialDate: _due ?? first,
      today: first,
      earliestAllowedDate: (_due != null && _due!.isBefore(first))
          ? _due
          : first,
      allowClear: true,
    );
    if (res == null || !mounted) return;
    final d = res.date;
    setState(() {
      _picked = true;
      _due = res.cleared || d == null ? null : DateTime(d.year, d.month, d.day);
    });
  }

  Future<void> _pickWho() async {
    if (!_hasPartner) return;
    final o = _owner?.trim();
    final current = (o == widget.viewerId || o == 'me' || o == 'local_user')
        ? V3WhoPick.you
        : (o == widget.partnerId || o == 'partner')
        ? V3WhoPick.partner
        : V3WhoPick.both;
    final picked = await showV3WhoPicker(
      context,
      current: current,
      you: widget.you ?? V3AvatarPerson(name: _youName),
      partner:
          widget.partner ?? V3AvatarPerson(name: widget.partnerName!.trim()),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _picked = true;
      _ownerChanged = true;
      _owner = switch (picked) {
        V3WhoPick.you => widget.viewerId,
        V3WhoPick.partner => widget.partnerId ?? 'partner',
        V3WhoPick.both => 'both',
      };
    });
  }

  Future<void> _pickTakes() async {
    final picked = await showV3TakesPicker(
      context,
      minutes: _estimate ?? 15,
      picked: _estimate != null,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _picked = true;
      _estimate = picked.clamp(1, kTodoEstimateMaxMinutes);
    });
  }

  Future<void> _pickList() async {
    // NO-FRAME: the List picker (the frame's List row opens nothing; built
    // as the Phase 14 rows picker with the home's lists).
    final r = await V3Picker.show<String>(
      context,
      builder: (_) => V3Picker(
        label: 'List',
        rule: false,
        chooser: V3PickerRows<String>(
          options: [for (final l in widget.lists) V3PickerOption(l.id, l.name)],
          isPicked: (id) => id == _listId,
        ),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      _picked = true;
      _listId = r.value;
    });
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final edit = V3TodoItemEdit(
      title: title,
      notes: _notes.text.trim(),
      dueDate: _due,
      owner: _owner,
      ownerChanged: _ownerChanged,
      estimateMinutes: _estimate,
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
      _picked ||
      _title.text != widget.item.title ||
      _notes.text != (widget.item.notes ?? '');

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    if (form != null) {
      form.isChanged = () => _changed;
      form.setSave(_title.text.trim().isEmpty || _saving ? null : _save);
      return Padding(
        key: V3TodoItemSheet.sheetKey,
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: _fields(),
      );
    }
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _changed,
      child: V3Sheet(
        key: V3TodoItemSheet.sheetKey,
        capsLabel: 'To-do · added by ${widget.addedBy}',
        onDismiss: () => _guard.currentState?.requestClose(),
        child: _fields(),
      ),
    );
  }

  Widget _fields() {
    final inSheet = widget.form != null;
    final list = widget.lists.where((l) => l.id == _listId).firstOrNull;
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
          multiline: true,
        ),
        AddPlanRow(
          key: V3TodoItemSheet.dueKey,
          label: 'Due',
          value: _due == null ? 'No date' : pickerWeekdayDayMonth(_due!),
          onTap: () => unawaited(_pickDue()),
        ),
        AddPlanRow(
          key: V3TodoItemSheet.whoKey,
          label: 'Who',
          value: todoWhoValue(
            owner: _owner,
            viewerId: widget.viewerId,
            partnerId: widget.partnerId,
            youName: _youName,
            partnerName: widget.partnerName,
          ),
          onTap: _hasPartner ? () => unawaited(_pickWho()) : null,
        ),
        AddPlanRow(
          key: V3TodoItemSheet.takesKey,
          label: 'Takes',
          value: _estimate == null ? '' : pickerTakesName(_estimate!),
          onTap: () => unawaited(_pickTakes()),
        ),
        AddPlanRow(
          key: V3TodoItemSheet.listKey,
          label: 'List',
          value: list?.name ?? '',
          onTap: widget.lists.length > 1 ? () => unawaited(_pickList()) : null,
        ),
        const SizedBox(height: V3Space.pageMargin),
        if (!inSheet) ...[
          V3Button.primary(
            key: V3TodoItemSheet.saveKey,
            label: 'Save changes',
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
    V3AvatarPerson? you,
    V3AvatarPerson? partner,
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
          youName: you?.name,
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
        you: you,
        partner: partner,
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
  final String? youName;
  final String addedBy;

  const V3TodoView({
    super.key,
    required this.item,
    required this.lists,
    required this.viewerId,
    required this.partnerId,
    required this.partnerName,
    this.youName,
    required this.addedBy,
  });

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
          value: due == null ? 'No date' : pickerWeekdayDayMonth(due),
          mono: due != null,
        ),
        V3ViewRow(
          label: 'Who',
          value: todoWhoValue(
            owner: item.owner,
            viewerId: viewerId,
            partnerId: partnerId,
            youName: (youName?.trim().isNotEmpty ?? false)
                ? youName!.trim()
                : 'You',
            partnerName: partnerName,
          ),
        ),
        V3ViewRow(
          label: 'Takes',
          value: item.estimateMinutes == null
              ? null
              : pickerTakesName(item.estimateMinutes!),
          mono: true,
        ),
        V3ViewRow(label: 'List', value: list?.name, last: true),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}
