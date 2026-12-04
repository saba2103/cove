import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart' show PdfViewer;

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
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

  @override
  void dispose() {
    _scroll.dispose();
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
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: widget.hasBottomNav, child: page);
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
    final today = ref.read(homeClockNowProvider);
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
      body: paperDeleteBody(pages: pages, earlier: earlier, shared: p.visibility == 'both'),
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
      fileBlock = _FileCard(
        label: paperFileLabel(files, insurance: (folder?.id ?? '').endsWith(':insurance')),
        onTap: () => _openViewer(current.id, p.homeId),
      );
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
          V3Button.quiet(
            key: V3PaperPage.deleteKey,
            label: 'Delete this paper',
            foregroundColor: V3Colors.burnt,
            expand: true,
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

/// The dashed file card (486:33719).
class _FileCard extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _FileCard({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        key: V3PaperPage.fileCardKey,
        button: true,
        label: '$label. Tap to open',
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: CustomPaint(
            foregroundPainter: const _DashedCardPainter(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.illustrationMedium),
              child: Padding(
                padding: const EdgeInsets.all(V3Space.md),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Decorative (the label names the file): the frame's 28 mid icon.
                    V3Icons.of(V3IconKey.doc, size: V3Size.avatar, color: V3Colors.mid, excludeFromSemantics: true),
                    const SizedBox(height: V3Space.gridGap),
                    V3InlineMonoText(
                      text: label,
                      textAlign: TextAlign.center,
                      proseStyle: V3Text.pill.copyWith(color: V3Colors.ink),
                      monoStyle: V3Text.monoRow.copyWith(color: V3Colors.ink),
                    ),
                    const SizedBox(height: V3Space.sm),
                    Text('Tap to open', style: V3Text.small.copyWith(color: V3Colors.graphite)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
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
                        if (bytes == null) return const SizedBox.shrink();
                        if (files[i].mime == PaperFileLimits.pdf) {
                          return KeyedSubtree(key: V3PaperViewerPage.pdfKey(i), child: pdfView(bytes, files[i].id));
                        }
                        return InteractiveViewer(
                          key: V3PaperViewerPage.imageKey(i),
                          maxScale: 5,
                          child: Center(
                            child: Image.memory(
                              bytes,
                              semanticLabel: 'Page ${i + 1}',
                              gaplessPlayback: true,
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

/// A dashed rounded rectangle in mid grey (the file card, 486:33719).
class _DashedCardPainter extends CustomPainter {
  const _DashedCardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const w = V3Size.hairline;
    final rect = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final path = smoothCornerPath(rect, radius: V3Radius.card, smoothing: V3Radius.smoothing);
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
  bool shouldRepaint(covariant _DashedCardPainter oldDelegate) => false;
}
