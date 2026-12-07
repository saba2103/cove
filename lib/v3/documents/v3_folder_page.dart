import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'v3_add_paper_sheet.dart';
import 'v3_documents_common.dart';
import 'v3_documents_page.dart' show kOtherPapersFolderId, kOtherPapersFolderName;
import 'v3_paper_page.dart';

/// Cove v3 **a folder** (`V3.8h` item 2, Figma 486:33676): its name, count,
/// "Rename", the paper rows (a lock icon for Only you) and "Add to" plus the folder name.
/// The rows build lazily, so a folder of 100 papers scrolls smoothly.
class V3FolderPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_folder_page');
  static const ValueKey<String> renameKey = ValueKey('v3_folder_rename');
  static const ValueKey<String> backKey = ValueKey('v3_folder_back');
  static const ValueKey<String> countKey = ValueKey('v3_folder_count');
  static const ValueKey<String> addKey = ValueKey('v3_folder_add');
  static ValueKey<String> paperRowKey(String id) => ValueKey('v3_folder_paper_$id');
  static ValueKey<String> lockKey(String id) => ValueKey('v3_folder_lock_$id');

  final String folderId;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3FolderPage({super.key, required this.folderId, this.hasBottomNav = true, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    required String folderId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          builder: (_) => V3FolderPage(folderId: folderId, hasBottomNav: hasBottomNav, onSelectNavPlace: onSelectNavPlace),
        ),
      );

  @override
  ConsumerState<V3FolderPage> createState() => _V3FolderPageState();
}

class _V3FolderPageState extends ConsumerState<V3FolderPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The folder's name, or "Documents" before the folders load.
  String _folderName() {
    if (widget.folderId == kOtherPapersFolderId) return kOtherPapersFolderName;
    final folders = ref.watch(v3DocFoldersProvider).value;
    return folders?.where((f) => f.id == widget.folderId).firstOrNull?.name ?? 'Documents';
  }

  @override
  Widget build(BuildContext context) {
    final page = Builder(builder: (context) {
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
        // While locked the page shows nothing of the papers, not even the
        // folder's name.
        title: 'Documents',
        backKey: V3FolderPage.backKey,
        builder: (context) => _buildPage(context, bottomBar),
      );
    });
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: widget.hasBottomNav, child: page);
  }

  Future<void> _rename(LocalDocFolder folder) async {
    final host = V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;
    final name = await V3PaperTextSheet.show(context, title: 'Rename folder', initial: folder.name);
    if (name == null || name == folder.name) return;
    await ref.read(v3PapersRepositoryProvider).renameFolder(folder.id, name);
    host?.show(CoveToastEntry(message: 'Renamed to $name'));
  }

  Widget _buildPage(BuildContext context, Widget? bottomBar) {
    final folders = ref.watch(v3DocFoldersProvider).value;
    final all = ref.watch(v3VisiblePapersProvider).value;
    final topPadding = V3Scaffold.topPaddingFor(context) - V3Space.gridGap;
    final isOther = widget.folderId == kOtherPapersFolderId;
    final folder = folders?.where((f) => f.id == widget.folderId).firstOrNull;
    if (all == null || folders == null || (folder == null && !isOther)) {
      return V3Scaffold(
        key: V3FolderPage.pageKey,
        controller: _scroll,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPadding,
        bottomBar: bottomBar,
        header: V3PageHeader(
          title: _folderName(),
          onBack: () => Navigator.of(context).maybePop(),
          backButtonKey: V3FolderPage.backKey,
        ),
        body: const SizedBox.shrink(),
      );
    }
    final known = {for (final f in folders) f.id};
    final papers = isOther
        ? all.where((p) => !known.contains(p.folderId)).toList()
        : all.where((p) => p.folderId == widget.folderId).toList();
    final name = folder?.name ?? kOtherPapersFolderName;
    final today = ref.watch(homeClockNowProvider);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3PageHeader(
          title: name,
          onBack: () => Navigator.of(context).maybePop(),
          backButtonKey: V3FolderPage.backKey,
          trailing: folder == null
              ? null
              : V3DocumentsPillButton(
                  key: V3FolderPage.renameKey,
                  label: 'Rename',
                  semanticLabel: 'Rename $name',
                  onTap: () => unawaited(_rename(folder)),
                ),
          subtitleChild: V3InlineMonoText(
            key: V3FolderPage.countKey,
            text: folderPapersLine(papers.length),
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.lg),
        Container(height: V3Size.hairline, color: V3Colors.ink),
        // The frame leaves 14 between the rule and the first paper.
        const SizedBox(height: V3Space.cardPadding),
      ],
    );

    return V3Scaffold.slivers(
      key: V3FolderPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPadding,
      headerGap: 0,
      bottomBar: bottomBar,
      header: header,
      bodySlivers: [
        SliverList.builder(
          addAutomaticKeepAlives: false,
          itemCount: papers.length,
          itemBuilder: (context, i) => _paperRow(context, papers[i], today, last: i == papers.length - 1),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.pageMargin),
            child: V3Button.secondary(
              key: V3FolderPage.addKey,
              label: 'Add to $name',
              expand: true,
              onPressed: () => unawaited(
                V3AddPaperSheet.show(context, folderId: folder?.id),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _paperRow(BuildContext context, LocalPaper p, DateTime today, {required bool last}) {
    final line = paperFolderRowLine(p, today: today);
    final private = p.visibility == 'justOwner';
    final chevron = V3Icons.of(V3IconKey.chevronRight, size: V3Size.addHeaderChevron, color: V3Colors.midMark, excludeFromSemantics: true);
    return V3Row(
      key: V3FolderPage.paperRowKey(p.id),
      title: p.name,
      leading: V3Icons.of(V3IconKey.doc, size: V3Space.pageMargin, color: V3Colors.graphite, excludeFromSemantics: true),
      subLine: line,
      subLineWidget: V3InlineMonoText(
        text: line,
        proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (private) ...[
            V3Icons.of(
              V3IconKey.lock,
              key: V3FolderPage.lockKey(p.id),
              size: V3Size.linkArrow,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: V3Space.gridGap),
          ],
          chevron,
        ],
      ),
      showSeparator: !last,
      semanticLabel: '${p.name}, $line',
      excludeSemanticsWhenLabeled: true,
      onTap: () => unawaited(
        V3PaperPage.push(context, paperId: p.id, hasBottomNav: widget.hasBottomNav, onSelectNavPlace: widget.onSelectNavPlace),
      ),
    );
  }
}
