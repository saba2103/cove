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
import '../home/home_headline.dart' show homeClockNowProvider;
import '../more/files/file_transfer_line.dart';
import '../more/files/file_transfers.dart' show FileTransferDirection;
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


/// Cove v3 **a paper** as the body of its tall item sheet (`V3.14f`,
/// changes 27 and 44; Figma `692:44282` Car insurance, `692:46763` the file
/// on Ancy's phone, `692:46904` earlier versions). Was `V3PaperPage`.
///
/// Read only: the name and its line, the file card ("Policy PDF · 3 pages",
/// "Tap to open") on the phone that added it, or "The file is on Saba's
/// phone." on the other; the date block when the date is within 90 days or
/// past; Details with no chevrons ("Not added" when empty); History; "Add
/// the new policy". The pencil of `V3PaperItem` opens Edit paper, where
/// "Delete this paper" now lives (34).
class V3PaperView extends ConsumerStatefulWidget {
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
  static const ValueKey<String> historyKey = ValueKey('v3_paper_history');
  static ValueKey<String> detailKey(String name) => ValueKey('v3_paper_detail_$name');
  static ValueKey<String> historyRowKey(String versionId) => ValueKey('v3_paper_history_$versionId');

  final String paperId;

  const V3PaperView({super.key, required this.paperId});

  @override
  ConsumerState<V3PaperView> createState() => _V3PaperViewState();
}

class _V3PaperViewState extends ConsumerState<V3PaperView> {
  /// Decrypted files, in memory only, for this view's life (`V3.10f`):
  /// the preview and the full-screen viewer share them; they go when the
  /// sheet closes.
  final Map<String, Future<Uint8List?>> _reads = {};

  Future<Uint8List?> _readFile(LocalPaperFile f, String homeId) => _reads[f.id] ??= ref
      .read(v3PaperFileStoreProvider)
      .read(f, homeId: homeId)
      .then<Uint8List?>((b) => b, onError: (Object _) => null);

  void _forget(LocalPaperFile f) => _reads.remove(f.id);

  @override
  void dispose() {
    _reads.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // V3.11f: no screenshots while a paper is open.
    return V3SecureScope(
      child: V3DocumentsLockGate(compact: true, builder: _buildView),
    );
  }

  void _openViewer(String versionId, String homeId) => unawaited(
        Navigator.of(context).push<void>(
          CupertinoPageRoute<void>(
            builder: (_) => V3PaperViewerPage(versionId: versionId, homeId: homeId),
          ),
        ),
      );

  Widget _buildView(BuildContext context) {
    final p = ref.watch(v3PaperByIdProvider(widget.paperId)).value;
    final folders = ref.watch(v3DocFoldersProvider).value ?? const <LocalDocFolder>[];
    final versions = ref.watch(v3PaperVersionsProvider(widget.paperId)).value ?? const <LocalPaperVersion>[];
    final viewer = ref.watch(v3PaperViewerIdProvider);
    final partnerName = ref.watch(v3PaperPartnerNameProvider);
    final today = ref.watch(homeClockNowProvider);
    if (p == null) return const SizedBox(key: V3PaperView.pageKey, height: V3Size.rowHeight);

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
          // Wraps between words, never inside one (V3.8l).
          Semantics(header: true, child: V3PageTitleText(p.name, style: V3Text.pageTitle.copyWith(color: V3Colors.ink))),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3PaperView.subtitleKey,
            text: paperSubtitle(folderName: folderName, paper: p, viewerId: viewer, partnerName: partnerName),
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ],
      ),
    );

    Widget? fileBlock;
    // V3.18f: the other person's paper shows its files like any other once
    // they have arrived; until then, the line says where they are.
    // V3.18i: a file's trip shows as one small grey line, never on web.
    final transfers = ref.watch(v3FileTransfersForParentProvider(p.id)).value ?? const [];
    final fileIds = {for (final f in files) f.id};
    if (!mine && files.isEmpty) {
      final coming = fileTransferLineFor(transfers.where((r) => r.direction == FileTransferDirection.down));
      fileBlock = Row(
        key: V3PaperView.fileElsewhereKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3Icons.of(V3IconKey.doc, size: V3Size.addHeaderChevron, color: V3Colors.graphite, excludeFromSemantics: true),
          const SizedBox(width: V3Space.sm),
          Expanded(
            child: coming == null
                ? Text(
                    paperFileElsewhereLine(partnerName),
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  )
                : V3FileTransferLineView(line: coming),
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
      fileBlock = KeyedSubtree(key: V3PaperView.fileCardKey, child: fileBlock);
      // Yours: the current version's files going up. Theirs: the rest of
      // the files still coming.
      fileBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fileBlock,
          mine
              ? V3FileTransferLineFor(parentId: p.id, fileIds: fileIds, direction: FileTransferDirection.up)
              : V3FileTransferLineFor(parentId: p.id, excludeFileIds: fileIds, direction: FileTransferDirection.down),
        ],
      );
    }

    Widget? dateBlock;
    if (ends != null && days != null && paperIsComingUp(days)) {
      final urgent = paperIsUrgent(days);
      final line = paperDateLine(p, days);
      dateBlock = Semantics(
        key: V3PaperView.dateBlockKey,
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
                  key: V3PaperView.daysKey,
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
    final rows = <(String, String, String?)>[
      ('insurer', 'Insurer', details[PaperDetailKeys.insurer] as String?),
      ('policy', 'Policy number', policy == null ? null : PaperLastFour.label(policy)),
      ('covers', 'Covers', details[PaperDetailKeys.covers] as String?),
      ('date', p.kind == 'renews' ? 'Renews on' : 'Ends on', ends == null ? null : paperFullDate(ends)),
      ('remind', 'Remind me', paperRemindLabel(paperRemindDays(p))),
      ('who', 'Who sees it', paperSeesWords(p)),
      ('folder', 'Folder', folderName),
    ];

    // Read only (27): no chevrons, and an empty field reads "Not added".
    final detailRows = [
      for (final (key, label, value) in rows)
        V3Row(
          key: V3PaperView.detailKey(key),
          title: label,
          titleWidget: Text(label, style: V3Text.secondary.copyWith(color: V3Colors.ink)),
          trailing: V3PaperValue(value: value, showChevron: false, emptyLabel: kPaperNotAdded),
          semanticLabel: '$label, ${value == null || value.isEmpty ? kPaperNotAdded : value}',
          excludeSemanticsWhenLabeled: true,
        ),
    ];

    final history = earlier.isEmpty
        ? null
        : Column(
            key: V3PaperView.historyKey,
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

    return Column(
      key: V3PaperView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        const SizedBox(height: V3Space.lg),
        if (fileBlock != null) sorted(2, fileBlock),
        if (dateBlock != null) ...[const SizedBox(height: V3Space.lg), sorted(3, dateBlock)],
        const SizedBox(height: V3Space.lg),
        sorted(
          4,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const V3Section(label: 'Details'),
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
              key: V3PaperView.renewKey,
              label: 'Add the new policy',
              expand: true,
              onPressed: () => unawaited(V3AddPaperSheet.show(context, renewPaperId: p.id)),
            ),
          ),
        const SizedBox(height: V3Space.pageMargin),
      ],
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
                key: V3PaperView.previewPageKey(i),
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
      key: V3PaperView.photoPreviewKey,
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
                  key: V3PaperView.pageCounterKey,
                  text: 'Page ${_index + 1} of $n',
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
                  ),
                ),
              ),
              ExcludeSemantics(
                child: Row(
                  key: V3PaperView.dotsKey,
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
        key: V3PaperView.cannotOpenKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(V3Space.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(kV3PhotoCannotOpen, textAlign: TextAlign.center, style: V3Text.secondary.copyWith(color: V3Colors.graphite)),
              const SizedBox(height: V3Space.sm),
              V3Button.secondary(key: V3PaperView.retryKey, label: 'Try again', onPressed: _retry),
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
              child: V3PhotoReveal(key: _reveal, image: null, loadingKey: V3PaperView.loadingKey),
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
                    loadingKey: V3PaperView.loadingKey,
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
      key: V3PaperView.pdfCardKey,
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
          (page, count) => _card(page == null ? icon : KeyedSubtree(key: V3PaperView.pdfPreviewKey, child: page), count),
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
      key: V3PaperView.historyRowKey(version.id),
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
