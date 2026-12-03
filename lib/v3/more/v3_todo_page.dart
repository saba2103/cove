import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../../features/lists/list_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'todo_data.dart';
import 'todo_providers.dart';
import 'v3_todo_sheets.dart';

/// Cove v3 **To-do** page (`V3.8c`; Figma `486:33064` General, `486:33108`
/// Goa packing, `486:36075` day one). It replaces the v2 Lists screen when
/// the v3 flag is on.
///
/// - "To-do", the open count and who added them, and the round + (puts the
///   caret in "Add to `list`"; V3.8d swaps in the Add a to-do sheet).
/// - List chips with open counts and a dashed "+ New list"; long-press and
///   drag to reorder.
/// - The list's heading with "N of M done" and the segment bar once one is
///   done, its open rows (long-press and drag to reorder), the inline add row,
///   and the Done fold.
/// - Day one: "Nothing to do. Nice." with two start rows.
class V3TodoPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/todo';
  static const ValueKey<String> pageKey = ValueKey('v3_todo_page');
  static const ValueKey<String> countLineKey = ValueKey('v3_todo_count_line');
  static const ValueKey<String> plusKey = ValueKey('v3_todo_plus');
  static const ValueKey<String> newListChipKey = ValueKey('v3_todo_new_list');
  static const ValueKey<String> listMenuKey = ValueKey('v3_todo_list_menu');
  static const ValueKey<String> progressKey = ValueKey('v3_todo_progress');
  static const ValueKey<String> addFieldKey = ValueKey('v3_todo_add_field');
  static const ValueKey<String> doneSectionKey = ValueKey('v3_todo_done');
  static const ValueKey<String> dayOneKey = ValueKey('v3_todo_day_one');
  static const ValueKey<String> allDoneHereKey = ValueKey('v3_todo_all_done');
  static ValueKey<String> dayOneStepKey(int n) => ValueKey('v3_todo_step_$n');
  static ValueKey<String> chipKey(String listId) =>
      ValueKey('v3_todo_chip_$listId');
  static ValueKey<String> rowKey(String itemId) =>
      ValueKey('v3_todo_row_$itemId');
  static ValueKey<String> tickKey(String itemId) =>
      ValueKey('v3_todo_tick_$itemId');
  static ValueKey<String> subLineKey(String itemId) =>
      ValueKey('v3_todo_sub_$itemId');
  static ValueKey<String> ownerKey(String itemId) =>
      ValueKey('v3_todo_owner_$itemId');

  /// The list to open on (deep links and widgets).
  final String? initialListId;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3TodoPage({
    super.key,
    this.initialListId,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    String? listId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3TodoPage(
        initialListId: listId,
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
      ),
    ),
  );

  @override
  ConsumerState<V3TodoPage> createState() => _V3TodoPageState();
}

class _V3TodoPageState extends ConsumerState<V3TodoPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _add = TextEditingController();
  final FocusNode _addFocus = FocusNode();

  String? _selectedId;

  /// Set once a start row, a new list or a deep link leaves day one.
  bool _started = false;

  /// Orders just dragged, shown until the records catch up.
  List<String>? _pendingListOrder;
  final Map<String, List<String>> _pendingItemOrder = {};

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialListId;
    if (_selectedId != null) _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final linked = ref.read(selectedListIdProvider);
      if (linked != null) _selectLinked(linked);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  void _selectLinked(String listId) {
    setState(() {
      _selectedId = listId;
      _started = true;
    });
    ref.read(selectedListIdProvider.notifier).selectList(null);
  }

  ListController get _lists => ref.read(listControllerProvider);
  String get _viewerId => ref.read(v3TodoViewerIdProvider);

  void _toast(String message, {FutureOr<void> Function()? onUndo}) {
    final host =
        V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;
    host?.show(
      CoveToastEntry(
        message: message,
        undoLabel: 'Undo',
        onUndo: onUndo == null ? null : () => unawaited(Future.sync(onUndo)),
      ),
    );
  }

  // ---- Lists ---------------------------------------------------------------

  Future<void> _newList(List<LocalList> lists) async {
    final name = await V3TodoListNameSheet.show(context);
    if (name == null || !mounted) return;
    final id = await _lists.createList(
      name: name,
      sortOrder: nextSortOrder(lists.map((l) => l.sortOrder)),
    );
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _started = true;
    });
    _toast('Added $name');
  }

  Future<void> _openListMenu(V3TodoListView view, String? partnerName) async {
    final list = view.list;
    final action = await V3TodoListMenuSheet.show(context, listName: list.name);
    if (action == null || !mounted) return;
    switch (action) {
      case V3TodoListAction.rename:
        final name = await V3TodoListNameSheet.show(context, initial: list.name);
        if (name == null || !mounted) return;
        await _lists.renameList(listId: list.id, newName: name);
        _toast('Saved');
      case V3TodoListAction.archive:
        await _lists.setListArchived(listId: list.id, archived: true);
        _toast(
          '${list.name} archived',
          onUndo: () => _lists.setListArchived(listId: list.id, archived: false),
        );
      case V3TodoListAction.delete:
        final ok = await V3TodoDeleteListSheet.show(
          context,
          listName: list.name,
          itemCount: view.total,
          partnerName: partnerName,
        );
        if (!ok || !mounted) return;
        final controller = _lists;
        final pending = ref.read(v3TodoPendingListDeletesProvider.notifier);
        pending.schedule(list.id, () => controller.deleteList(listId: list.id));
        _toast('${list.name} deleted', onUndo: () => pending.undo(list.id));
    }
  }

  Future<void> _reorderLists(List<LocalList> shown, int from, int to) async {
    final ids = moveTodoId([for (final l in shown) l.id], from, to);
    setState(() => _pendingListOrder = ids);
    await _lists.reorderLists(orderedIds: ids);
  }

  // ---- Items ---------------------------------------------------------------

  Future<void> _addItem(V3TodoListView view) async {
    final title = _add.text.trim();
    if (title.isEmpty) return;
    _add.clear();
    _addFocus.requestFocus();
    await _lists.addItem(
      listId: view.list.id,
      title: title,
      listName: view.list.name,
      sortOrder: nextSortOrder(
        [...view.open, ...view.done].map((i) => i.sortOrder),
      ),
    );
    if (mounted) _toast('Added $title');
  }

  Future<void> _setDone(LocalListItem item, String listName, bool done) async {
    Future<void> write(bool to) => _lists.toggleItem(
      itemId: item.id,
      isCompleted: to,
      itemTitle: item.title,
      listName: listName,
    );
    await write(done);
    if (!mounted) return;
    _toast(
      done ? 'Ticked off ${item.title}' : 'Unticked ${item.title}',
      onUndo: () => write(!done),
    );
  }

  Future<void> _reorderItems(V3TodoListView view, int from, int to) async {
    final ids = moveTodoId([for (final i in view.open) i.id], from, to);
    setState(() => _pendingItemOrder[view.list.id] = ids);
    // Open items take 0..n-1; done ones keep theirs (they sort by when).
    await _lists.setItemSortOrders(
      changedSortOrders(ids, {for (final i in view.open) i.id: i.sortOrder ?? 0}),
    );
  }

  Future<void> _openItem(
    LocalListItem item,
    List<V3TodoListView> views,
    String? partnerId,
    String? partnerName,
  ) async {
    final mine = item.createdBy == _viewerId;
    final edit = await V3TodoItemSheet.show(
      context,
      item: item,
      lists: [for (final v in views) v.list],
      viewerId: _viewerId,
      partnerId: partnerId,
      partnerName: partnerName,
      addedBy: mine || partnerName == null ? 'you' : partnerName,
      today: ref.read(homeClockNowProvider),
    );
    if (edit == null || !mounted) return;

    if (edit.delete) {
      final service = ref.read(pendingDeleteServiceProvider);
      await service.scheduleDelete(
        kind: PendingDeleteKind.listItem,
        id: item.id,
      );
      if (!mounted) return;
      _toast(
        '${item.title} deleted',
        onUndo: () =>
            service.undoDelete(kind: PendingDeleteKind.listItem, id: item.id),
      );
      return;
    }

    final moved = edit.listId != item.listId;
    final oldDue = item.dueDate?.toLocal();
    final changed =
        moved ||
        edit.title != item.title ||
        edit.notes != (item.notes ?? '') ||
        edit.dueDate != (oldDue == null
            ? null
            : DateTime(oldDue.year, oldDue.month, oldDue.day)) ||
        (edit.ownerChanged && edit.owner != item.owner) ||
        edit.estimateMinutes != item.estimateMinutes;
    if (!changed) return;

    final target = views.where((v) => v.list.id == edit.listId).firstOrNull;
    await _lists.updateItem(
      itemId: item.id,
      title: edit.title,
      notes: edit.notes,
      dueDate: edit.dueDate,
      owner: edit.ownerChanged ? edit.owner : item.owner,
      estimateMinutes: edit.estimateMinutes,
      listId: moved ? edit.listId : null,
      sortOrder: moved && target != null
          ? nextSortOrder([...target.open, ...target.done].map((i) => i.sortOrder))
          : null,
    );
    if (!mounted) return;
    _toast(moved && target != null ? 'Moved to ${target.list.name}' : 'Saved');
  }

  // ---- Navigation ----------------------------------------------------------

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.more) {
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.jumpTo(0);
        return;
      }
      if (nav.canPop()) {
        nav.maybePop();
      } else {
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    if (widget.onSelectNavPlace != null) return widget.onSelectNavPlace!(place);
    AppShell.maybeNavigateTo(context, switch (place) {
      V3NavPlace.home => 'home',
      V3NavPlace.money => 'money',
      V3NavPlace.time => 'day',
      V3NavPlace.more => 'more',
    });
  }

  void _focusAdd() {
    setState(() => _started = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _addFocus.requestFocus();
    });
  }

  // ---- Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(selectedListIdProvider, (_, next) {
      if (next != null) _selectLinked(next);
    });

    final listsAsync = ref.watch(v3TodoListsProvider);
    final itemsAsync = ref.watch(activeHomeAllListItemsProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final viewerId = ref.watch(v3TodoViewerIdProvider);
    final partner = header.partner;
    final partnerName = partner?.name;
    final partnerId = header.partnerUserId;

    final loading = !listsAsync.hasValue || !itemsAsync.hasValue;
    var lists = listsAsync.value ?? const <LocalList>[];
    final items = itemsAsync.value ?? const <LocalListItem>[];

    // Apply a just-dragged list order until the records agree.
    final ordered = orderTodoLists(lists);
    if (_pendingListOrder != null) {
      final ids = [for (final l in ordered) l.id];
      if (todoOrderMatches(ids, _pendingListOrder!) ||
          ids.length != _pendingListOrder!.length) {
        _pendingListOrder = null;
      }
    }
    lists = _pendingListOrder == null
        ? ordered
        : [
            for (final id in _pendingListOrder!)
              ordered.firstWhere((l) => l.id == id),
          ];
    var views = buildTodoListViews(lists, items);
    views = [
      for (final v in views)
        V3TodoListView(list: v.list, open: _applyItemOrder(v), done: v.done),
    ];

    final shownIds = {for (final l in lists) l.id};
    final shownItems = items.where((i) => shownIds.contains(i.listId));
    final dayOne = !loading && shownItems.isEmpty && !_started;
    final selected =
        views.where((v) => v.list.id == _selectedId).firstOrNull ??
        views.firstOrNull;

    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final Widget? bottomBar = widget.hasBottomNav && !insideShell
        ? Semantics(
            sortKey: const OrdinalSortKey(20),
            container: true,
            explicitChildNodes: true,
            child: Builder(
              builder: (navContext) => V3Nav(
                selected: V3NavPlace.more,
                onSelect: (p) => _handleNavSelect(navContext, p),
                onAdd: () => V3AddFlow.show(
                  navContext,
                  anchor: ref.read(homeClockNowProvider),
                ),
              ),
            ),
          )
        : null;

    final countLine = loading || dayOne
        ? null
        : todoCountLine(
            openItems: shownItems.where((i) => !i.isCompleted),
            viewerId: viewerId,
            partnerName: partnerName,
          );

    final headerWidget = Semantics(
      sortKey: const OrdinalSortKey(1),
      container: true,
      explicitChildNodes: true,
      child: _V3TodoHeader(
        countLine: countLine,
        onPlus: loading || dayOne
            ? null
            : () => selected == null ? _newList(lists) : _focusAdd(),
      ),
    );

    final List<Widget> slivers;
    if (loading) {
      slivers = const [];
    } else if (dayOne) {
      slivers = [
        SliverToBoxAdapter(
          child: _V3TodoDayOne(
            onAddTodo: () => lists.isEmpty ? _newList(lists) : _focusAdd(),
            onStartList: () => _newList(lists),
          ),
        ),
      ];
    } else {
      slivers = _listSlivers(
        context,
        views: views,
        lists: lists,
        selected: selected,
        viewerId: viewerId,
        partnerId: partnerId,
        partnerName: partnerName,
      );
    }

    final page = V3Scaffold.slivers(
      key: V3TodoPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerGap,
      bottomBar: bottomBar,
      header: headerWidget,
      bodySlivers: slivers,
    );
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(
      key: _localToastHost,
      aboveNavBar: widget.hasBottomNav,
      child: page,
    );
  }

  List<LocalListItem> _applyItemOrder(V3TodoListView v) {
    final want = _pendingItemOrder[v.list.id];
    if (want == null) return v.open;
    final ids = [for (final i in v.open) i.id];
    if (todoOrderMatches(ids, want) ||
        ids.length != want.length ||
        !want.every(ids.contains)) {
      _pendingItemOrder.remove(v.list.id);
      return v.open;
    }
    final byId = {for (final i in v.open) i.id: i};
    return [for (final id in want) byId[id]!];
  }

  List<Widget> _listSlivers(
    BuildContext context, {
    required List<V3TodoListView> views,
    required List<LocalList> lists,
    required V3TodoListView? selected,
    required String viewerId,
    required String? partnerId,
    required String? partnerName,
  }) {
    final header = ref.read(v3HomeHeaderProvider);
    List<V3AvatarPerson> people(LocalListItem i) => todoOwnerPeople(
      owner: i.owner,
      viewerId: viewerId,
      partnerId: partnerId,
      viewer: header.viewer,
      partner: header.partner,
    );
    String? ownerName(List<V3AvatarPerson> p) {
      if (p.isEmpty) return null;
      if (p.length > 1) return 'Both of you';
      return identical(p.first, header.viewer) ? 'You' : p.first.name;
    }

    final chips = SliverToBoxAdapter(
      child: Semantics(
        sortKey: const OrdinalSortKey(2),
        container: true,
        explicitChildNodes: true,
        child: _V3TodoChipStrip(
          views: views,
          selectedId: selected?.list.id,
          onSelect: (id) => setState(() => _selectedId = id),
          onNewList: () => _newList(lists),
          onReorder: (from, to) => _reorderLists(lists, from, to),
        ),
      ),
    );
    if (selected == null) return [chips];

    final progress = todoProgressLine(selected.done.length, selected.total);
    Widget row(LocalListItem item, {required bool done, required bool last}) {
      final p = done ? const <V3AvatarPerson>[] : people(item);
      return _V3TodoRow(
        key: V3TodoPage.rowKey(item.id),
        item: item,
        done: done,
        showSeparator: !done || !last,
        subLine: done ? null : todoSubLine(item),
        people: p,
        ownerName: ownerName(p),
        onTick: () => _setDone(item, selected.list.name, !done),
        onOpen: () => _openItem(item, views, partnerId, partnerName),
      );
    }

    return [
      chips,
      // The frame's 26 under 36 chips, less the chips' 48 tap height.
      const SliverToBoxAdapter(child: SizedBox(height: V3Space.pageMargin)),
      SliverToBoxAdapter(
        child: V3Section(
          label: selected.list.name,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (progress != null)
                Text(
                  progress,
                  style: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              const SizedBox(width: V3Space.sm),
              // NO-FRAME: the list menu button (Rename, Archive, Delete).
              V3MinTapArea(
                child: Semantics(
                  button: true,
                  label: '${selected.list.name} list options',
                  onTap: () => _openListMenu(selected, partnerName),
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: V3TodoPage.listMenuKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openListMenu(selected, partnerName),
                    child: const SizedBox.square(
                      dimension: V3Size.sectionHeight,
                      child: Icon(
                        Icons.more_horiz,
                        size: V3Size.navIcon,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      if (progress != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.sm, bottom: V3Space.xs),
            child: _V3TodoProgressBar(
              key: V3TodoPage.progressKey,
              done: selected.done.length,
              total: selected.total,
            ),
          ),
        ),
      if (selected.open.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            key: V3TodoPage.allDoneHereKey,
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Text(
              'All done here.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        )
      else
        SliverReorderableList(
          itemCount: selected.open.length,
          onReorderItem: (from, to) => _reorderItems(selected, from, to),
          proxyDecorator: (child, _, animation) => Material(
            color: V3Colors.bg,
            elevation: MediaQuery.disableAnimationsOf(context) ? 0 : 2,
            child: child,
          ),
          itemBuilder: (context, i) {
            final item = selected.open[i];
            return ReorderableDelayedDragStartListener(
              key: ValueKey('drag_${item.id}'),
              index: i,
              child: row(item, done: false, last: false),
            );
          },
        ),
      SliverToBoxAdapter(
        child: _V3TodoAddRow(
          listName: selected.list.name,
          controller: _add,
          focusNode: _addFocus,
          onSubmit: () => _addItem(selected),
        ),
      ),
      if (selected.done.isNotEmpty) ...[
        const SliverToBoxAdapter(
          child: SizedBox(height: V3Space.lg + V3Space.xxs),
        ),
        SliverToBoxAdapter(
          child: V3Section(
            key: V3TodoPage.doneSectionKey,
            label: 'Done',
            readout: '${selected.done.length}',
          ),
        ),
        SliverList.builder(
          itemCount: selected.done.length,
          itemBuilder: (context, i) => row(
            selected.done[i],
            done: true,
            last: i == selected.done.length - 1,
          ),
        ),
      ],
    ];
  }
}

/// "To-do", the count line and the round + (`486:33109`).
class _V3TodoHeader extends StatelessWidget {
  final String? countLine;
  final VoidCallback? onPlus;

  const _V3TodoHeader({required this.countLine, required this.onPlus});

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'To-do',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        if (countLine != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3TodoPage.countLineKey,
            text: countLine!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
      ],
    );
    if (onPlus == null) return title;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: title),
        const SizedBox(width: V3Space.gridGap),
        Transform.translate(
          offset: const Offset(
            (V3Size.minTapTarget - V3Size.iconPlate) / 2,
            -(V3Size.minTapTarget - V3Size.iconPlate) / 2,
          ),
          child: V3HeaderIconButton(
            key: V3TodoPage.plusKey,
            semanticLabel: 'Add a to-do',
            foregroundColor: V3Colors.burnt,
            icon: V3Icons.of(
              V3IconKey.plus,
              size: V3Size.fabIcon,
              color: V3Colors.burnt,
              excludeFromSemantics: true,
            ),
            onTap: onPlus,
          ),
        ),
      ],
    );
  }
}

/// List chips with open counts, then the dashed "+ New list" (`486:33116`).
/// Runs to the screen's right edge like the frame.
class _V3TodoChipStrip extends StatelessWidget {
  final List<V3TodoListView> views;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onNewList;
  final void Function(int from, int to) onReorder;

  const _V3TodoChipStrip({
    required this.views,
    required this.selectedId,
    required this.onSelect,
    required this.onNewList,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    final height = math.max(
      V3Size.minTapTarget,
      MediaQuery.textScalerOf(context).scale(V3Size.chipHeight) +
          (V3Size.minTapTarget - V3Size.chipHeight),
    );
    final bleed = V3Scaffold.horizontalMarginFor(context);
    final newList = _V3TodoNewListChip(onTap: onNewList);
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: height,
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: c.maxWidth + bleed,
          maxWidth: c.maxWidth + bleed,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            padding: EdgeInsets.only(right: bleed),
            proxyDecorator: (child, _, _) =>
                Material(color: Colors.transparent, child: child),
            itemCount: views.length,
            onReorderItem: onReorder,
            footer: newList,
            itemBuilder: (context, i) {
              final v = views[i];
              return ReorderableDelayedDragStartListener(
                key: V3TodoPage.chipKey(v.list.id),
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(right: V3Space.sm),
                  child: V3Chip(
                    label: v.list.name,
                    count: v.openCount,
                    monoFigures: true,
                    selected: v.list.id == selectedId,
                    semanticLabel: '${v.list.name}, ${v.openCount} open',
                    onSelected: (_) => onSelect(v.list.id),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The dashed "+ New list" chip (`486:33123`).
class _V3TodoNewListChip extends StatelessWidget {
  final VoidCallback onTap;
  const _V3TodoNewListChip({required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'New list',
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      key: V3TodoPage.newListChipKey,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Center(
          widthFactor: 1,
          child: CustomPaint(
            foregroundPainter: const _DashedPillPainter(),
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

class _DashedPillPainter extends CustomPainter {
  const _DashedPillPainter();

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
  bool shouldRepaint(covariant _DashedPillPainter oldDelegate) => false;
}

/// The segment bar (`486:33128`): one segment a to-do, green when done.
/// Past 40 to-dos it is one bar, so each mark stays visible.
class _V3TodoProgressBar extends StatelessWidget {
  static const int _maxSegments = 40;
  static const double _height = V3Space.navPadding;

  final int done;
  final int total;

  const _V3TodoProgressBar({
    super.key,
    required this.done,
    required this.total,
  });

  Widget _bit(Color c) => Container(
    height: _height,
    decoration: CoveShape.decoration(V3Radius.swatch, color: c),
  );

  @override
  Widget build(BuildContext context) {
    final bar = total > _maxSegments
        ? Row(
            children: [
              Expanded(flex: done, child: _bit(V3Colors.good)),
              if (done < total) ...[
                const SizedBox(width: V3Space.xs),
                Expanded(flex: total - done, child: _bit(V3Colors.line)),
              ],
            ],
          )
        : Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: V3Space.xs),
                Expanded(
                  child: _bit(i < done ? V3Colors.good : V3Colors.line),
                ),
              ],
            ],
          );
    return ExcludeSemantics(child: bar);
  }
}

/// The 22 round-cornered tick box (`486:33135`).
class _V3TodoBox extends StatelessWidget {
  final bool on;
  final bool ghost;
  const _V3TodoBox({this.on = false, this.ghost = false});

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
            size: V3Size.addHeaderChevron,
            color: V3Colors.paper,
            excludeFromSemantics: true,
          )
        : null,
  );
}

/// One to-do (`486:33134`): tick box, title, estimate line, owner.
/// Ticking slides it off softly (none with reduce motion) before it moves.
class _V3TodoRow extends StatefulWidget {
  final LocalListItem item;
  final bool done;
  final bool showSeparator;
  final String? subLine;
  final List<V3AvatarPerson> people;
  final String? ownerName;
  final VoidCallback onTick;
  final VoidCallback onOpen;

  const _V3TodoRow({
    super.key,
    required this.item,
    required this.done,
    required this.showSeparator,
    required this.subLine,
    required this.people,
    required this.ownerName,
    required this.onTick,
    required this.onOpen,
  });

  @override
  State<_V3TodoRow> createState() => _V3TodoRowState();
}

class _V3TodoRowState extends State<_V3TodoRow> {
  static const double _tickWidth = V3Size.navIcon + V3Space.gridGap;
  bool _leaving = false;

  @override
  void didUpdateWidget(covariant _V3TodoRow old) {
    super.didUpdateWidget(old);
    if (old.done != widget.done) _leaving = false;
  }

  void _tick() {
    if (_leaving) return;
    final d = V3Motion.resolve(context, V3Motion.chart);
    if (d == Duration.zero) return widget.onTick();
    setState(() => _leaving = true);
    Future<void>.delayed(d, () {
      if (mounted) widget.onTick();
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final shownOn = widget.done != _leaving;
    final motion = V3Motion.resolve(context, V3Motion.chart);
    final detail = [
      item.title,
      ?widget.subLine,
      ?widget.ownerName,
    ].join(', ');

    final visual = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: V3Space.xxs / 2),
          child: _V3TodoBox(on: shownOn),
        ),
        const SizedBox(width: V3Space.gridGap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
                style: V3Text.rowTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: widget.done ? V3Colors.midText : V3Colors.ink,
                  decoration: widget.done ? TextDecoration.lineThrough : null,
                  decorationColor: V3Colors.midText,
                ),
              ),
              if (widget.subLine != null) ...[
                const SizedBox(height: V3Space.xxs),
                V3InlineMonoText(
                  key: V3TodoPage.subLineKey(item.id),
                  text: widget.subLine!,
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (widget.people.isNotEmpty) ...[
          const SizedBox(width: V3Space.gridGap),
          V3AvatarStack(
            key: V3TodoPage.ownerKey(item.id),
            people: widget.people,
            size: V3AvatarSize.s24,
          ),
        ],
      ],
    );

    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: widget.showSeparator
            ? const Border(
                bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              )
            : null,
      ),
      child: Stack(
        children: [
          Semantics(
            sortKey: const OrdinalSortKey(1),
            button: true,
            label: detail,
            onTap: widget.onOpen,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpen,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: V3Space.cardPadding,
                  ),
                  child: visual,
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _tickWidth + V3Space.sheetTopPadding,
            child: Semantics(
              sortKey: const OrdinalSortKey(0),
              checked: widget.done,
              label: item.title,
              onTap: _tick,
              excludeSemantics: true,
              child: GestureDetector(
                key: V3TodoPage.tickKey(item.id),
                behavior: HitTestBehavior.opaque,
                onTap: _tick,
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: AnimatedSlide(
        offset: _leaving ? const Offset(0.04, 0) : Offset.zero,
        duration: motion,
        curve: V3Motion.easing,
        child: AnimatedOpacity(
          opacity: _leaving ? 0 : 1,
          duration: motion,
          curve: V3Motion.easing,
          child: row,
        ),
      ),
    );
  }
}

/// "Add to `list`": type and press enter; it adds and stays ready
/// (`486:33144`).
class _V3TodoAddRow extends StatelessWidget {
  final String listName;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;

  const _V3TodoAddRow({
    required this.listName,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
    child: Row(
      children: [
        const _V3TodoBox(ghost: true),
        const SizedBox(width: V3Space.gridGap),
        Expanded(
          child: TextField(
            key: V3TodoPage.addFieldKey,
            controller: controller,
            focusNode: focusNode,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            style: V3Text.rowTitle.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.ink,
            ),
            cursorColor: V3Colors.burnt,
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                vertical: V3Space.cardPadding,
              ),
              hintText: 'Add to $listName',
              hintStyle: V3Text.rowTitle.copyWith(
                fontWeight: FontWeight.w500,
                color: V3Colors.midText,
              ),
            ),
            // Keeps the keyboard up for the next one.
            onEditingComplete: () {},
            onSubmitted: (_) => onSubmit(),
          ),
        ),
      ],
    ),
  );
}

/// Day one (`486:36075`). The line icon stands where the frame has the
/// to-do illustration (Phase 9 ships the art).
class _V3TodoDayOne extends StatelessWidget {
  final VoidCallback onAddTodo;
  final VoidCallback onStartList;

  const _V3TodoDayOne({required this.onAddTodo, required this.onStartList});

  @override
  Widget build(BuildContext context) => Column(
    key: V3TodoPage.dayOneKey,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: V3Space.md),
      // PHASE 9: to-do illustration (486:36075) in place of this line icon;
      // the slot keeps the illustration's height.
      SizedBox(
        height: V3Size.illustrationMedium,
        child: Align(
          alignment: Alignment.centerLeft,
          child: V3Icons.of(
            V3IconKey.tasks,
            size: V3Size.illustrationSmall,
            color: V3Colors.ink,
            excludeFromSemantics: true,
          ),
        ),
      ),
      const SizedBox(height: V3Space.pageMargin),
      Semantics(
        header: true,
        child: Text(
          'Nothing to do. Nice.',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
      ),
      const SizedBox(height: V3Space.navPadding),
      Text(
        'Lists for groceries, packing or the house. Tick things off together.',
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
      const SizedBox(height: V3Space.pickerSectionTop),
      Semantics(
        header: true,
        child: Text(
          'START HERE',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
      ),
      const SizedBox(height: V3Space.gridGap),
      _V3TodoStepCard(
        key: V3TodoPage.dayOneStepKey(1),
        title: 'Add a to-do',
        subtitle: 'Type it, press enter. Done.',
        step: '01',
        onTap: onAddTodo,
      ),
      const SizedBox(height: V3Space.sheetTopPadding),
      _V3TodoStepCard(
        key: V3TodoPage.dayOneStepKey(2),
        title: 'Start a list',
        subtitle: 'Groceries, Goa packing.',
        step: '02',
        onTap: onStartList,
      ),
    ],
  );
}

/// A day-one start row (the Accounts and cards step card, V3.5e).
class _V3TodoStepCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String step;
  final VoidCallback onTap;

  const _V3TodoStepCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.step,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    // PHASE 9: small to-do illustration in place of this line icon.
    final icon = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      alignment: Alignment.center,
      child: V3Icons.of(
        V3IconKey.tasks,
        size: V3Size.fabIcon,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
    );
    final badge = Text(
      step,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.midText,
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text(subtitle, style: V3Text.small.copyWith(color: V3Colors.graphite)),
      ],
    );
    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $step: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [icon, const Spacer(), badge]),
                  const SizedBox(height: V3Space.sm),
                  words,
                ],
              )
            : Row(
                children: [
                  icon,
                  const SizedBox(width: V3Space.cardPadding),
                  Expanded(child: words),
                  const SizedBox(width: V3Space.sm),
                  badge,
                ],
              ),
      ),
    );
  }
}
