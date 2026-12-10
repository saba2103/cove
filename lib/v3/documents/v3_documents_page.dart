import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'paper_lock.dart';
import 'papers_repository.dart' show paperVisibleTo;
import 'v3_add_paper_sheet.dart';
import 'v3_documents_common.dart';
import 'v3_documents_stack.dart';
import 'v3_paper_item_sheet.dart';

/// "Other papers": shared papers whose folder this phone does not have (a
/// folder the other phone added). NO-FRAME; flagged in the report.
const String kOtherPapersFolderId = '__other__';
const String kOtherPapersFolderName = 'Other papers';

/// The foot line (486:33563).
const String kDocumentsFootLine = "Locked with your phone's lock. You pick who sees each paper.";

/// Cove v3 **Documents** (`V3.8h` item 1, Figma 486:33563; day one 486:36175).
///
/// The phone's lock runs first; nothing of the papers shows until it opens.
/// Then the count and due line, the folder stack (`V3.19a`, 692:44177; due
/// dates show on the folders' tabs, nowhere else) and the foot line. Leaving
/// Documents locks it again.
///
/// A folder opens and closes in place (`V3.19b`, 692:44242): the header
/// stays, its arrow closes the folder. [initialFolderId] opens the page with
/// that folder already open (the deep link, [V3FolderPage]); with
/// [folderOnly] the arrow then goes back where it came from.
class V3DocumentsPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/documents';
  static const ValueKey<String> pageKey = ValueKey('v3_documents_page');
  static const ValueKey<String> plusKey = ValueKey('v3_documents_plus');
  static const ValueKey<String> backKey = ValueKey('v3_documents_back');
  static const ValueKey<String> countKey = ValueKey('v3_documents_count');
  static const ValueKey<String> editFoldersKey = ValueKey('v3_documents_edit_folders');
  static const ValueKey<String> footKey = ValueKey('v3_documents_foot');
  static const ValueKey<String> dayOneKey = ValueKey('v3_documents_day_one');
  static const ValueKey<String> dayOneAddKey = ValueKey('v3_documents_day_one_add');
  static const ValueKey<String> dayOneWhoKey = ValueKey('v3_documents_day_one_who');
  static ValueKey<String> comingUpRowKey(String id) => ValueKey('v3_documents_soon_$id');
  static ValueKey<String> folderRowKey(String id) => ValueKey('v3_documents_folder_$id');

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// The folder open when the page opens.
  final String? initialFolderId;

  /// Reached for one folder (a deep link): its arrow leaves the page.
  final bool folderOnly;

  const V3DocumentsPage({
    super.key,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
    this.initialFolderId,
    this.folderOnly = false,
  });

  static Future<void> push(BuildContext context, {ValueChanged<V3NavPlace>? onSelectNavPlace}) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => V3DocumentsPage(onSelectNavPlace: onSelectNavPlace),
        ),
      );

  @override
  ConsumerState<V3DocumentsPage> createState() => _V3DocumentsPageState();
}

class _V3DocumentsPageState extends ConsumerState<V3DocumentsPage> with SingleTickerProviderStateMixin {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();
  late final PaperLockController _lock;

  /// The one controller that drives every open and close (`V3.19b` item 7).
  late final AnimationController _clock;
  final FocusNode _nameFocus = FocusNode(debugLabel: 'documents_open_folder_name');

  /// The folder open (or opening, or closing); null when the stack is shut.
  late String? _openId = widget.initialFolderId;

  /// The move under way; null at rest.
  V3DocMove? _move;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(paperLockProvider.notifier);
    _clock = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    // Opening Documents again asks for the lock again.
    try {
      _lock.lock();
    } catch (_) {}
    _clock.dispose();
    _nameFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Future<void> _run(V3DocMove move) async {
    _clock.duration = Duration(microseconds: (V3DocMotion.seconds(move) * Duration.microsecondsPerSecond).round());
    await _clock.forward(from: 0);
  }

  /// Opens [id] in place: one move, no push. A tap while a folder moves or
  /// is open does nothing (a quick second tap).
  Future<void> _openFolder(String id) async {
    if (_move != null || _openId != null) return;
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
    final move = _reduceMotion ? V3DocMove.fadeOpen : V3DocMove.open;
    setState(() {
      _openId = id;
      _move = move;
    });
    await _run(move);
    if (!mounted) return;
    setState(() => _move = null);
    // The reader lands on the folder's name.
    _nameFocus.requestFocus();
  }

  /// Closes the open folder: the same move backwards, in two beats. Reached
  /// for one folder, the arrow leaves the page instead.
  Future<void> _closeFolder() async {
    if (_move != null || _openId == null) return;
    if (widget.folderOnly) {
      unawaited(Navigator.of(context).maybePop());
      return;
    }
    final move = _reduceMotion ? V3DocMove.fadeClose : V3DocMove.close;
    setState(() => _move = move);
    await _run(move);
    if (!mounted) return;
    setState(() {
      _openId = null;
      _move = null;
    });
  }

  /// A paper saved from this page lands in its folder, opened in place.
  void _landIn(String folderId) {
    if (!mounted) return;
    _clock.stop();
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
    setState(() {
      _openId = folderId;
      _move = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = Builder(builder: _buildGated);
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: widget.hasBottomNav, child: page);
  }

  Widget _buildGated(BuildContext context) {
    final bottomBar = v3DocumentsBottomBar(
      context,
      ref,
      hasBottomNav: widget.hasBottomNav,
      scroll: _scroll,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
    final gate = V3DocumentsLockGate(
      hasBottomNav: widget.hasBottomNav,
      bottomBar: bottomBar,
      title: 'Documents',
      backKey: V3DocumentsPage.backKey,
      builder: (context) => _buildPage(context, bottomBar),
    );
    // Back (the system's, or a swipe) closes an open folder first.
    return PopScope(
      canPop: _openId == null || widget.folderOnly,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_closeFolder());
      },
      child: gate,
    );
  }

  void _openAdd(BuildContext context, {String? folderId}) => unawaited(
        V3AddPaperSheet.show(context, folderId: folderId, onSaved: (_, folder) => _landIn(folder)),
      );

  Widget _buildPage(BuildContext context, Widget? bottomBar) {
    final papers = ref.watch(v3VisiblePapersProvider).value;
    final folders = ref.watch(v3DocFoldersProvider).value;
    final topPadding = V3Scaffold.topPaddingFor(context) - V3Space.gridGap;
    if (papers == null || folders == null) {
      return V3Scaffold(
        key: V3DocumentsPage.pageKey,
        controller: _scroll,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPadding,
        bottomBar: bottomBar,
        header: _header(context),
        body: const SizedBox.shrink(),
      );
    }
    if (papers.isEmpty) return _dayOne(context, bottomBar);

    final today = ref.watch(homeClockNowProvider);
    final viewer = ref.watch(v3PaperViewerIdProvider);
    final due = papersDue(papers, viewerId: viewer, today: today).length;
    final stack = docStackFolders(
      folders: folders,
      papers: papers,
      viewerId: viewer,
      today: today,
      extra: (id: kOtherPapersFolderId, name: kOtherPapersFolderName),
    );

    Widget sorted(double order, Widget child) =>
        Semantics(sortKey: OrdinalSortKey(order), container: true, explicitChildNodes: true, child: child);

    // The open folder, if it is still there (a folder deleted on the other
    // phone closes the stack).
    final open = stack.where((f) => f.id == _openId).firstOrNull;
    final openFolderId = open == null || open.id == kOtherPapersFolderId ? null : open.id;

    final line = paperStackCountLine(papers.length, due);
    final header = sorted(
      1,
      _header(
        context,
        open: open,
        trailing: V3HeaderIconButton(
          key: V3DocumentsPage.plusKey,
          semanticLabel: 'Add a paper',
          foregroundColor: V3Colors.ink,
          icon: V3Icons.of(V3IconKey.plus, size: V3Size.fabIcon, color: V3Colors.ink, excludeFromSemantics: true),
          // Open, the + adds to this folder.
          onTap: () => _openAdd(context, folderId: openFolderId),
        ),
        sub: V3InlineMonoText(
          key: V3DocumentsPage.countKey,
          text: line,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
        ),
      ),
    );

    Widget? inside;
    if (open != null) {
      final known = {for (final f in folders) f.id};
      final inIt = [
        for (final p in papers)
          if (paperVisibleTo(p, viewer) &&
              (open.id == kOtherPapersFolderId ? !known.contains(p.folderId) : p.folderId == open.id))
            p,
      ];
      inside = V3DocFolderPapers(
        papers: inIt,
        today: today,
        dueIds: {for (final p in papersDue(inIt, viewerId: viewer, today: today)) p.id},
        onOpenPaper: (id) => unawaited(V3PaperItem.open(context, id)),
        onAdd: () => _openAdd(context, folderId: openFolderId),
      );
    }

    Widget foot = Text(
      kDocumentsFootLine,
      key: V3DocumentsPage.footKey,
      style: V3Text.small.copyWith(color: V3Colors.graphite),
    );
    final move = _move;
    if (move != null && open != null) {
      // The foot line waits out the move (change log 08).
      foot = AnimatedBuilder(
        animation: _clock,
        builder: (context, child) => Opacity(
          opacity: V3DocMotion.noteOpacity(move, _clock.value * V3DocMotion.seconds(move)),
          child: child,
        ),
        child: foot,
      );
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sorted(
          2,
          V3DocStack(
            folders: stack,
            onOpen: (id) => unawaited(_openFolder(id)),
            openId: open?.id,
            move: open == null ? null : move,
            clock: _clock,
            papers: inside,
            onClose: () => unawaited(_closeFolder()),
            nameFocus: _nameFocus,
          ),
        ),
        const SizedBox(height: V3Space.lg),
        sorted(3, foot),
        // NO-FRAME (V3.19a): 692:44177 drops the "Folders" section and its
        // "Edit"; until V3.19c says where Edit folders opens from, a quiet
        // link under the foot line keeps it reachable (closed stack only).
        if (open == null)
          sorted(
            4,
            Align(
              alignment: Alignment.centerLeft,
              child: V3Button.quiet(
                key: V3DocumentsPage.editFoldersKey,
                label: 'Edit folders',
                onPressed: () => unawaited(V3EditFoldersSheet.show(context)),
              ),
            ),
          ),
      ],
    );

    return V3Scaffold(
      key: V3DocumentsPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPadding,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: header,
      body: body,
    );
  }

  /// "Documents" beside the back arrow, with the + and the count line (72).
  /// With a folder open the row stays as it is; the arrow closes the folder.
  Widget _header(BuildContext context, {V3DocStackFolder? open, Widget? trailing, Widget? sub}) => V3PageHeader(
        title: 'Documents',
        onBack: open == null ? () => Navigator.of(context).maybePop() : () => unawaited(_closeFolder()),
        backButtonKey: V3DocumentsPage.backKey,
        backLabel: open == null || widget.folderOnly ? 'Back' : 'Close ${open.name}',
        trailing: trailing,
        subtitleChild: sub,
      );

  // --- day one (486:36175) ----------------------------------------------------

  Widget _dayOne(BuildContext context, Widget? bottomBar) {
    return V3Scaffold(
      key: V3DocumentsPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.md,
      bottomBar: bottomBar,
      header: _header(context),
      body: V3DayOneBody(
        key: V3DocumentsPage.dayOneKey,
        topGap: V3Space.md,
        picture: V3Art.documents,
        headline: 'Papers, safe and findable',
        line: 'IDs, insurance, warranties. Cove reminds you before anything runs out.',
        note: "Locked with your phone's lock.",
        steps: [
          V3DayOneStep(
            key: V3DocumentsPage.dayOneAddKey,
            title: 'Add a paper',
            subtitle: 'Take a photo or pick a file.',
            onTap: () => _openAdd(context),
          ),
          V3DayOneStep(
            key: V3DocumentsPage.dayOneWhoKey,
            title: 'Pick who sees it',
            subtitle: 'Just you, or both of you.',
            // "Who sees it" is part of adding a paper.
            onTap: () => _openAdd(context),
          ),
        ],
      ),
    );
  }
}

/// "Edit" on Folders: rename, reorder and add a folder.
// NO-FRAME: the frame shows only the "Edit" link; this sheet is built from
// the V3.2c sheet pattern.
class V3EditFoldersSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_edit_folders_sheet');
  static const ValueKey<String> addKey = ValueKey('v3_edit_folders_add');
  static ValueKey<String> rowKey(String id) => ValueKey('v3_edit_folder_$id');
  static ValueKey<String> upKey(String id) => ValueKey('v3_edit_folder_up_$id');
  static ValueKey<String> downKey(String id) => ValueKey('v3_edit_folder_down_$id');

  final V3ToastHostState? toastHost;
  const V3EditFoldersSheet({super.key, this.toastHost});

  static Future<void> show(BuildContext context) {
    final host = V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => V3EditFoldersSheet(toastHost: host),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(v3DocFoldersProvider).value ?? const <LocalDocFolder>[];
    final repo = ref.read(v3PapersRepositoryProvider);
    final homeId = ref.read(activeHomeIdProvider) ?? '';
    void toast(String m) => toastHost?.show(CoveToastEntry(message: m));

    Future<void> move(int from, int to) async {
      final ids = [for (final f in folders) f.id];
      final id = ids.removeAt(from);
      ids.insert(to, id);
      await repo.reorderFolders(homeId, ids);
      toast('Moved ${folders[from].name} ${to < from ? 'up' : 'down'}');
    }

    Future<void> rename(LocalDocFolder f) async {
      final name = await V3PaperTextSheet.show(context, title: 'Rename folder', initial: f.name);
      if (name == null || name == f.name) return;
      await repo.renameFolder(f.id, name);
      toast('Renamed to $name');
    }

    Future<void> add() async {
      final name = await V3PaperTextSheet.show(context, title: 'New folder', hint: 'Folder name');
      if (name == null || homeId.isEmpty) return;
      await repo.addFolder(homeId, name);
      toast('Added $name');
    }

    return V3Sheet(
      key: sheetKey,
      title: 'Folders',
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < folders.length; i++)
            V3Row(
              key: rowKey(folders[i].id),
              title: folders[i].name,
              semanticLabel: 'Rename ${folders[i].name}',
              onTap: () => unawaited(rename(folders[i])),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3PaperIconButton(
                    key: upKey(folders[i].id),
                    icon: V3IconKey.chevronUp,
                    semanticLabel: 'Move ${folders[i].name} up',
                    onTap: i == 0 ? null : () => unawaited(move(i, i - 1)),
                  ),
                  V3PaperIconButton(
                    key: downKey(folders[i].id),
                    icon: V3IconKey.chevronDown,
                    semanticLabel: 'Move ${folders[i].name} down',
                    onTap: i == folders.length - 1 ? null : () => unawaited(move(i, i + 1)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: V3Space.md),
          V3Button.secondary(
            key: addKey,
            label: 'Add a folder',
            expand: true,
            onPressed: () => unawaited(add()),
          ),
        ],
      ),
    );
  }
}
