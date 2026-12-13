import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'documents_providers.dart';
import 'v3_documents_common.dart';

/// Words of Edit folders (692:46528, prototype `dv_folders`) and its delete
/// pop-up.
abstract final class V3EditFoldersCopy {
  static const String title = 'Edit folders';
  static const String add = '+ Add a folder';
  static const String done = 'Done';
  static const String foot =
      'Drag to reorder. A folder with documents asks where they go before it’s deleted.';

  /// "8 folders".
  static String count(int n) => n == 1 ? '1 folder' : '$n folders';

  // NO-FRAME (PROPOSED 5): the delete pop-up, from Delete this category
  // (V3.14, `V3CategoryCopy`).
  static const String question = 'Delete this folder?';
  static const String yes = 'Delete';
  static const String no = 'Keep it';
  static const String empty = 'Nothing in it.';

  /// "3 papers are in Insurance. Move them to:"
  static String moveLine(int n, String name) =>
      '${n == 1 ? '1 document is' : '$n documents are'} in $name. Move ${n == 1 ? 'it' : 'them'} to:';

  /// "Insurance deleted. 3 moved to Vehicle" (as `V3CategoryCopy.deleted`).
  static String deleted(String name, int moved, String? to) =>
      moved > 0 && to != null
      ? '$name deleted. $moved moved to $to'
      : '$name deleted';

  /// The bin of the last folder, for a screen reader.
  static const String lastFolder = 'The last folder stays';
}

/// **Edit folders** (`V3.19c`, Figma 692:46528): each folder a row with the
/// ⋮⋮ handle (drag to reorder), its name to rename in place and the bin;
/// "+ Add a folder", **Done** and the line under them. Folders live on this
/// phone (`V3.8h`): rename and order save at once, as before.
///
/// The bin asks first (PROPOSED 5, as Delete this category): a folder with
/// papers picks where they go among the other folders; an empty one is the
/// plain confirm. Both end in a toast with Undo. The last folder cannot be
/// deleted.
class V3EditFoldersPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/documents/folders';
  static const ValueKey<String> pageKey = ValueKey('v3_edit_folders_page');
  static const ValueKey<String> countKey = ValueKey('v3_edit_folders_count');
  static const ValueKey<String> addKey = ValueKey('v3_edit_folders_add');
  static const ValueKey<String> doneKey = ValueKey('v3_edit_folders_done');
  static const ValueKey<String> footKey = ValueKey('v3_edit_folders_foot');
  static ValueKey<String> rowKey(String id) => ValueKey('v3_edit_folder_$id');
  static ValueKey<String> nameKey(String id) =>
      ValueKey('v3_edit_folder_name_$id');
  static ValueKey<String> handleKey(String id) =>
      ValueKey('v3_edit_folder_handle_$id');
  static ValueKey<String> binKey(String id) =>
      ValueKey('v3_edit_folder_bin_$id');

  final bool hasBottomNav;
  const V3EditFoldersPage({super.key, this.hasBottomNav = true});

  static Future<void> push(BuildContext context) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => const V3EditFoldersPage(),
        ),
      );

  @override
  ConsumerState<V3EditFoldersPage> createState() => _V3EditFoldersPageState();
}

class _V3EditFoldersPageState extends ConsumerState<V3EditFoldersPage> {
  final GlobalKey<V3ToastHostState> _localToasts = GlobalKey();
  final Map<String, TextEditingController> _names = {};
  final Map<String, FocusNode> _focus = {};

  /// The name last saved per folder (done and the focus leaving both save;
  /// the second must not save or toast again).
  final Map<String, String> _saved = {};

  /// The order while a drag settles (the stream catches up after).
  List<LocalDocFolder>? _order;

  @override
  void dispose() {
    for (final c in _names.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  String get _homeId => ref.read(activeHomeIdProvider) ?? '';

  void _toast(String m, {Future<void> Function()? undo}) =>
      V3ToastHost.maybeOf(context)?.show(
        CoveToastEntry(
          message: m,
          undoLabel: 'Undo',
          onUndo: undo == null ? null : () => unawaited(undo()),
        ),
      );

  TextEditingController _nameFor(LocalDocFolder f) {
    final c = _names.putIfAbsent(
      f.id,
      () => TextEditingController(text: f.name),
    );
    // Renamed elsewhere: follow, unless it is being typed in.
    if (!(_focus[f.id]?.hasFocus ?? false) && c.text != f.name) c.text = f.name;
    return c;
  }

  FocusNode _focusFor(LocalDocFolder f) => _focus.putIfAbsent(f.id, () {
    final n = FocusNode(debugLabel: 'edit_folder_${f.id}');
    n.addListener(() {
      if (!n.hasFocus) unawaited(_rename(f.id));
    });
    return n;
  });

  Future<void> _rename(String id) async {
    final folders =
        ref.read(v3DocFoldersProvider).value ?? const <LocalDocFolder>[];
    final f = folders.where((x) => x.id == id).firstOrNull;
    final c = _names[id];
    if (f == null || c == null) return;
    final name = c.text.trim();
    if (name.isEmpty) {
      c.text = f.name;
      return;
    }
    if (name == (_saved[id] ?? f.name)) return;
    _saved[id] = name;
    await ref.read(v3PapersRepositoryProvider).renameFolder(id, name);
    if (mounted) _toast('Renamed to $name');
  }

  Future<void> _reorder(List<LocalDocFolder> folders, int from, int to) async {
    if (to == from || to < 0 || to >= folders.length) return;
    final next = [...folders];
    final moved = next.removeAt(from);
    next.insert(to, moved);
    setState(() => _order = next);
    await ref.read(v3PapersRepositoryProvider).reorderFolders(_homeId, [
      for (final f in next) f.id,
    ]);
    if (!mounted) return;
    setState(() => _order = null);
    _toast('Moved ${moved.name} ${to < from ? 'up' : 'down'}');
  }

  Future<void> _add() async {
    // NO-FRAME (V3.8h): the New folder sheet behind "+ Add a folder".
    final name = await V3PaperTextSheet.show(
      context,
      title: 'New folder',
      hint: 'Folder name',
    );
    if (name == null || _homeId.isEmpty) return;
    await ref.read(v3PapersRepositoryProvider).addFolder(_homeId, name);
    if (mounted) _toast('Added $name');
  }

  Future<void> _delete(List<LocalDocFolder> folders, LocalDocFolder f) async {
    if (folders.length <= 1) return;
    // From the database: what Delete will move, loaded or not.
    final inIt = await ref.read(v3PapersRepositoryProvider).papersInFolder(_homeId, f.id);
    if (!mounted) return;
    final others = [
      for (final o in folders)
        if (o.id != f.id) o,
    ];
    final to = await V3DeleteFolderPopup.show(
      context,
      name: f.name,
      papers: inIt,
      options: inIt == 0 ? null : others,
    );
    if (to == null || !mounted) return;
    final undo = await ref
        .read(v3PapersRepositoryProvider)
        .deleteFolder(_homeId, f.id, moveTo: to.isEmpty ? null : to);
    if (undo == null || !mounted) return;
    final toName = others.where((o) => o.id == to).firstOrNull?.name;
    _toast(V3EditFoldersCopy.deleted(f.name, inIt, toName), undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final folders =
        _order ??
        ref.watch(v3DocFoldersProvider).value ??
        const <LocalDocFolder>[];
    final page = V3Scaffold(
      key: V3EditFoldersPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      bottomBar: v3DocumentsBottomBar(
        context,
        ref,
        hasBottomNav: widget.hasBottomNav,
      ),
      header: V3PageHeader(
        title: V3EditFoldersCopy.title,
        onBack: () => Navigator.of(context).maybePop(),
        subtitleChild: V3InlineMonoText(
          key: V3EditFoldersPage.countKey,
          text: V3EditFoldersCopy.count(folders.length),
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ColoredBox(color: V3Colors.line, child: SizedBox(height: 1)),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            padding: EdgeInsets.zero,
            itemCount: folders.length,
            onReorderItem: (from, to) => unawaited(_reorder(folders, from, to)),
            proxyDecorator: (child, _, _) =>
                Material(color: V3Colors.bg, child: child),
            itemBuilder: (context, i) => _row(folders, i),
          ),
          const SizedBox(height: V3Space.md),
          V3Button.secondary(
            key: V3EditFoldersPage.addKey,
            label: V3EditFoldersCopy.add,
            expand: true,
            onPressed: () => unawaited(_add()),
          ),
          const SizedBox(height: V3Space.sm),
          V3Button.primary(
            key: V3EditFoldersPage.doneKey,
            label: V3EditFoldersCopy.done,
            expand: true,
            onPressed: () {
              FocusScope.of(context).unfocus();
              unawaited(Navigator.of(context).maybePop());
            },
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            V3EditFoldersCopy.foot,
            key: V3EditFoldersPage.footKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToasts, aboveNavBar: widget.hasBottomNav, child: page);
  }

  Widget _row(List<LocalDocFolder> folders, int i) {
    final f = folders[i];
    final last = folders.length <= 1;
    return Semantics(
      key: V3EditFoldersPage.rowKey(f.id),
      container: true,
      // The handle drags; a screen reader moves the row with these.
      customSemanticsActions: {
        if (i > 0)
          CustomSemanticsAction(label: 'Move ${f.name} up'): () =>
              unawaited(_reorder(folders, i, i - 1)),
        if (i < folders.length - 1)
          CustomSemanticsAction(label: 'Move ${f.name} down'): () =>
              unawaited(_reorder(folders, i, i + 1)),
      },
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: V3Colors.line)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: V3Size.minTapTarget + V3Space.xs,
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: i,
                child: ExcludeSemantics(
                  // The whole 44 square takes the drag, not only the dots.
                  child: MetaData(
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      key: V3EditFoldersPage.handleKey(f.id),
                      width: V3Size.minTapTarget,
                      height: V3Size.minTapTarget,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: const V3PaperGrip(),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Semantics(
                  label: 'Rename ${f.name}',
                  child: TextField(
                    key: V3EditFoldersPage.nameKey(f.id),
                    controller: _nameFor(f),
                    focusNode: _focusFor(f),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => unawaited(_rename(f.id)),
                    cursorColor: V3Colors.burnt,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      // 14 + 20 + 14: the field is a 48 tap target.
                      contentPadding: EdgeInsets.symmetric(
                        vertical: V3Space.cardPadding,
                      ),
                    ),
                  ),
                ),
              ),
              V3PaperIconButton(
                key: V3EditFoldersPage.binKey(f.id),
                icon: V3IconKey.trash,
                semanticLabel: last
                    ? V3EditFoldersCopy.lastFolder
                    : 'Delete ${f.name}',
                onTap: last ? null : () => unawaited(_delete(folders, f)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Delete this folder? (NO-FRAME, PROPOSED 5; built from Delete this
/// category, `V3DeleteCategoryPopup`). With papers: where they go, the other
/// folders as chips, the first picked. Pops the folder id picked, `''` when
/// there was nothing to move, `null` on Keep it.
class V3DeleteFolderPopup extends StatefulWidget {
  static const ValueKey<String> popupKey = ValueKey('v3_delete_folder_popup');
  static const ValueKey<String> yesKey = ValueKey('v3_delete_folder_yes');
  static const ValueKey<String> noKey = ValueKey('v3_delete_folder_keep');
  static ValueKey<String> toKey(String id) =>
      ValueKey('v3_delete_folder_to_$id');

  final String name;
  final int papers;
  final List<LocalDocFolder>? options;

  const V3DeleteFolderPopup({
    super.key = popupKey,
    required this.name,
    required this.papers,
    this.options,
  });

  static Future<String?> show(
    BuildContext context, {
    required String name,
    required int papers,
    List<LocalDocFolder>? options,
  }) => V3Popup.show<String>(
    context: context,
    barrierLabel: V3EditFoldersCopy.no,
    builder: (_) =>
        V3DeleteFolderPopup(name: name, papers: papers, options: options),
  );

  @override
  State<V3DeleteFolderPopup> createState() => _V3DeleteFolderPopupState();
}

class _V3DeleteFolderPopupState extends State<V3DeleteFolderPopup> {
  late String? _to = widget.options?.firstOrNull?.id;

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    return V3ConfirmPopup(
      question: V3EditFoldersCopy.question,
      title: widget.name,
      lineWidget: V3InlineMonoText(
        text: options == null
            ? V3EditFoldersCopy.empty
            : V3EditFoldersCopy.moveLine(widget.papers, widget.name),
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
                    key: V3DeleteFolderPopup.toKey(o.id),
                    label: o.name,
                    selected: _to == o.id,
                    onSelected: (_) => setState(() => _to = o.id),
                  ),
              ],
            ),
      yesLabel: V3EditFoldersCopy.yes,
      noLabel: V3EditFoldersCopy.no,
      yesKey: V3DeleteFolderPopup.yesKey,
      noKey: V3DeleteFolderPopup.noKey,
      onYes: () => Navigator.of(context).pop(options == null ? '' : _to),
      onNo: () => Navigator.of(context).pop(),
    );
  }
}

/// The ⋮⋮ handle (Edit folders, Add a paper › Pages), drawn: two columns of three dots in mid (the fonts have
/// no ⋮).
class V3PaperGrip extends StatelessWidget {
  const V3PaperGrip({super.key});

  static const double dot = 3;
  static const double gap = 3;

  @override
  Widget build(BuildContext context) {
    Widget column() => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                child: SizedBox.square(
                  dimension: dot,
                  child: DecoratedBox(decoration: CoveShape.decoration(V3Radius.pill, color: V3Colors.midMark)),
                ),
              ),
          ],
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [column(), const SizedBox(width: gap), column()]);
  }
}
