import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../more/v3_todo_page.dart' show V3StepCard;
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'paper_lock.dart';
import 'papers_repository.dart';
import 'v3_add_paper_sheet.dart';
import 'v3_documents_common.dart';
import 'v3_folder_page.dart';
import 'v3_paper_page.dart';

/// "Other papers": shared papers whose folder this phone does not have (a
/// folder the other phone added). NO-FRAME; flagged in the report.
const String kOtherPapersFolderId = '__other__';
const String kOtherPapersFolderName = 'Other papers';

/// The foot line (486:33563).
const String kDocumentsFootLine = "Locked with your phone's lock. You pick who sees each paper.";

/// Cove v3 **Documents** (`V3.8h` item 1, Figma 486:33563; day one 486:36175).
///
/// The phone's lock runs first; nothing of the papers shows until it opens.
/// Then: the count, "Coming up" (within 90 days or past, soonest first),
/// "Folders" with "Edit" (rename, reorder, add), and the foot line. Leaving
/// Documents locks it again.
class V3DocumentsPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/documents';
  static const ValueKey<String> pageKey = ValueKey('v3_documents_page');
  static const ValueKey<String> plusKey = ValueKey('v3_documents_plus');
  static const ValueKey<String> countKey = ValueKey('v3_documents_count');
  static const ValueKey<String> comingUpKey = ValueKey('v3_documents_coming_up');
  static const ValueKey<String> editFoldersKey = ValueKey('v3_documents_edit_folders');
  static const ValueKey<String> footKey = ValueKey('v3_documents_foot');
  static const ValueKey<String> dayOneKey = ValueKey('v3_documents_day_one');
  static const ValueKey<String> dayOneAddKey = ValueKey('v3_documents_day_one_add');
  static const ValueKey<String> dayOneWhoKey = ValueKey('v3_documents_day_one_who');
  static ValueKey<String> comingUpRowKey(String id) => ValueKey('v3_documents_soon_$id');
  static ValueKey<String> folderRowKey(String id) => ValueKey('v3_documents_folder_$id');

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3DocumentsPage({super.key, this.hasBottomNav = true, this.onSelectNavPlace});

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

class _V3DocumentsPageState extends ConsumerState<V3DocumentsPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();
  late final PaperLockController _lock;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(paperLockProvider.notifier);
  }

  @override
  void dispose() {
    // Opening Documents again asks for the lock again.
    try {
      _lock.lock();
    } catch (_) {}
    _scroll.dispose();
    super.dispose();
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
    return V3DocumentsLockGate(
      hasBottomNav: widget.hasBottomNav,
      bottomBar: bottomBar,
      builder: (context) => _buildPage(context, bottomBar),
    );
  }

  void _openAdd(BuildContext context, {String? folderId}) =>
      unawaited(V3AddPaperSheet.show(context, folderId: folderId));

  void _openFolder(BuildContext context, String folderId) => unawaited(
        V3FolderPage.push(context, folderId: folderId, hasBottomNav: widget.hasBottomNav, onSelectNavPlace: widget.onSelectNavPlace),
      );

  void _openPaper(BuildContext context, String paperId) => unawaited(
        V3PaperPage.push(context, paperId: paperId, hasBottomNav: widget.hasBottomNav, onSelectNavPlace: widget.onSelectNavPlace),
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
        header: const V3DocumentsTopBar(),
        body: const SizedBox.shrink(),
      );
    }
    if (papers.isEmpty) return _dayOne(context, bottomBar);

    final today = ref.watch(homeClockNowProvider);
    final counts = ref.watch(v3PaperFolderCountsProvider).value ?? const {};
    final soon = ref.watch(v3PapersComingUpProvider).value ?? const <LocalPaper>[];
    final known = {for (final f in folders) f.id};
    final other = papers.where((p) => !known.contains(p.folderId)).toList();

    Widget sorted(double order, Widget child) =>
        Semantics(sortKey: OrdinalSortKey(order), container: true, explicitChildNodes: true, child: child);

    final header = sorted(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3DocumentsTopBar(
            trailing: Transform.translate(
              offset: const Offset((V3Size.minTapTarget - V3Size.iconPlate) / 2, 0),
              child: V3HeaderIconButton(
                key: V3DocumentsPage.plusKey,
                semanticLabel: 'Add a paper',
                foregroundColor: V3Colors.burnt,
                icon: V3Icons.of(V3IconKey.plus, size: V3Size.fabIcon, color: V3Colors.burnt, excludeFromSemantics: true),
                onTap: () => _openAdd(context),
              ),
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          Semantics(
            header: true,
            // Never breaks inside the word at large text (V3.8l).
            child: V3PageTitleText('Documents', style: V3Text.pageTitle.copyWith(color: V3Colors.ink)),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3DocumentsPage.countKey,
            text: paperCountLine(papers.length),
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ],
      ),
    );

    final soonRows = [
      for (var i = 0; i < soon.length; i++) _comingUpRow(context, soon[i], today, last: i == soon.length - 1),
    ];

    final folderRows = <Widget>[
      for (final f in folders)
        _folderRow(context, id: f.id, name: f.name, count: counts[f.id] ?? PaperFolderCount.zero),
      if (other.isNotEmpty)
        _folderRow(
          context,
          id: kOtherPapersFolderId,
          name: kOtherPapersFolderName,
          count: PaperFolderCount(
            papers: other.length,
            private: other.where((p) => p.visibility == 'justOwner').length,
          ),
        ),
    ];

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (soon.isNotEmpty)
          sorted(
            2,
            Column(
              key: V3DocumentsPage.comingUpKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3Section(label: 'Coming up', readout: '${soon.length}'),
                ...soonRows,
                const SizedBox(height: V3Space.lg + V3Space.xs),
              ],
            ),
          ),
        sorted(
          3,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              V3Section(
                label: 'Folders',
                trailing: V3Button.quiet(
                  key: V3DocumentsPage.editFoldersKey,
                  label: 'Edit',
                  semanticLabel: 'Edit folders',
                  onPressed: () => unawaited(V3EditFoldersSheet.show(context)),
                ),
              ),
              ...folderRows,
            ],
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        sorted(
          4,
          Text(
            kDocumentsFootLine,
            key: V3DocumentsPage.footKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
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

  Widget _comingUpRow(BuildContext context, LocalPaper p, DateTime today, {required bool last}) {
    final ends = parsePaperDate(p.endsOn)!;
    final days = paperDaysLeft(ends, today);
    final line = paperComingUpLine(p, today: today);
    final date = Text(
      paperDayMonth(ends),
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: paperIsUrgent(days) ? V3Colors.burnt : V3Colors.ink,
      ),
    );
    return V3Row(
      key: V3DocumentsPage.comingUpRowKey(p.id),
      title: p.name,
      leading: SizedBox(width: V3Size.iconPlate + V3Space.gridGap + V3Space.xs, child: date),
      subLine: line,
      subLineWidget: V3InlineMonoText(
        text: line,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
      ),
      trailing: _chevron,
      showSeparator: !last,
      semanticLabel: '${p.name}, ${paperDateSemantics(p, ends, days)}. $line',
      excludeSemanticsWhenLabeled: true,
      onTap: () => _openPaper(context, p.id),
    );
  }

  Widget _folderRow(BuildContext context, {required String id, required String name, required PaperFolderCount count}) {
    final line = folderCountLine(count.papers, count.private);
    return V3Row(
      key: V3DocumentsPage.folderRowKey(id),
      title: name,
      leadingIcon: V3Icons.of(V3IconKey.folder, size: V3Space.pageMargin, color: V3Colors.ink, excludeFromSemantics: true),
      subLine: line,
      subLineWidget: V3InlineMonoText(
        text: line,
        proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
      ),
      trailing: _chevron,
      semanticLabel: '$name, $line',
      excludeSemanticsWhenLabeled: true,
      onTap: () => _openFolder(context, id),
    );
  }

  // --- day one (486:36175) ----------------------------------------------------

  Widget _dayOne(BuildContext context, Widget? bottomBar) {
    return V3Scaffold(
      key: V3DocumentsPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.md,
      bottomBar: bottomBar,
      header: Semantics(
        header: true,
        // Never breaks inside the word at large text (V3.8l).
        child: V3PageTitleText('Documents', style: V3Text.pageTitle.copyWith(color: V3Colors.ink)),
      ),
      body: Column(
        key: V3DocumentsPage.dayOneKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: V3Space.md),
          // PHASE 9: the documents illustration (486:36175) in place of this
          // line icon; the slot keeps the illustration's height.
          SizedBox(
            height: V3Size.illustrationMedium,
            child: Align(
              alignment: Alignment.centerLeft,
              child: V3Icons.of(V3IconKey.doc, size: V3Size.illustrationSmall, color: V3Colors.ink, excludeFromSemantics: true),
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          Semantics(
            header: true,
            child: Text('Papers, safe and findable', style: V3Text.sheetTitle.copyWith(color: V3Colors.ink)),
          ),
          const SizedBox(height: V3Space.navPadding),
          Text(
            'IDs, insurance, warranties. Cove reminds you before anything runs out.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pickerSectionTop),
          Semantics(
            header: true,
            child: Text('START HERE', style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite)),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3StepCard(
            key: V3DocumentsPage.dayOneAddKey,
            title: 'Add a paper',
            subtitle: 'Take a photo or pick a file.',
            step: '01',
            // PHASE 9: the small paper illustration.
            icon: V3IconKey.doc,
            onTap: () => _openAdd(context),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          V3StepCard(
            key: V3DocumentsPage.dayOneWhoKey,
            title: 'Pick who sees it',
            subtitle: 'Just you, or both of you.',
            step: '02',
            icon: V3IconKey.user,
            // "Who sees it" is part of adding a paper.
            onTap: () => _openAdd(context),
          ),
          const SizedBox(height: V3Space.lg),
          Text("Locked with your phone's lock.", style: V3Text.small.copyWith(color: V3Colors.midText)),
        ],
      ),
    );
  }
}

final Widget _chevron = V3Icons.of(
  V3IconKey.chevronRight,
  size: V3Size.addHeaderChevron,
  color: V3Colors.midMark,
  excludeFromSemantics: true,
);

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
