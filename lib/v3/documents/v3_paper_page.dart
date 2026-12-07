import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDocumentRefData, PdfDocumentViewBuilder, PdfPageView, PdfViewer;

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider, HomeNowWidgetRef;
import '../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_photo_loading.dart';
import '../widgets/v3_photo_viewer.dart';
import '../widgets/v3_secure_screen.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'paper_file_store.dart';
import 'paper_reminders.dart' show paperRemindDays;
import 'papers_repository.dart';
import 'v3_add_paper_sheet.dart';
import 'v3_documents_common.dart';

/// Cove v3 **a paper** (`V3.8h` item 3, Figma 486:33719).
///
/// - The file card ("Policy PDF · 3 pages", "Tap to open") on the phone that
///   added it; on the other phone, "The file is on Saba's phone." instead.
/// - The date block when the date is within 90 days or past ("IN 32 DAYS" in
///   burnt at 30 days or fewer).
/// - Details, each editable in place; History (earlier versions); "Add the
///   new policy"; "Delete this paper".
class V3PaperPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_paper_page');
  static const ValueKey<String> editKey = ValueKey('v3_paper_edit');
  static const ValueKey<String> subtitleKey = ValueKey('v3_paper_subtitle');
  static const ValueKey<String> fileCardKey = ValueKey('v3_paper_file_card');
  static const ValueKey<String> photoPreviewKey = ValueKey('v3_paper_photo_preview');
  static const ValueKey<String> pdfCardKey = ValueKey('v3_paper_pdf_card');
  static const ValueKey<String> pdfPreviewKey = ValueKey('v3_paper_pdf_preview');
  static const ValueKey<String> pageCounterKey = ValueKey('v3_paper_page_counter');
  static const ValueKey<String> dotsKey = ValueKey('v3_paper_page_dots');
  static const ValueKey<String> loadingKey = ValueKey('v3_paper_preview_loading');
  static const ValueKey<String> cannotOpenKey = ValueKey('v3_paper_preview_cannot_open');
  static const ValueKey<String> retryKey = ValueKey('v3_paper_preview_retry');
  static ValueKey<String> previewPageKey(int i) => ValueKey('v3_paper_preview_page_$i');
  static const ValueKey<String> fileElsewhereKey = ValueKey('v3_paper_file_elsewhere');
  static const ValueKey<String> dateBlockKey = ValueKey('v3_paper_date_block');
  static const ValueKey<String> daysKey = ValueKey('v3_paper_days');
  static const ValueKey<String> renewKey = ValueKey('v3_paper_renew');
  static const ValueKey<String> deleteKey = ValueKey('v3_paper_delete');
  static const ValueKey<String> historyKey = ValueKey('v3_paper_history');
  static ValueKey<String> detailKey(String name) => ValueKey('v3_paper_detail_$name');
  static ValueKey<String> historyRowKey(String versionId) => ValueKey('v3_paper_history_$versionId');

  final String paperId;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3PaperPage({super.key, required this.paperId, this.hasBottomNav = true, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    required String paperId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          builder: (_) => V3PaperPage(paperId: paperId, hasBottomNav: hasBottomNav, onSelectNavPlace: onSelectNavPlace),
        ),
      );

  @override
  ConsumerState<V3PaperPage> createState() => _V3PaperPageState();
}

class _V3PaperPageState extends ConsumerState<V3PaperPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();

  /// Decrypted files, in memory only, for this page's life (`V3.10f`):
  /// the preview and the full-screen viewer share them; they go when the
  /// page closes.
  final Map<String, Future<Uint8List?>> _reads = {};

  Future<Uint8List?> _readFile(LocalPaperFile f, String homeId) => _reads[f.id] ??= ref
      .read(v3PaperFileStoreProvider)
      .read(f, homeId: homeId)
      .then<Uint8List?>((b) => b, onError: (Object _) => null);

  void _forget(LocalPaperFile f) => _reads.remove(f.id);

  @override
  void dispose() {
    _scroll.dispose();
    _reads.clear();
    super.dispose();
  }

  V3ToastHostState? get _host => V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;

  void _toast(String m, {VoidCallback? onUndo}) => _host?.show(CoveToastEntry(message: m, onUndo: onUndo));

  PapersRepository get _repo => ref.read(v3PapersRepositoryProvider);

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
        builder: (context) => _buildPage(context, bottomBar),
      );
    });
    // V3.11f: no screenshots while a paper is open.
    if (V3ToastHost.maybeOf(context) != null) return V3SecureScope(child: page);
    return V3SecureScope(child: V3ToastHost(key: _localToastHost, aboveNavBar: widget.hasBottomNav, child: page));
  }

  // --- edits ---------------------------------------------------------------

  Future<void> _editText(
    LocalPaper p, {
    required String key,
    required String title,
    String? hint,
    bool lastFour = false,
  }) async {
    final details = decodePaperDetails(p.detailsJson);
    final current = (details[key] as String?) ?? '';
    final v = await V3PaperTextSheet.show(
      context,
      title: title,
      initial: current,
      hint: hint,
      formatters: lastFour ? PaperLastFour.inputFormatters : null,
      keyboard: lastFour ? TextInputType.number : null,
      isValid: lastFour ? PaperLastFour.isValid : null,
    );
    if (v == null || v == current) return;
    await _repo.editPaper(p.id, details: {...details, key: v});
    _toast('Saved');
  }

  Future<void> _editDate(LocalPaper p) async {
    final today = ref.homeNow();
    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: p.kind == 'renews' ? 'Renews on' : 'Ends on',
      initialDate: parsePaperDate(p.endsOn) ?? today,
      today: today,
      allowClear: true,
    );
    if (res == null) return;
    final d = res.date;
    final key = res.cleared || d == null ? null : paperDateKey(DateTime(d.year, d.month, d.day));
    if (key == p.endsOn) return;
    await _repo.editPaper(p.id, endsOn: () => key);
    _toast('Saved');
  }

  Future<void> _editRemind(LocalPaper p) async {
    final current = paperRemindDays(p);
    final i = await V3PaperChoiceSheet.show(
      context,
      title: 'Remind me',
      options: [for (final c in kPaperRemindChoices) c.$2],
      selected: kPaperRemindChoices.indexWhere((c) => c.$2 == paperRemindLabel(current)),
    );
    if (i == null) return;
    await _repo.editPaper(p.id, remindDays: kPaperRemindChoices[i].$1);
    _toast('Saved');
  }

  Future<void> _editWho(LocalPaper p, String viewer) async {
    final i = await V3PaperChoiceSheet.show(
      context,
      title: 'Who sees it',
      options: const ['Both of you', 'Just you'],
      selected: p.visibility == 'both' ? 0 : 1,
    );
    if (i == null) return;
    final next = i == 0 ? 'both' : 'justOwner';
    if (next == p.visibility) return;
    final before = p.visibility;
    await _repo.setVisibility(p.id, next, viewerId: viewer);
    _toast(
      'Saved',
      onUndo: () => unawaited(_repo.setVisibility(p.id, before, viewerId: viewer)),
    );
  }

  Future<void> _editFolder(LocalPaper p, List<LocalDocFolder> folders) async {
    final i = await V3PaperChoiceSheet.show(
      context,
      title: 'Folder',
      options: [for (final f in folders) f.name],
      selected: folders.indexWhere((f) => f.id == p.folderId),
    );
    if (i == null || folders[i].id == p.folderId) return;
    await _repo.movePaper(p.id, folders[i].id);
    _toast('Moved to ${folders[i].name}');
  }

  Future<void> _rename(LocalPaper p) async {
    final v = await V3PaperTextSheet.show(context, title: 'Rename paper', initial: p.name);
    if (v == null || v == p.name) return;
    await _repo.editPaper(p.id, name: v);
    _toast('Renamed to $v');
  }

  Future<void> _delete(LocalPaper p, {required int pages, required int earlier}) async {
    final ok = await V3DeletePaperSheet.show(
      context,
      name: p.name,
      // Change 49's line for a shared paper; a "just me" paper keeps the
      // line that says what goes from this phone.
      body: p.visibility == 'both'
          ? V3DeletePaperSheet.sharedLine
          : paperDeleteBody(pages: pages, earlier: earlier, shared: false),
    );
    if (!ok || !mounted) return;
    final host = _host;
    final nav = Navigator.of(context);
    await _repo.deletePaper(p.id);
    if (nav.canPop()) nav.pop();
    host?.show(CoveToastEntry(message: '${p.name} deleted'));
  }

  void _openViewer(String versionId, String homeId) => unawaited(
        Navigator.of(context).push<void>(
          CupertinoPageRoute<void>(
            builder: (_) => V3PaperViewerPage(versionId: versionId, homeId: homeId),
          ),
        ),
      );

  // --- build ---------------------------------------------------------------

  Widget _buildPage(BuildContext context, Widget? bottomBar) {
    final paperAsync = ref.watch(v3PaperByIdProvider(widget.paperId));
    final folders = ref.watch(v3DocFoldersProvider).value ?? const <LocalDocFolder>[];
    final versions = ref.watch(v3PaperVersionsProvider(widget.paperId)).value ?? const <LocalPaperVersion>[];
    final viewer = ref.watch(v3PaperViewerIdProvider);
    final partnerName = ref.watch(v3PaperPartnerNameProvider);
    final today = ref.watch(homeClockNowProvider);
    final topPadding = V3Scaffold.topPaddingFor(context) - V3Space.gridGap;
    final p = paperAsync.value;
    if (p == null) {
      return V3Scaffold(
        key: V3PaperPage.pageKey,
        controller: _scroll,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPadding,
        bottomBar: bottomBar,
        header: const V3DocumentsTopBar(),
        body: const SizedBox.shrink(),
      );
    }

    final mine = p.ownerMemberId == viewer;
    final current = versions.where((v) => v.isCurrent).firstOrNull;
    final earlier = versions.where((v) => !v.isCurrent).toList();
    final files = current == null
        ? const <LocalPaperFile>[]
        : ref.watch(v3PaperVersionFilesProvider(current.id)).value ?? const <LocalPaperFile>[];
    final folder = folders.where((f) => f.id == p.folderId).firstOrNull;
    final folderName = folder?.name ?? 'Other papers';
    final details = decodePaperDetails(p.detailsJson);
    final ends = parsePaperDate(p.endsOn);
    final days = ends == null ? null : paperDaysLeft(ends, today);

    Widget sorted(double order, Widget child) =>
        Semantics(sortKey: OrdinalSortKey(order), container: true, explicitChildNodes: true, child: child);

    final header = sorted(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3DocumentsTopBar(
            trailing: V3DocumentsPillButton(
              key: V3PaperPage.editKey,
              label: 'Edit',
              semanticLabel: 'Rename ${p.name}',
              onTap: () => unawaited(_rename(p)),
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          // Wraps between words, never inside one (V3.8l).
          Semantics(header: true, child: V3PageTitleText(p.name, style: V3Text.pageTitle.copyWith(color: V3Colors.ink))),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3PaperPage.subtitleKey,
            text: paperSubtitle(folderName: folderName, paper: p, viewerId: viewer, partnerName: partnerName),
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ],
      ),
    );

    Widget? fileBlock;
    if (!mine) {
      fileBlock = Row(
        key: V3PaperPage.fileElsewhereKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3Icons.of(V3IconKey.doc, size: V3Size.addHeaderChevron, color: V3Colors.graphite, excludeFromSemantics: true),
          const SizedBox(width: V3Space.sm),
          Expanded(
            child: Text(
              paperFileElsewhereLine(partnerName),
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        ],
      );
    } else if (files.isNotEmpty && current != null) {
      final insurance = (folder?.id ?? '').endsWith(':insurance');
      final pdf = files.where((f) => f.mime == PaperFileLimits.pdf).firstOrNull;
      if (pdf != null) {
        fileBlock = _PdfCard(
          files: files,
          insurance: insurance,
          read: () => _readFile(pdf, p.homeId),
          readId: pdf.id,
          renderer: ref.watch(v3PaperPdfRendererProvider),
          onTap: () => _openViewer(current.id, p.homeId),
        );
      } else {
        fileBlock = _PhotoStrip(
          files: files,
          label: paperFileLabel(files, insurance: insurance),
          read: (f) => _readFile(f, p.homeId),
          forget: _forget,
          onOpen: (i) => unawaited(V3PhotoViewerPage.push(
            context,
            title: p.name,
            initialPage: i,
            pages: [for (final f in files) () => _readFile(f, p.homeId)],
          )),
        );
      }
      fileBlock = KeyedSubtree(key: V3PaperPage.fileCardKey, child: fileBlock);
    }

    Widget? dateBlock;
    if (ends != null && days != null && paperIsComingUp(days)) {
      final urgent = paperIsUrgent(days);
      final line = paperDateLine(p, days);
      dateBlock = Semantics(
        key: V3PaperPage.dateBlockKey,
        container: true,
        label: paperDateSemantics(p, ends, days),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: V3Space.sm,
              children: [
                Text(paperDateCaps(p, days), style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite)),
                V3InlineMonoText(
                  key: V3PaperPage.daysKey,
                  text: paperDaysCaps(days),
                  proseStyle: V3Text.tinyCaps.copyWith(color: urgent ? V3Colors.burnt : V3Colors.graphite),
                  monoStyle: V3Text.monoCaps.copyWith(color: urgent ? V3Colors.burnt : V3Colors.graphite),
                ),
              ],
            ),
            const SizedBox(height: V3Space.xs),
            // One line at any text size: it shrinks rather than wraps.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                paperDayMonth(ends),
                maxLines: 1,
                style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400, color: V3Colors.ink),
              ),
            ),
            if (line != null) ...[
              const SizedBox(height: V3Space.xs),
              Text(line, style: V3Text.small.copyWith(color: V3Colors.graphite)),
            ],
          ],
        ),
      );
    }

    final policy = details[PaperDetailKeys.policyLast4] as String?;
    final rows = <(String, String, String?, VoidCallback?)>[
      (
        'insurer',
        'Insurer',
        details[PaperDetailKeys.insurer] as String?,
        () => unawaited(_editText(p, key: PaperDetailKeys.insurer, title: 'Insurer')),
      ),
      (
        'policy',
        'Policy number',
        policy == null ? null : PaperLastFour.label(policy),
        // NO-FRAME: the hint "Last four digits".
        () => unawaited(_editText(p, key: PaperDetailKeys.policyLast4, title: 'Policy number', hint: 'Last four digits', lastFour: true)),
      ),
      (
        'covers',
        'Covers',
        details[PaperDetailKeys.covers] as String?,
        () => unawaited(_editText(p, key: PaperDetailKeys.covers, title: 'Covers')),
      ),
      (
        'date',
        p.kind == 'renews' ? 'Renews on' : 'Ends on',
        ends == null ? null : paperFullDate(ends),
        () => unawaited(_editDate(p)),
      ),
      ('remind', 'Remind me', paperRemindLabel(paperRemindDays(p)), () => unawaited(_editRemind(p))),
      // Only the owner changes who sees a paper (`V3.8g`).
      ('who', 'Who sees it', paperSeesWords(p), mine ? () => unawaited(_editWho(p, viewer)) : null),
      ('folder', 'Folder', folderName, () => unawaited(_editFolder(p, folders))),
    ];

    final detailRows = [
      for (var i = 0; i < rows.length; i++)
        V3Row(
          key: V3PaperPage.detailKey(rows[i].$1),
          title: rows[i].$2,
          titleWidget: Text(rows[i].$2, style: V3Text.secondary.copyWith(color: V3Colors.ink)),
          trailing: V3PaperValue(value: rows[i].$3, showChevron: rows[i].$4 != null),
          semanticLabel: '${rows[i].$2}, ${rows[i].$3 ?? 'Add'}',
          excludeSemanticsWhenLabeled: true,
          onTap: rows[i].$4,
        ),
    ];

    final history = earlier.isEmpty
        ? null
        : Column(
            key: V3PaperPage.historyKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              V3Section(label: 'History', readout: '${earlier.length}'),
              for (var i = 0; i < earlier.length; i++)
                _HistoryRow(
                  version: earlier[i],
                  last: i == earlier.length - 1,
                  onTap: mine ? () => _openViewer(earlier[i].id, p.homeId) : null,
                ),
            ],
          );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fileBlock != null) sorted(2, fileBlock),
        if (dateBlock != null) ...[const SizedBox(height: V3Space.lg), sorted(3, dateBlock)],
        const SizedBox(height: V3Space.lg),
        sorted(
          4,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              V3Section(
                label: 'Details',
                trailing: Text('Edit anytime', style: V3Text.small.copyWith(color: V3Colors.graphite)),
              ),
              ...detailRows,
            ],
          ),
        ),
        if (history != null) ...[const SizedBox(height: V3Space.lg), sorted(5, history)],
        const SizedBox(height: V3Space.pageMargin),
        if (mine)
          sorted(
            6,
            V3Button.primary(
              key: V3PaperPage.renewKey,
              label: 'Add the new policy',
              expand: true,
              onPressed: () => unawaited(V3AddPaperSheet.show(context, renewPaperId: p.id)),
            ),
          ),
        sorted(
          7,
          V3DeleteLink(
            buttonKey: V3PaperPage.deleteKey,
            label: 'Delete this paper',
            onPressed: () => unawaited(_delete(p, pages: mine ? files.length : 0, earlier: mine ? earlier.length : 0)),
          ),
        ),
      ],
    );

    return V3Scaffold(
      key: V3PaperPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPadding,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: header,
      body: body,
    );
  }
}

/// A photo paper's pages on the page itself (`V3.10f` item 2): fitted on
/// a white card; several pages swipe, with "Page 1 of 3" and dots. A tap
/// opens the full-screen viewer at that page.
// NO-FRAME: the inline photo preview replaces the dashed "Tap to open" box
// of 486:33719 for photos (V3.10f).
class _PhotoStrip extends StatefulWidget {
  final List<LocalPaperFile> files;
  final String label;
  final Future<Uint8List?> Function(LocalPaperFile) read;
  final void Function(LocalPaperFile) forget;
  final ValueChanged<int> onOpen;
  const _PhotoStrip({
    required this.files,
    required this.label,
    required this.read,
    required this.forget,
    required this.onOpen,
  });

  @override
  State<_PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<_PhotoStrip> {
  final PageController _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.files.length;
    final strip = AspectRatio(
      aspectRatio: 4 / 3,
      child: CoveShape.clip(
        V3Radius.card,
        smoothing: V3Radius.smoothing,
        ColoredBox(
          color: V3Colors.paper,
          child: V3HiddenWhenAway(
            child: PageView.builder(
              controller: _pages,
              itemCount: n,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => _PreviewPage(
                key: V3PaperPage.previewPageKey(i),
                file: widget.files[i],
                read: widget.read,
                forget: widget.forget,
                semanticLabel: n > 1 ? '${widget.label}, page ${i + 1} of $n. Tap to open' : '${widget.label}. Tap to open',
                onOpen: () => widget.onOpen(i),
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      key: V3PaperPage.photoPreviewKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip,
        if (n > 1) ...[
          const SizedBox(height: V3Space.sm),
          Row(
            children: [
              Expanded(
                // The page is in the strip's own label ("page 1 of 3").
                child: ExcludeSemantics(
                  child: V3InlineMonoText(
                  key: V3PaperPage.pageCounterKey,
                  text: 'Page ${_index + 1} of $n',
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
                  ),
                ),
              ),
              ExcludeSemantics(
                child: Row(
                  key: V3PaperPage.dotsKey,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < n; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: V3Space.xs),
                        child: AnimatedContainer(
                          duration: V3Motion.resolve(context, V3Motion.quick),
                          width: V3Space.sm,
                          height: V3Space.sm,
                          decoration: CoveShape.decoration(
                            V3Radius.pill,
                            color: i == _index ? V3Colors.ink : V3Colors.ghost,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// One page of the strip: decrypting, the picture (decoded at the strip's
/// size, released when it leaves), or "Can't open this file" with Try again.
class _PreviewPage extends StatefulWidget {
  final LocalPaperFile file;
  final Future<Uint8List?> Function(LocalPaperFile) read;
  final void Function(LocalPaperFile) forget;
  final String semanticLabel;
  final VoidCallback onOpen;
  const _PreviewPage({
    super.key,
    required this.file,
    required this.read,
    required this.forget,
    required this.semanticLabel,
    required this.onOpen,
  });

  @override
  State<_PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<_PreviewPage> {
  late Future<Uint8List?> _bytes = widget.read(widget.file);
  ImageProvider? _image;

  @override
  void dispose() {
    unawaited(_image?.evict());
    super.dispose();
  }

  void _retry() => setState(() {
        widget.forget(widget.file);
        unawaited(_image?.evict());
        _image = null;
        _bytes = widget.read(widget.file);
      });

  Widget _cannotOpen() => Center(
        key: V3PaperPage.cannotOpenKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(V3Space.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(kV3PhotoCannotOpen, textAlign: TextAlign.center, style: V3Text.secondary.copyWith(color: V3Colors.graphite)),
              const SizedBox(height: V3Space.sm),
              V3Button.secondary(key: V3PaperPage.retryKey, label: 'Try again', onPressed: _retry),
            ],
          ),
        ),
      );

  /// The same loader while the bytes decrypt and while they decode, so the
  /// delay counts from the start (`V3.11f`).
  final GlobalKey _reveal = GlobalKey();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _bytes,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            // Still decrypting: the calm loader (V3.11f), still with Reduce Motion.
            return ExcludeSemantics(
              child: V3PhotoReveal(key: _reveal, image: null, loadingKey: V3PaperPage.loadingKey),
            );
          }
          final bytes = snap.data;
          if (bytes == null) return _cannotOpen();
          return LayoutBuilder(builder: (context, c) {
            _image ??= v3PhotoProvider(bytes, v3PhotoDecodeBox(c.biggest, MediaQuery.devicePixelRatioOf(context)));
            return Semantics(
              button: true,
              image: true,
              label: widget.semanticLabel,
              onTap: widget.onOpen,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpen,
                child: SizedBox(
                  width: c.maxWidth,
                  height: c.maxHeight,
                  child: V3PhotoReveal(
                    key: _reveal,
                    image: _image,
                    fit: BoxFit.contain,
                    loadingKey: V3PaperPage.loadingKey,
                    failedChild: _cannotOpen(),
                  ),
                ),
              ),
            );
          });
        },
      );
}

/// Draws a PDF's first page from bytes in memory, and says how many pages
/// it has. Null when the app has no PDF renderer (tests inject a fake).
abstract class PaperPdfRenderer {
  const PaperPdfRenderer();
  Widget firstPage(Uint8List bytes, String id, Widget Function(Widget? page, int? pageCount) builder);
}

/// `pdfrx` (already in the app for the viewer): pdfium reads the bytes in
/// memory, nothing decrypted touches the disk.
class _PdfrxRenderer extends PaperPdfRenderer {
  const _PdfrxRenderer();

  @override
  Widget firstPage(Uint8List bytes, String id, Widget Function(Widget? page, int? pageCount) builder) =>
      PdfDocumentViewBuilder(
        documentRef: PdfDocumentRefData(bytes, sourceName: 'paper-preview-$id'),
        builder: (context, doc) => builder(
          doc == null ? null : PdfPageView(document: doc, pageNumber: 1, maximumDpi: 96),
          doc?.pages.length,
        ),
        errorBuilder: (context, _, _) => builder(null, null),
      );
}

final v3PaperPdfRendererProvider = Provider<PaperPdfRenderer?>((ref) => const _PdfrxRenderer());

/// A PDF paper's card (`V3.10f` item 2): "Policy PDF", its pages and size,
/// and the first page when the app can draw it. The picked file's own name
/// is not kept (only the paper's name, already the page title). A tap opens the
/// viewer as before.
// NO-FRAME: the PDF card replaces the dashed box of 486:33719 (V3.10f); the
// size words ("1.2 MB").
class _PdfCard extends StatefulWidget {
  final List<LocalPaperFile> files;
  final bool insurance;
  final Future<Uint8List?> Function() read;
  final String readId;
  final PaperPdfRenderer? renderer;
  final VoidCallback onTap;
  const _PdfCard({
    required this.files,
    required this.insurance,
    required this.read,
    required this.readId,
    required this.renderer,
    required this.onTap,
  });

  @override
  State<_PdfCard> createState() => _PdfCardState();
}

class _PdfCardState extends State<_PdfCard> {
  Future<Uint8List?>? _bytes;

  Widget _card(Widget thumb, int? pageCount) {
    final title = paperPdfTitle(insurance: widget.insurance);
    final line = paperPdfLine(widget.files, pageCount: pageCount);
    return Semantics(
      key: V3PaperPage.pdfCardKey,
      button: true,
      label: '$title, $line. Tap to open',
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          decoration: CoveShape.decoration(V3Radius.card, color: V3Colors.paper, smoothing: V3Radius.smoothing),
          padding: const EdgeInsets.all(V3Space.cardPadding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: V3Size.illustrationSmall,
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: CoveShape.clip(
                    V3Radius.iconPlate,
                    smoothing: V3Radius.smoothing,
                    ColoredBox(color: V3Colors.mist, child: V3HiddenWhenAway(child: thumb)),
                  ),
                ),
              ),
              const SizedBox(width: V3Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: V3Text.cardTitle.copyWith(color: V3Colors.ink)),
                    const SizedBox(height: V3Space.xs),
                    V3InlineMonoText(
                      text: line,
                      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                      monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
                    ),
                    const SizedBox(height: V3Space.xs),
                    Text('Tap to open', style: V3Text.small.copyWith(color: V3Colors.graphite)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final icon = Center(
      child: V3Icons.of(V3IconKey.doc, size: V3Size.avatar, color: V3Colors.mid, excludeFromSemantics: true),
    );
    final renderer = widget.renderer;
    if (renderer == null) return _card(icon, null);
    final bytes = _bytes ??= widget.read();
    return FutureBuilder<Uint8List?>(
      future: bytes,
      builder: (context, snap) {
        // Still decrypting: the calm loader in the thumbnail's box (V3.11f).
        if (snap.connectionState != ConnectionState.done) return _card(const V3PhotoLoading(), null);
        final b = snap.data;
        if (b == null) return _card(icon, null);
        return renderer.firstPage(
          b,
          widget.readId,
          (page, count) => _card(page == null ? icon : KeyedSubtree(key: V3PaperPage.pdfPreviewKey, child: page), count),
        );
      },
    );
  }
}

/// One earlier version in History.
// NO-FRAME: History has no frame (Phase 8 decisions); "Added <date>" and
// "Until <date> · N pages".
class _HistoryRow extends ConsumerWidget {
  final LocalPaperVersion version;
  final bool last;
  final VoidCallback? onTap;
  const _HistoryRow({required this.version, required this.last, this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(v3PaperVersionFilesProvider(version.id)).value ?? const <LocalPaperFile>[];
    final ends = parsePaperDate(version.endsOn);
    final title = 'Added ${paperFullDate(version.addedAt.toLocal())}';
    final parts = <String>[
      if (ends != null) 'Until ${paperFullDate(ends)}',
      if (files.isNotEmpty) '${files.length} ${files.length == 1 ? 'page' : 'pages'}',
    ];
    final line = parts.join(' · ');
    return V3Row(
      key: V3PaperPage.historyRowKey(version.id),
      title: title,
      titleWidget: V3InlineMonoText(
        text: title,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
        monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.ink),
      ),
      subLine: line.isEmpty ? null : line,
      subLineWidget: line.isEmpty
          ? null
          : V3InlineMonoText(
              text: line,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
            ),
      trailing: onTap == null
          ? null
          : V3Icons.of(V3IconKey.chevronRight, size: V3Size.addHeaderChevron, color: V3Colors.midMark, excludeFromSemantics: true),
      showSeparator: !last,
      semanticLabel: line.isEmpty ? title : '$title, $line',
      excludeSemanticsWhenLabeled: true,
      onTap: onTap,
    );
  }
}

/// How a PDF page set is drawn: `pdfrx` renders from the bytes in memory
/// (pdfium's FPDF_LoadMemDocument), so nothing decrypted touches the disk.
/// Tests override it.
final v3PaperPdfViewBuilderProvider = Provider<Widget Function(Uint8List bytes, String id)>(
  (ref) => (bytes, id) => PdfViewer.data(bytes, sourceName: 'paper-$id'),
);

/// The pages of one version, decrypted into memory, one per screen
/// (`V3.8h` item 3: "Tap to open").
// NO-FRAME: the viewer has no frame; "Page 1 of 3".
class V3PaperViewerPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_paper_viewer');
  static const ValueKey<String> counterKey = ValueKey('v3_paper_viewer_counter');
  static ValueKey<String> imageKey(int i) => ValueKey('v3_paper_viewer_image_$i');
  static ValueKey<String> pdfKey(int i) => ValueKey('v3_paper_viewer_pdf_$i');

  final String versionId;
  final String homeId;
  const V3PaperViewerPage({super.key, required this.versionId, required this.homeId});

  @override
  ConsumerState<V3PaperViewerPage> createState() => _V3PaperViewerPageState();
}

class _V3PaperViewerPageState extends ConsumerState<V3PaperViewerPage> {
  final Map<String, Future<Uint8List>> _reads = {};
  int _index = 0;

  Future<Uint8List> _read(LocalPaperFile f) =>
      _reads[f.id] ??= ref.read(v3PaperFileStoreProvider).read(f, homeId: widget.homeId);

  @override
  Widget build(BuildContext context) {
    // V3.11f: no screenshots while a paper is open.
    return V3SecureScope(child: _build(context));
  }

  Widget _build(BuildContext context) {
    return V3DocumentsLockGate(
      hasBottomNav: false,
      builder: (context) {
        final files = ref.watch(v3PaperVersionFilesProvider(widget.versionId)).value ?? const <LocalPaperFile>[];
        final n = math.max(files.length, 1);
        final pdfView = ref.watch(v3PaperPdfViewBuilderProvider);
        return Scaffold(
          key: V3PaperViewerPage.pageKey,
          backgroundColor: V3Colors.bg,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin, vertical: V3Space.sm),
                  child: V3DocumentsTopBar(
                    trailing: V3InlineMonoText(
                      key: V3PaperViewerPage.counterKey,
                      text: 'Page ${_index + 1} of $n',
                      proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                      monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    itemCount: files.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => FutureBuilder<Uint8List>(
                      future: _read(files[i]),
                      builder: (context, snap) {
                        if (snap.hasError) {
                          return Center(
                            child: Text(
                              kPaperFileDidNotComeBack,
                              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                            ),
                          );
                        }
                        final bytes = snap.data;
                        // Still decrypting: the calm loader (V3.11f).
                        if (bytes == null) return const V3PhotoLoading();
                        if (files[i].mime == PaperFileLimits.pdf) {
                          return KeyedSubtree(key: V3PaperViewerPage.pdfKey(i), child: pdfView(bytes, files[i].id));
                        }
                        return InteractiveViewer(
                          key: V3PaperViewerPage.imageKey(i),
                          maxScale: 5,
                          child: Center(
                            // Decoded at the screen's size (twice, for zoom), not
                            // the file's full size (V3.10f item 3).
                            child: V3PhotoReveal(
                              image: v3PhotoProvider(
                                bytes,
                                v3PhotoDecodeBox(MediaQuery.sizeOf(context), MediaQuery.devicePixelRatioOf(context), zoom: 2),
                              ),
                              fit: BoxFit.contain,
                              semanticLabel: 'Page ${i + 1}',
                              excludeFromSemantics: false,
                              failedChild: Center(
                                child: Text(
                                  kV3PhotoCannotOpen,
                                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
