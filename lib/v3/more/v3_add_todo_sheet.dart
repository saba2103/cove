import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/lists/list_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'todo_data.dart';
import 'todo_providers.dart';

/// The name a to-do gets a list under when the home has none yet: the
/// frame's first chip.
const String kTodoGeneralListName = 'General';

/// Cove v3 **Add a to-do** sheet (`V3.8d`; Figma `486:33171` General,
/// `486:33197` a list).
///
/// A ghost tick box and the field, the list chips (every shown list, then a
/// dashed "+ New list" that asks for the name in place) and the burnt "Add".
/// "Add" adds to the chosen list and closes; the chosen list is remembered on
/// this phone ([v3TodoLastListProvider]). Closing with something typed asks
/// "Discard this?" (rule 6), so a stray drag or scrim tap never loses it.
class V3AddTodoSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_add_todo_sheet');
  static const ValueKey<String> fieldKey = ValueKey('v3_add_todo_field');
  static const ValueKey<String> addKey = ValueKey('v3_add_todo_add');
  static const ValueKey<String> newListKey = ValueKey('v3_add_todo_new_list');
  static const ValueKey<String> newListFieldKey = ValueKey(
    'v3_add_todo_new_list_field',
  );
  static const ValueKey<String> generalChipKey = ValueKey(
    'v3_add_todo_chip_general',
  );
  static ValueKey<String> chipKey(String listId) =>
      ValueKey('v3_add_todo_chip_$listId');

  /// The list to start on (the To-do page's selected list).
  final String? initialListId;

  /// Text already in the field (goldens).
  final String initialText;

  /// Back to the Add picker when nothing is typed (opened from the picker).
  final VoidCallback? onBack;

  /// Closes the sheet's route (defaults to popping it).
  final VoidCallback? onClose;

  /// Where the "Added" toast goes (the page under the sheet).
  final V3ToastHostState? toastHost;

  const V3AddTodoSheet({
    super.key,
    this.initialListId,
    this.initialText = '',
    this.onBack,
    this.onClose,
    this.toastHost,
  });

  /// Opens the sheet on its own (the To-do page's +, Home's To-do widget).
  static Future<void> show(
    BuildContext context, {
    String? listId,
    V3ToastHostState? toastHost,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => V3AddTodoSheet(initialListId: listId, toastHost: host),
    );
  }

  @override
  ConsumerState<V3AddTodoSheet> createState() => _V3AddTodoSheetState();
}

class _V3AddTodoSheetState extends ConsumerState<V3AddTodoSheet> {
  late final TextEditingController _text = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.initialText,
      selection: TextSelection.collapsed(offset: widget.initialText.length),
    ),
  );
  final FocusNode _focus = FocusNode();
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();

  /// The chip tapped in this sheet (null: not chosen yet).
  String? _chosen;

  /// Lists made here that the records have not shown yet.
  final List<LocalList> _made = [];

  bool _naming = false;
  bool _saving = false;
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  bool get _hasInput =>
      _text.text.trim().isNotEmpty || (_naming && _name.text.trim().isNotEmpty);

  V3ToastHostState? get _host =>
      widget.toastHost ?? V3ToastHost.maybeOf(context);

  void _toast(String message) => _host?.show(CoveToastEntry(message: message));

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return _close();
    await guard.requestClose<void>();
  }

  bool get _changed => _guard.currentState?.changed ?? _hasInput;

  List<LocalList> _shown(List<LocalList> lists) {
    final ids = {for (final l in lists) l.id};
    return [
      ...orderTodoLists(lists),
      for (final m in _made)
        if (!ids.contains(m.id)) m,
    ];
  }

  String? _selectedId(List<LocalList> shown, String? remembered) {
    bool has(String? id) => id != null && shown.any((l) => l.id == id);
    if (has(_chosen)) return _chosen;
    if (has(widget.initialListId)) return widget.initialListId;
    if (has(remembered)) return remembered;
    return shown.firstOrNull?.id;
  }

  void _choose(String listId) {
    setState(() => _chosen = listId);
    unawaited(ref.read(v3TodoLastListProvider.notifier).set(listId));
  }

  Future<void> _add(List<LocalList> shown, String? selectedId) async {
    final title = _text.text.trim();
    if (title.isEmpty) {
      _toast('Type what needs doing');
      return;
    }
    if (_saving) return;
    _saving = true;
    final lists = ref.read(listControllerProvider);
    final host = _host;
    try {
      var listId = selectedId;
      var listName = shown.where((l) => l.id == listId).firstOrNull?.name;
      if (listId == null) {
        listName = kTodoGeneralListName;
        listId = await lists.createList(name: listName, sortOrder: 0);
      }
      final items = ref.read(activeHomeAllListItemsProvider).value ?? const [];
      await lists.addItem(
        listId: listId,
        title: title,
        listName: listName,
        sortOrder: nextSortOrder(
          items.where((i) => i.listId == listId).map((i) => i.sortOrder),
        ),
      );
      unawaited(ref.read(v3TodoLastListProvider.notifier).set(listId));
      if (!mounted) return;
      _close();
      host?.show(CoveToastEntry(message: 'Added $title'));
    } finally {
      _saving = false;
    }
  }

  void _startNaming() {
    setState(() => _naming = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocus.requestFocus();
    });
  }

  Future<void> _submitName(List<LocalList> shown) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _naming = false);
      _focus.requestFocus();
      return;
    }
    final same = shown
        .where((l) => l.name.trim().toLowerCase() == name.toLowerCase())
        .firstOrNull;
    final String id;
    if (same != null) {
      id = same.id;
    } else {
      final sortOrder = nextSortOrder(shown.map((l) => l.sortOrder));
      id = await ref
          .read(listControllerProvider)
          .createList(name: name, sortOrder: sortOrder);
      if (!mounted) return;
      final now = DateTime.now();
      _made.add(
        LocalList(
          id: id,
          homeId: '',
          name: name,
          isArchived: false,
          createdAt: now,
          createdBy: '',
          sortOrder: sortOrder,
        ),
      );
      _toast('Added $name');
    }
    _name.clear();
    _naming = false;
    _choose(id);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final lists = ref.watch(v3TodoListsProvider).value ?? const <LocalList>[];
    final remembered = ref.watch(v3TodoLastListProvider);
    final shown = _shown(lists);
    final selectedId = _selectedId(shown, remembered);

    final field = Row(
      children: [
        const V3TodoBox(ghost: true),
        const SizedBox(width: V3Space.gridGap),
        Expanded(
          // The ring makes the 20-tall field a 48 target (V3.8l).
          child: V3MinTapArea(
            // Named by its hint once it holds text (V3.8l).
            child: Semantics(
              label: _text.text.isEmpty ? null : 'What needs doing?',
              child: TextField(
                key: V3AddTodoSheet.fieldKey,
                controller: _text,
                focusNode: _focus,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _add(shown, selectedId),
                // Wraps at large text; enter still adds.
                minLines: 1,
                maxLines: null,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: V3Colors.burnt,
                cursorWidth: V3Size.iconStroke,
                style: V3Text.rowTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.ink,
                ),
                decoration: _bareField(
                  hint: 'What needs doing?',
                  hintStyle: V3Text.rowTitle.copyWith(
                    fontWeight: FontWeight.w500,
                    color: V3Colors.midText,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final chips = LayoutBuilder(
      builder: (context, c) => Wrap(
        spacing: V3Space.sm,
        children: [
          if (shown.isEmpty)
            V3Chip(
              key: V3AddTodoSheet.generalChipKey,
              label: kTodoGeneralListName,
              selected: true,
              onSelected: (_) {},
            ),
          for (final l in shown)
            V3Chip(
              key: V3AddTodoSheet.chipKey(l.id),
              label: l.name,
              selected: l.id == selectedId,
              onSelected: (_) => _choose(l.id),
            ),
          if (_naming)
            SizedBox(
              width: c.maxWidth,
              child: _V3NewListField(
                controller: _name,
                focusNode: _nameFocus,
                onChanged: () => setState(() {}),
                onSubmit: () => _submitName(shown),
              ),
            )
          else
            V3TodoNewListChip(
              key: V3AddTodoSheet.newListKey,
              onTap: _startNaming,
            ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!_changed && widget.onBack != null) return widget.onBack!();
        _requestClose();
      },
      child: V3DiscardGuard(
        key: _guard,
        isChanged: () => _hasInput,
        onClose: _close,
        interceptBack: false,
        child: V3Sheet(
          key: V3AddTodoSheet.sheetKey,
          onDismiss: _requestClose,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The frame's field row is chip-high (486:33171); 48 here so the
              // field is a full tap target at the top of the sheet (V3.8l).
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: field,
              ),
              chips,
              const SizedBox(height: V3Space.cardPadding),
              V3Button.primary(
                key: V3AddTodoSheet.addKey,
                label: 'Add',
                expand: true,
                onPressed: () => _add(shown, selectedId),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A field with no outline, filled or focused (the theme's focus border
/// would otherwise draw).
InputDecoration _bareField({required String hint, TextStyle? hintStyle}) =>
    InputDecoration(
      isCollapsed: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      hintText: hint,
      hintStyle: hintStyle,
    );

/// "+ New list" asking for the name in place: a dashed pill holding the field.
// NO-FRAME: the dashed "+ New list" chip turned into a name field inside the
// Add a to-do sheet (no frame for the typing state; dashed chip pattern).
class _V3NewListField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  const _V3NewListField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
    child: Center(
      heightFactor: 1,
      child: CustomPaint(
        foregroundPainter: const V3DashedPillPainter(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: V3Space.cardPadding,
              vertical: V3Space.sm,
            ),
            // The ring makes the field a 48 target (V3.8l).
            child: V3MinTapArea(
              child: TextField(
                key: V3AddTodoSheet.newListFieldKey,
                controller: controller,
                focusNode: focusNode,
                onChanged: (_) => onChanged(),
                onSubmitted: (_) => onSubmit(),
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: V3Colors.burnt,
                cursorWidth: V3Size.iconStroke,
                style: V3Text.secondary.copyWith(color: V3Colors.ink),
                decoration: _bareField(
                  hint: 'List name',
                  hintStyle: V3Text.secondary.copyWith(color: V3Colors.midText),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A to-do's tick box (`486:33134`): ink outline, or filled ink with a white
/// tick when done; [ghost] draws the outline light (the add rows).
class V3TodoBox extends StatelessWidget {
  final bool on;
  final bool ghost;
  const V3TodoBox({super.key, this.on = false, this.ghost = false});

  @override
  Widget build(BuildContext context) => Container(
    width: V3Size.navIcon,
    height: V3Size.navIcon,
    decoration: CoveShape.decoration(
      V3Space.navPadding,
      color: on ? V3Colors.ink : Colors.transparent,
      side: on
          ? BorderSide.none
          : BorderSide(
              color: ghost ? V3Colors.ghost : V3Colors.ink,
              width: V3Size.iconStroke,
            ),
      smoothing: V3Radius.smoothing,
    ),
    alignment: Alignment.center,
    child: on
        ? V3Icons.of(
            V3IconKey.check,
            size: V3Size.navIcon,
            color: V3Colors.paper,
            excludeFromSemantics: true,
          )
        : null,
  );
}

/// The dashed "+ New list" chip (`486:33123`, `486:33171`).
class V3TodoNewListChip extends StatelessWidget {
  final VoidCallback onTap;
  const V3TodoNewListChip({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'New list',
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: CustomPaint(
            foregroundPainter: const V3DashedPillPainter(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.md),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+ New list',
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A dashed pill outline (the "+ New list" chip).
class V3DashedPillPainter extends CustomPainter {
  const V3DashedPillPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const w = V3Size.hairline;
    final rect = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final path = smoothCornerPath(
      rect,
      radius: math.min(V3Radius.chip, rect.height / 2),
      smoothing: V3Radius.smoothing,
    );
    final paint = Paint()
      ..color = V3Colors.midMark
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    const dash = V3Space.xs, gap = V3Space.xs;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash + gap) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant V3DashedPillPainter oldDelegate) => false;
}
