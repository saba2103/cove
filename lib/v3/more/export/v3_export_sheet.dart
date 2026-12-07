import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/profile/partner_profile_controller.dart';
import '../../../features/profile/user_profile_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../documents/documents_providers.dart';
import '../../documents/paper_lock.dart';
import '../../home/home_headline.dart' show homeClockNowProvider, HomeNowWidgetRef;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart'
    show V3TimeSheetActions, V3TimeSwitch;
import '../../widgets/v3_widgets.dart';
import 'cove_export.dart';

/// Hands the zip to the system save sheet, where the person picks the place.
/// True when it was saved. Tests replace it.
typedef ExportSaver = Future<bool> Function(String fileName, Uint8List bytes);

Future<bool> saveWithSystemSheet(String fileName, Uint8List bytes) async {
  final path = await FilePicker.platform.saveFile(
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: const ['zip'],
    bytes: bytes,
  );
  return path != null;
}

final v3ExportSaverProvider = Provider<ExportSaver>(
  (ref) => saveWithSystemSheet,
);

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

/// The five states of the sheet past the form (`V3.8j` item 4).
enum ExportStage { form, working, ready, failed, cancelled }

/// Lines for Export. NO-FRAME: every line here is new; flagged in the report.
abstract final class ExportCopy {
  static const title = 'Export';
  static const goesIn = 'WHAT GOES IN';
  static const goesInLine =
      'Spends, bills and EMIs, income, savings, to-dos, plans, and a list of papers.';
  static const neverIn = 'NEVER IN IT';
  static const neverInLine = 'Mood.';
  static const dates = 'DATES';
  static const thisMonth = 'This month';
  static const thisYear = 'This year';
  static const everything = 'Everything';
  static const files = 'Include the paper files';
  static const filesWarning =
      'The file is then not encrypted. Anyone who has it can open your papers.';
  static const plainLine =
      'Plain CSV files in a .zip. Cove sends it nowhere; you pick where it goes.';
  static const nothing = 'Nothing to export for these dates.';
  static const make = 'Make the file';
  static const working = 'Making the file';
  static const stop = 'Stop';
  static const ready = 'The file is ready.';
  static const save = 'Save the file';
  static const saved = 'Saved';
  static const failed = 'Could not make the file. Nothing was saved.';
  static const tryAgain = 'Try again';
  static const cancelled = 'Stopped. Nothing was saved.';
  static const close = 'Close';
}

/// Export (Profile and settings › Your data › Export), a pop-up (V3.14a;
/// frames `692:47382`, `692:47418`, `692:47434`, `692:47448`; words stay
/// NO-FRAME as listed on [ExportCopy]): what goes in, what never does,
/// the dates, the paper files switch behind the phone's lock, and the five
/// states (nothing to export, working, ready, failed, cancelled).
class V3ExportSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_export');
  static const ValueKey<String> filesKey = ValueKey('v3_export_files');
  static const ValueKey<String> makeKey = ValueKey('v3_export_make');
  static const ValueKey<String> stopKey = ValueKey('v3_export_stop');
  static const ValueKey<String> saveKey = ValueKey('v3_export_save');
  static const ValueKey<String> progressKey = ValueKey('v3_export_progress');
  static ValueKey<String> rangeKey(ExportRange r) =>
      ValueKey('v3_export_range_${r.name}');

  /// The toast host of the page that opened the sheet (the sheet's route
  /// may sit above it).
  final V3ToastHostState? toasts;

  const V3ExportSheet({super.key, this.toasts});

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
  bool _files = false;
  ExportStage _stage = ExportStage.form;
  int? _rows;
  int _done = 0;
  int _total = 1;
  bool _cancel = false;
  Uint8List? _zip;
  late final PaperLockController _lock;

  /// True when this sheet opened the phone's lock (for the paper files).
  bool _unlockedHere = false;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(paperLockProvider.notifier);
    unawaited(_count());
  }

  @override
  void dispose() {
    // Closing (the dim, back) stops a file being made.
    _cancel = true;
    // V3.8l item 6: an unlock made here for the paper files ends with the
    // sheet, so Documents asks again (as leaving Documents does).
    if (_unlockedHere) {
      try {
        _lock.lock();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<void> _count() async {
    final builder = ref.read(v3ExportBuilderProvider);
    final range = _range;
    int rows;
    try {
      rows = builder == null ? 0 : await builder.rowCount(range);
    } catch (_) {
      rows = 0;
    }
    if (mounted && range == _range) setState(() => _rows = rows);
  }

  void _pickRange(ExportRange r) {
    if (r == _range) return;
    setState(() {
      _range = r;
      _rows = null;
    });
    unawaited(_count());
  }

  Future<void> _toggleFiles() async {
    if (_files) {
      setState(() => _files = false);
      return;
    }
    final wasUnlocked = ref.read(paperLockProvider) == PaperLockState.unlocked;
    final ok = await _lock.unlock();
    if (ok && !wasUnlocked) _unlockedHere = true;
    if (mounted && ok) setState(() => _files = true);
  }

  Future<void> _make() async {
    final builder = ref.read(v3ExportBuilderProvider);
    if (builder == null) return;
    final withFiles =
        _files && ref.read(paperLockProvider) == PaperLockState.unlocked;
    setState(() {
      _stage = ExportStage.working;
      _cancel = false;
      _done = 0;
      _total = 1;
      _zip = null;
    });
    try {
      final zip = await builder.build(
        _range,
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
        _zip = zip;
        _stage = _cancel ? ExportStage.cancelled : ExportStage.ready;
      });
    } on ExportCancelledException {
      if (mounted) setState(() => _stage = ExportStage.cancelled);
    } catch (_) {
      if (mounted) setState(() => _stage = ExportStage.failed);
    }
  }

  Future<void> _save() async {
    final zip = _zip;
    if (zip == null) return;
    final now = ref.homeNow();
    bool saved;
    try {
      saved = await ref.read(v3ExportSaverProvider)(exportFileName(now), zip);
    } catch (_) {
      saved = false;
    }
    if (!mounted || !saved) return;
    final toasts = widget.toasts ?? V3ToastHost.maybeOf(context);
    Navigator.of(context).pop();
    toasts?.show(CoveToastEntry(message: ExportCopy.saved));
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(paperLockProvider);
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final body = V3Text.secondary.copyWith(color: V3Colors.ink);
    final quiet = V3Text.small.copyWith(color: V3Colors.graphite);
    final busy = _stage == ExportStage.working;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: V3Space.lg, bottom: V3Space.sm),
      child: Semantics(header: true, child: Text(text, style: caps)),
    );

    final rangeLabels = {
      ExportRange.thisMonth: ExportCopy.thisMonth,
      ExportRange.thisYear: ExportCopy.thisYear,
      ExportRange.everything: ExportCopy.everything,
    };

    final showFiles = lock != PaperLockState.web;
    final filesOn = _files && lock == PaperLockState.unlocked;

    return V3Popup(
      key: V3ExportSheet.sheetKey,
      semanticLabel: ExportCopy.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              ExportCopy.title,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          label(ExportCopy.goesIn),
          Text(ExportCopy.goesInLine, style: body),
          label(ExportCopy.neverIn),
          Text(ExportCopy.neverInLine, style: body),
          label(ExportCopy.dates),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [
              for (final e in rangeLabels.entries)
                V3Chip(
                  key: V3ExportSheet.rangeKey(e.key),
                  label: e.value,
                  selected: _range == e.key,
                  onSelected: busy ? null : (_) => _pickRange(e.key),
                ),
            ],
          ),
          if (showFiles) ...[
            const SizedBox(height: V3Space.md),
            V3Row(
              key: V3ExportSheet.filesKey,
              title: ExportCopy.files,
              subLine: lock == PaperLockState.noScreenLock
                  ? PaperLockCopy.noScreenLock
                  : PaperLockCopy.reason,
              trailing: V3TimeSwitch(on: filesOn),
              showSeparator: false,
              semanticLabel: '${ExportCopy.files}, ${filesOn ? 'on' : 'off'}',
              excludeSemanticsWhenLabeled: true,
              onTap: busy || lock == PaperLockState.noScreenLock
                  ? null
                  : () => unawaited(_toggleFiles()),
            ),
            if (filesOn)
              Text(
                ExportCopy.filesWarning,
                style: quiet.copyWith(color: V3Colors.burnt),
              ),
          ],
          const SizedBox(height: V3Space.md),
          Text(ExportCopy.plainLine, style: quiet),
          const SizedBox(height: V3Space.pageMargin),
          ..._stagePart(body),
        ],
      ),
    );
  }

  List<Widget> _stagePart(TextStyle body) {
    final mono = V3Text.monoSmall.copyWith(color: V3Colors.ink);
    switch (_stage) {
      case ExportStage.working:
        return [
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
      case ExportStage.ready:
        final kb = ((_zip?.length ?? 0) / 1024).ceil();
        return [
          Text.rich(
            TextSpan(
              style: body,
              children: [
                const TextSpan(text: '${ExportCopy.ready} '),
                TextSpan(text: '$kb', style: mono),
                const TextSpan(text: ' KB.'),
              ],
            ),
          ),
          const SizedBox(height: V3Space.md),
          V3Button.primary(
            key: V3ExportSheet.saveKey,
            label: ExportCopy.save,
            size: V3ButtonSize.compact,
            expand: true,
            onPressed: () => unawaited(_save()),
          ),
        ];
      case ExportStage.failed:
      case ExportStage.cancelled:
        return [
          Text(
            _stage == ExportStage.failed
                ? ExportCopy.failed
                : ExportCopy.cancelled,
            style: body,
          ),
          const SizedBox(height: V3Space.md),
          _makeButton(
            _stage == ExportStage.failed
                ? ExportCopy.tryAgain
                : ExportCopy.make,
          ),
        ];
      case ExportStage.form:
        final nothing = _rows == 0;
        return [
          if (nothing) ...[
            Text(ExportCopy.nothing, style: body),
            const SizedBox(height: V3Space.md),
          ],
          V3TimeSheetActions(
            first: _makeButton(ExportCopy.make, enabled: (_rows ?? 0) > 0),
          ),
        ];
    }
  }

  Widget _makeButton(String text, {bool enabled = true}) => V3Button.primary(
    key: V3ExportSheet.makeKey,
    label: text,
    size: V3ButtonSize.compact,
    expand: true,
    onPressed: enabled ? () => unawaited(_make()) : null,
  );
}
