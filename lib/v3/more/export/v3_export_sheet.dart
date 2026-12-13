import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/profile/partner_profile_controller.dart';
import '../../../features/profile/user_profile_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../documents/documents_providers.dart';
import '../../documents/paper_share.dart';
import '../../documents/paper_lock.dart';
import '../../home/home_headline.dart' show homeClockNowProvider, HomeNowWidgetRef;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart' show V3TimeSheetActions;
import '../../widgets/v3_widgets.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../pickers/v3_choice_pickers.dart' show V3PickerTallRow;
import 'cove_export.dart';

/// The builder for the active home (tests override the packer through it).
final v3ExportBuilderProvider = Provider<CoveExportBuilder?>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return null;
  final viewer = ref.watch(v3PaperViewerIdProvider);
  final me = ref.watch(userProfileProvider).displayName.trim();
  final partner = ref.watch(partnerProfileProvider);
  return CoveExportBuilder(
    db: ref.watch(appDatabaseProvider),
    homeId: homeId,
    viewerId: viewer,
    now: ref.watch(homeClockNowProvider),
    files: ref.watch(paperLockIsWebProvider)
        ? null
        : ref.watch(v3PaperFileStoreProvider),
    names: {
      if (me.isNotEmpty) viewer: me,
      if ((partner.userId ?? '').isNotEmpty &&
          partner.displayName.trim().isNotEmpty)
        partner.userId!: partner.displayName.trim(),
    },
  );
});

/// The states of the sheet (`V3.8j`; frames `692:47382`, `692:47418`,
/// `692:47434`, `692:47448`).
enum ExportStage { form, working, ready, failed, empty, cancelled }

/// Lines for Export, from the frames unless marked.
abstract final class ExportCopy {
  static const title = 'Export';
  static const label = 'EXPORT';
  static const goesIn = 'What goes in?';
  static const spends = 'Spends';
  static const bills = 'Bills';
  static const savings = 'Savings';
  static const plans = 'Plans';
  static const papers = 'Documents';
  static const dates = 'Dates';
  static const as = 'AS';
  static const csv = 'CSV';
  // The prototype's second chip (`wave9.js`); the frame shows CSV only.
  static const pdf = 'PDF';
  static const papersLine = 'Documents export as a ZIP with their files.';
  static const export = 'Export';
  static const ready = 'Your file is ready';
  static const file = 'File';
  static const share = 'Share';
  static const done = 'Done';
  static const failed = 'Couldn’t make the file';
  static const failedLine =
      'Something went wrong on our side. Nothing was shared.';
  static const tryAgain = 'Try again';
  static const close = 'Close';
  static const empty = 'Nothing in these dates';
  static const emptyLine = 'Pick wider dates, or other things to put in.';
  static const changeDates = 'Change dates';

  // NO-FRAME: kept from V3.8j.
  static const filesWarning =
      'The file is then not encrypted. Anyone who has it can open your documents.';
  static const working = 'Making the file';
  static const stop = 'Stop';
  static const cancelled = 'Stopped. Nothing was saved.';
  static const thisMonth = 'This month';
  static const thisYear = 'This year';
  static const everything = 'Everything';

  static String kind(ExportKind k) => switch (k) {
    ExportKind.spends => spends,
    ExportKind.bills => bills,
    ExportKind.savings => savings,
    ExportKind.plans => plans,
    ExportKind.papers => papers,
  };
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The Dates row: "1 Dec 2026 to today", "1 Jan 2026 to today", "Everything".
String exportRangeLine(ExportRange r, DateTime now) => switch (r) {
  ExportRange.thisMonth => '1 ${_months[now.month - 1]} ${now.year} to today',
  ExportRange.thisYear => '1 Jan ${now.year} to today',
  ExportRange.everything => ExportCopy.everything,
};

/// "cove-oct-2026.csv · 48 KB".
String exportFileLine(ExportFile f) =>
    '${f.name} · ${(f.bytes.length / 1024).ceil()} KB';

/// Export (Profile › Your data › Export), a pop-up (V3.14a): what goes in,
/// the dates, CSV, Export, then ready (Share), failed (Try again) or empty
/// (Change dates). The file goes to the share sheet as a temporary copy in
/// the app's own cache, deleted when the share sheet closes; nothing about
/// it is logged.
class V3ExportSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_export');
  static const ValueKey<String> datesKey = ValueKey('v3_export_dates');
  static const ValueKey<String> csvKey = ValueKey('v3_export_csv');
  static const ValueKey<String> pdfKey = ValueKey('v3_export_pdf');
  static const ValueKey<String> makeKey = ValueKey('v3_export_make');
  static const ValueKey<String> stopKey = ValueKey('v3_export_stop');
  static const ValueKey<String> shareKey = ValueKey('v3_export_share');
  static const ValueKey<String> closeKey = ValueKey('v3_export_close');
  static const ValueKey<String> fileKey = ValueKey('v3_export_file');
  static const ValueKey<String> progressKey = ValueKey('v3_export_progress');
  static ValueKey<String> kindKey(ExportKind k) =>
      ValueKey('v3_export_kind_${k.name}');
  static ValueKey<String> rangeKey(ExportRange r) =>
      ValueKey('v3_export_range_${r.name}');

  /// Papers: picking it opens the phone's lock for the files.
  static final ValueKey<String> filesKey = kindKey(ExportKind.papers);

  /// The toast host of the page that opened the sheet.
  final V3ToastHostState? toasts;

  /// Opens in this state (goldens).
  final ExportStage? initialStage;
  final ExportFile? initialFile;
  final ExportFormat initialFormat;

  const V3ExportSheet({
    super.key,
    this.toasts,
    this.initialStage,
    this.initialFile,
    this.initialFormat = ExportFormat.csv,
  });

  static Future<void> show(BuildContext context) {
    final toasts = V3ToastHost.maybeOf(context);
    return V3Popup.show<void>(
      context: context,
      barrierLabel: ExportCopy.close,
      builder: (_) => V3ExportSheet(toasts: toasts),
    );
  }

  @override
  ConsumerState<V3ExportSheet> createState() => _V3ExportSheetState();
}

class _V3ExportSheetState extends ConsumerState<V3ExportSheet> {
  ExportRange _range = ExportRange.thisMonth;
  late ExportFormat _format = widget.initialFormat;
  final Set<ExportKind> _kinds = {
    ExportKind.spends,
    ExportKind.bills,
    ExportKind.savings,
  };
  late ExportStage _stage = widget.initialStage ?? ExportStage.form;
  int _done = 0;
  int _total = 1;
  bool _cancel = false;
  late ExportFile? _file = widget.initialFile;
  late final PaperLockController _lock;

  /// True when this sheet opened the phone's lock (for the paper files).
  bool _unlockedHere = false;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(paperLockProvider.notifier);
  }

  @override
  void dispose() {
    // Closing (the dim, back) stops a file being made.
    _cancel = true;
    _file = null;
    // V3.8l item 6: an unlock made here for the paper files ends with the
    // sheet, so Documents asks again (as leaving Documents does).
    if (_unlockedHere) {
      try {
        _lock.lock();
      } catch (_) {}
    }
    super.dispose();
  }

  bool get _filesOn =>
      _format == ExportFormat.csv &&
      _kinds.contains(ExportKind.papers) &&
      ref.read(paperLockProvider) == PaperLockState.unlocked;

  Future<void> _toggle(ExportKind k) async {
    if (_kinds.contains(k)) {
      setState(() => _kinds.remove(k));
      return;
    }
    if (k == ExportKind.papers && _format == ExportFormat.csv) {
      final lock = ref.read(paperLockProvider);
      // Papers' files need the phone's lock; where there is none (web, or no
      // screen lock) only the list of papers goes in.
      if (lock == PaperLockState.locked) {
        final ok = await _lock.unlock();
        if (!ok) return;
        _unlockedHere = true;
      }
    }
    if (mounted) setState(() => _kinds.add(k));
  }

  /// Back to CSV with Documents in: their files need the lock, as when
  /// Documents is picked (a PDF never asks; it lists them only).
  Future<void> _toCsv() async {
    if (_format == ExportFormat.csv) return;
    setState(() => _format = ExportFormat.csv);
    if (_kinds.contains(ExportKind.papers) &&
        ref.read(paperLockProvider) == PaperLockState.locked) {
      final ok = await _lock.unlock();
      if (!mounted) return;
      // As picking it: a failed lock keeps Documents out.
      setState(() {
        if (ok) {
          _unlockedHere = true;
        } else {
          _kinds.remove(ExportKind.papers);
        }
      });
    }
  }

  Future<void> _pickRange() async {
    final now = ref.homeNow();
    final r = await V3Picker.show<ExportRange>(
      context,
      builder: (c) => V3Picker(
        // NO-FRAME: the frame shows only the Dates row.
        label: ExportCopy.dates,
        chooser: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in ExportRange.values)
              V3PickerTallRow(
                key: V3ExportSheet.rangeKey(e),
                name: switch (e) {
                  ExportRange.thisMonth => ExportCopy.thisMonth,
                  ExportRange.thisYear => ExportCopy.thisYear,
                  ExportRange.everything => ExportCopy.everything,
                },
                right: e == ExportRange.everything
                    ? null
                    : exportRangeLine(e, now),
                semantics: exportRangeLine(e, now),
                picked: e == _range,
                first: e == ExportRange.values.first,
                onTap: () => Navigator.of(c).pop(V3Picked<ExportRange>(e)),
              ),
          ],
        ),
      ),
    );
    if (r != null && mounted) setState(() => _range = r.value);
  }

  Future<void> _make() async {
    final builder = ref.read(v3ExportBuilderProvider);
    if (builder == null || _kinds.isEmpty) return;
    final withFiles = _filesOn;
    setState(() {
      _stage = ExportStage.working;
      _cancel = false;
      _done = 0;
      _total = 1;
      _file = null;
    });
    try {
      final file = await builder.make(
        _range,
        Set.of(_kinds),
        format: _format,
        includePaperFiles: withFiles,
        isCancelled: () => _cancel,
        onProgress: (d, t) {
          if (!mounted) return;
          setState(() {
            _done = d;
            _total = t;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _file = file;
        _stage = _cancel
            ? ExportStage.cancelled
            : (file == null ? ExportStage.empty : ExportStage.ready);
      });
    } on ExportCancelledException {
      if (mounted) setState(() => _stage = ExportStage.cancelled);
    } catch (_) {
      // Nothing about the file or the records reaches a log.
      if (mounted) setState(() => _stage = ExportStage.failed);
    }
  }

  Future<void> _share() async {
    final f = _file;
    if (f == null) return;
    try {
      await ref
          .read(v3PaperShareProvider)
          .share([
            PaperShareFile(f.bytes, name: f.name, mime: f.mime),
          ], title: f.name);
    } catch (_) {
      if (mounted) setState(() => _stage = ExportStage.failed);
    }
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final quiet = V3Text.secondary.copyWith(color: V3Colors.graphite);

    Widget heading(String text, {String? line}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(ExportCopy.label, style: caps),
        const SizedBox(height: V3Space.xs),
        Semantics(
          header: true,
          child: Text(
            text,
            style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        if (line != null) ...[
          const SizedBox(height: V3Space.xs),
          Text(line, style: quiet),
        ],
      ],
    );

    final List<Widget> children = switch (_stage) {
      ExportStage.form => _form(heading, caps, quiet),
      ExportStage.working => _working(heading),
      ExportStage.ready => [
        heading(ExportCopy.ready),
        const SizedBox(height: V3Space.sm),
        V3Row(
          key: V3ExportSheet.fileKey,
          title: ExportCopy.file,
          trailing: V3InlineMonoText(
            text: _file == null ? '' : exportFileLine(_file!),
            textAlign: TextAlign.end,
            proseStyle: quiet,
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          semanticLabel:
              '${ExportCopy.file}, ${_file == null ? '' : exportFileLine(_file!)}',
          excludeSemanticsWhenLabeled: true,
        ),
        const SizedBox(height: V3Space.pageMargin),
        _two(
          ExportCopy.share,
          V3ExportSheet.shareKey,
          () => unawaited(_share()),
          ExportCopy.done,
        ),
      ],
      ExportStage.failed => [
        heading(ExportCopy.failed, line: ExportCopy.failedLine),
        const SizedBox(height: V3Space.pageMargin),
        _two(
          ExportCopy.tryAgain,
          V3ExportSheet.makeKey,
          () => unawaited(_make()),
          ExportCopy.close,
        ),
      ],
      ExportStage.empty => [
        heading(ExportCopy.empty, line: ExportCopy.emptyLine),
        const SizedBox(height: V3Space.pageMargin),
        _two(
          ExportCopy.changeDates,
          V3ExportSheet.datesKey,
          () => setState(() => _stage = ExportStage.form),
          ExportCopy.close,
        ),
      ],
      ExportStage.cancelled => [
        heading(ExportCopy.cancelled),
        const SizedBox(height: V3Space.pageMargin),
        _two(
          ExportCopy.export,
          V3ExportSheet.makeKey,
          () => unawaited(_make()),
          ExportCopy.close,
        ),
      ],
    };

    return V3Popup(
      key: V3ExportSheet.sheetKey,
      semanticLabel: ExportCopy.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }

  Widget _two(String yes, Key yesKey, VoidCallback onYes, String no) =>
      V3TimeSheetActions(
        first: V3Button.primary(
          key: yesKey,
          label: yes,
          size: V3ButtonSize.compact,
          expand: true,
          onPressed: onYes,
        ),
        second: V3Button.secondary(
          key: V3ExportSheet.closeKey,
          label: no,
          size: V3ButtonSize.compact,
          expand: true,
          onPressed: _close,
        ),
      );

  List<Widget> _form(
    Widget Function(String, {String? line}) heading,
    TextStyle caps,
    TextStyle quiet,
  ) {
    final now = ref.watch(homeClockNowProvider);
    final lock = ref.watch(paperLockProvider);
    final csv = _format == ExportFormat.csv;
    final filesOn =
        csv &&
        _kinds.contains(ExportKind.papers) &&
        lock == PaperLockState.unlocked;
    final range = exportRangeLine(_range, now);
    return [
      heading(ExportCopy.goesIn),
      const SizedBox(height: V3Space.md),
      Wrap(
        spacing: V3Space.sm,
        runSpacing: V3Space.sm,
        children: [
          for (final k in ExportKind.values)
            V3Chip(
              key: V3ExportSheet.kindKey(k),
              label: ExportCopy.kind(k),
              selected: _kinds.contains(k),
              onSelected: (_) => unawaited(_toggle(k)),
            ),
        ],
      ),
      const SizedBox(height: V3Space.sm),
      V3Row(
        key: V3ExportSheet.datesKey,
        title: ExportCopy.dates,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: V3InlineMonoText(
                text: range,
                textAlign: TextAlign.end,
                proseStyle: quiet,
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
            V3Icons.of(
              V3IconKey.chevronRight,
              size: V3Size.chevron,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
          ],
        ),
        semanticLabel: '${ExportCopy.dates}, $range',
        excludeSemanticsWhenLabeled: true,
        onTap: () => unawaited(_pickRange()),
      ),
      const SizedBox(height: V3Space.md),
      Text(ExportCopy.as, style: caps),
      const SizedBox(height: V3Space.sm),
      // NO-FRAME: PDF (V3.21h, PROPOSED 9). The frame shows the CSV chip
      // only; the prototype (`wave9.js`) has CSV and PDF side by side.
      Wrap(
        spacing: V3Space.sm,
        runSpacing: V3Space.sm,
        children: [
          V3Chip(
            key: V3ExportSheet.csvKey,
            label: ExportCopy.csv,
            selected: csv,
            onSelected: (_) => unawaited(_toCsv()),
          ),
          V3Chip(
            key: V3ExportSheet.pdfKey,
            label: ExportCopy.pdf,
            selected: !csv,
            onSelected: (_) => setState(() => _format = ExportFormat.pdf),
          ),
        ],
      ),
      // The ZIP line is about CSV; a PDF lists documents, never files.
      if (csv) ...[
        const SizedBox(height: V3Space.sm),
        Text(ExportCopy.papersLine, style: quiet),
      ],
      if (filesOn) ...[
        const SizedBox(height: V3Space.xs),
        Text(
          ExportCopy.filesWarning,
          style: V3Text.small.copyWith(color: V3Colors.burnt),
        ),
      ],
      const SizedBox(height: V3Space.pageMargin),
      V3Button.primary(
        key: V3ExportSheet.makeKey,
        label: ExportCopy.export,
        size: V3ButtonSize.compact,
        expand: true,
        onPressed: _kinds.isEmpty ? null : () => unawaited(_make()),
      ),
    ];
  }

  List<Widget> _working(Widget Function(String, {String? line}) heading) {
    final body = V3Text.secondary.copyWith(color: V3Colors.ink);
    final mono = V3Text.monoSmall.copyWith(color: V3Colors.ink);
    return [
      heading(ExportCopy.goesIn),
      const SizedBox(height: V3Space.md),
      Semantics(
        liveRegion: true,
        label: '${ExportCopy.working}, $_done of $_total',
        excludeSemantics: true,
        child: Text.rich(
          key: V3ExportSheet.progressKey,
          TextSpan(
            style: body,
            children: [
              const TextSpan(text: '${ExportCopy.working} · '),
              TextSpan(text: '$_done', style: mono),
              const TextSpan(text: ' of '),
              TextSpan(text: '$_total', style: mono),
            ],
          ),
        ),
      ),
      const SizedBox(height: V3Space.md),
      V3Button.secondary(
        key: V3ExportSheet.stopKey,
        label: ExportCopy.stop,
        size: V3ButtonSize.compact,
        expand: true,
        onPressed: () => setState(() => _cancel = true),
      ),
    ];
  }
}
