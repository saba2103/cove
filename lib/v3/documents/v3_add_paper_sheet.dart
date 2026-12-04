import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_add_sheet_frame.dart' show V3DiscardConfirmSheet;
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'paper_file_store.dart';
import 'paper_media.dart';
import 'papers_repository.dart';
import 'v3_documents_common.dart';

/// NO-FRAME: shown when this phone has no key for the home yet (`V3.8g`).
const String kPaperNoKeyLine = 'This phone cannot lock papers yet. Try again once it has synced.';

/// Cove v3 **Add a paper** (`V3.8h` item 4, Figma 486:33795).
///
/// "Take a photo" or "Pick a file" (each adds a page; a paper can have
/// several), the name (suggested from the picked file, editable), the folder
/// chips, "Runs out on" (optional), "Who sees it" (Just you by default,
/// decision 5), the lock line and "Save paper". Closing with anything entered
/// asks "Discard this?" (rule 6).
///
/// With [renewPaperId] it is "Add the new policy": the pages and the date
/// become the paper's current version and the old one moves to History.
class V3AddPaperSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_add_paper_sheet');
  static const ValueKey<String> photoKey = ValueKey('v3_add_paper_photo');
  static const ValueKey<String> fileKey = ValueKey('v3_add_paper_file');
  static const ValueKey<String> nameKey = ValueKey('v3_add_paper_name');
  static const ValueKey<String> runsOutKey = ValueKey('v3_add_paper_runs_out');
  static const ValueKey<String> bothKey = ValueKey('v3_add_paper_both');
  static const ValueKey<String> justYouKey = ValueKey('v3_add_paper_just_you');
  static const ValueKey<String> lockLineKey = ValueKey('v3_add_paper_lock_line');
  static const ValueKey<String> saveKey = ValueKey('v3_add_paper_save');
  static ValueKey<String> folderKey(String id) => ValueKey('v3_add_paper_folder_$id');
  static ValueKey<String> pageKey(int i) => ValueKey('v3_add_paper_page_$i');
  static ValueKey<String> removePageKey(int i) => ValueKey('v3_add_paper_remove_$i');

  final String? initialFolderId;
  final String? renewPaperId;
  final V3ToastHostState? toastHost;

  /// Called with the saved paper's id.
  final ValueChanged<String>? onSaved;

  /// Entries to start with (goldens).
  final String initialName;
  final bool initialBoth;
  final List<PaperPick> initialPages;

  const V3AddPaperSheet({
    super.key,
    this.initialFolderId,
    this.renewPaperId,
    this.toastHost,
    this.onSaved,
    this.initialName = '',
    this.initialBoth = false,
    this.initialPages = const [],
  });

  static Future<void> show(
    BuildContext context, {
    String? folderId,
    String? renewPaperId,
    ValueChanged<String>? onSaved,
  }) {
    final host = V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => V3AddPaperSheet(
        initialFolderId: folderId,
        renewPaperId: renewPaperId,
        toastHost: host,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<V3AddPaperSheet> createState() => _V3AddPaperSheetState();
}

class _V3AddPaperSheetState extends ConsumerState<V3AddPaperSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.initialName);
  late final List<PaperPick> _pages = [...widget.initialPages];
  bool _nameTyped = false;
  late bool? _lastWasPhoto = widget.initialPages.lastOrNull?.photo;
  String? _folderId;
  DateTime? _endsOn;
  late bool _both = widget.initialBoth;
  bool _saving = false;
  bool _promptOpen = false;

  bool get _renew => widget.renewPaperId != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  V3ToastHostState? get _host => widget.toastHost ?? V3ToastHost.maybeOf(context);

  void _toast(String message) => _host?.show(CoveToastEntry(message: message));

  bool get _hasInput => _pages.isNotEmpty || _name.text.trim().isNotEmpty || _endsOn != null;

  Future<void> _requestClose() async {
    if (_promptOpen) return;
    if (!_hasInput) return Navigator.of(context).pop();
    _promptOpen = true;
    final discard = await V3DiscardConfirmSheet.show(context);
    _promptOpen = false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _pick({required bool photo}) async {
    final media = ref.read(v3PaperMediaProvider);
    final PaperPick? pick;
    try {
      pick = photo ? await media.takePhoto() : await media.pickFile();
    } catch (_) {
      return;
    }
    if (pick == null || !mounted) return;
    try {
      checkPaperFile(pick.bytes, photo: pick.photo);
    } on PaperFileRefusedException catch (e) {
      _toast(e.message);
      return;
    }
    setState(() {
      _pages.add(pick!);
      _lastWasPhoto = photo;
      if (!_nameTyped && _name.text.trim().isEmpty) {
        final s = suggestPaperName(pick.fileName);
        if (s.isNotEmpty) _name.text = s;
      }
    });
  }

  Future<void> _pickDate() async {
    final today = ref.read(homeClockNowProvider);
    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Runs out on',
      initialDate: _endsOn ?? today,
      today: today,
      allowClear: true,
    );
    if (res == null || !mounted) return;
    setState(() {
      final d = res.date;
      _endsOn = res.cleared || d == null ? null : DateTime(d.year, d.month, d.day);
    });
  }

  Future<void> _save(String? folderId) async {
    if (_saving) return;
    final name = _name.text.trim();
    if (!_renew && name.isEmpty) {
      _toast('Name the paper first');
      return;
    }
    final homeId = ref.read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty || (!_renew && folderId == null)) return;
    _saving = true;
    final repo = ref.read(v3PapersRepositoryProvider);
    final uploads = [for (final p in _pages) PaperUpload(p.bytes, photo: p.photo)];
    final endsOn = _endsOn == null ? null : paperDateKey(_endsOn!);
    final host = _host;
    final nav = Navigator.of(context);
    try {
      final String id;
      if (_renew) {
        await repo.addNewVersion(widget.renewPaperId!, endsOn: endsOn, uploads: uploads);
        id = widget.renewPaperId!;
      } else {
        final paper = await repo.addPaper(
          homeId: homeId,
          folderId: folderId!,
          name: name,
          ownerMemberId: ref.read(v3PaperViewerIdProvider),
          visibility: _both ? 'both' : 'justOwner',
          endsOn: endsOn,
          uploads: uploads,
        );
        id = paper.id;
      }
      nav.pop();
      host?.show(const CoveToastEntry(message: 'Saved and locked'));
      widget.onSaved?.call(id);
    } on PaperFileRefusedException catch (e) {
      _toast(e.message);
    } on PaperKeyMissingException {
      _toast(kPaperNoKeyLine);
    } finally {
      _saving = false;
    }
  }

  static String _pageKind(PaperPick p) =>
      !p.photo && sniffPaperMime(p.bytes) == PaperFileLimits.pdf ? 'PDF' : 'Photo';

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(v3DocFoldersProvider).value ?? const <LocalDocFolder>[];
    bool has(String? id) => id != null && folders.any((f) => f.id == id);
    final folderId = has(_folderId)
        ? _folderId
        : has(widget.initialFolderId)
            ? widget.initialFolderId
            : folders.firstOrNull?.id;

    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: V3Space.lg, bottom: V3Space.sm),
          child: Semantics(header: true, child: Text(text, style: caps)),
        );

    final topBar = Row(
      children: [
        // PHASE 9 ARTWORK MISSING: 486:33795, the header's paper icon is not on
        // the illustration sheet, so this stays the doc line icon.
        V3Icons.of(V3IconKey.doc, size: V3Size.primaryIcon, color: V3Colors.graphite, excludeFromSemantics: true),
        const Spacer(),
        Text(
          _renew ? 'New version' : 'New paper',
          style: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
        ),
      ],
    );

    final tiles = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _PickTile(
            key: V3AddPaperSheet.photoKey,
            icon: V3IconKey.camera,
            label: 'Take a photo',
            picked: _lastWasPhoto == true,
            onTap: () => unawaited(_pick(photo: true)),
          ),
        ),
        const SizedBox(width: V3Space.sm + V3Space.xxs),
        Expanded(
          child: _PickTile(
            key: V3AddPaperSheet.fileKey,
            icon: V3IconKey.doc,
            label: 'Pick a file',
            picked: _lastWasPhoto == false,
            onTap: () => unawaited(_pick(photo: false)),
          ),
        ),
      ],
    );

    // NO-FRAME: the list of picked pages (several pages to one paper).
    final pages = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _pages.length; i++)
          Row(
            key: V3AddPaperSheet.pageKey(i),
            children: [
              Expanded(
                child: V3InlineMonoText(
                  text: 'Page ${i + 1} · ${_pageKind(_pages[i])}',
                  proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.ink),
                ),
              ),
              V3PaperIconButton(
                key: V3AddPaperSheet.removePageKey(i),
                icon: V3IconKey.close,
                semanticLabel: 'Remove page ${i + 1}',
                onTap: () => setState(() => _pages.removeAt(i)),
              ),
            ],
          ),
      ],
    );

    final nameField = Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: V3Colors.ink, width: V3Size.hairline)),
      ),
      padding: const EdgeInsets.only(bottom: V3Space.sm),
      child: Row(
        children: [
          Expanded(
            // 20 tall in the frame; the ring makes the target 48 (V3.8l).
            child: V3MinTapArea(
              // Named by its NAME caps label (V3.8l).
              child: Semantics(
                label: 'Name',
                child: TextField(
                  key: V3AddPaperSheet.nameKey,
                  controller: _name,
                  onChanged: (_) => setState(() => _nameTyped = true),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  cursorColor: V3Colors.burnt,
                  cursorWidth: V3Size.iconStroke,
                  minLines: 1,
                  maxLines: null,
                  style: V3Text.planTitle.copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: 'Car insurance, 2027',
                    hintStyle: V3Text.planTitle.copyWith(fontWeight: FontWeight.w500, color: V3Colors.midText),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: V3Space.sm),
          V3Icons.of(V3IconKey.edit, size: V3Size.addHeaderChevron, color: V3Colors.ink, excludeFromSemantics: true),
        ],
      ),
    );

    final folderChips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final f in folders) ...[
            V3Chip(
              key: V3AddPaperSheet.folderKey(f.id),
              label: f.name,
              selected: f.id == folderId,
              onSelected: (_) => setState(() => _folderId = f.id),
            ),
            const SizedBox(width: V3Space.sm),
          ],
        ],
      ),
    );

    final ends = _endsOn;
    final runsOut = V3Row(
      key: V3AddPaperSheet.runsOutKey,
      title: 'Runs out on',
      titleWidget: Text('Runs out on', style: V3Text.secondary.copyWith(color: V3Colors.ink)),
      semanticLabel: ends == null ? 'Runs out on, add a date' : 'Runs out on ${paperFullDate(ends)}',
      excludeSemanticsWhenLabeled: true,
      trailing: V3PaperValue(value: ends == null ? null : paperFullDate(ends)),
      onTap: () => unawaited(_pickDate()),
    );

    final who = Wrap(
      spacing: V3Space.sm,
      runSpacing: V3Space.sm,
      children: [
        V3Chip(
          key: V3AddPaperSheet.bothKey,
          label: 'Both of you',
          selected: _both,
          onSelected: (_) => setState(() => _both = true),
        ),
        V3Chip(
          key: V3AddPaperSheet.justYouKey,
          label: 'Just you',
          selected: !_both,
          onSelected: (_) => setState(() => _both = false),
        ),
      ],
    );

    final lockLine = Row(
      key: V3AddPaperSheet.lockLineKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: V3Space.xxs),
          child: V3Icons.of(V3IconKey.lock, size: V3Size.linkArrow, color: V3Colors.graphite, excludeFromSemantics: true),
        ),
        const SizedBox(width: V3Space.sm),
        Expanded(
          child: Text(
            addPaperLockLine(both: _both && !_renew),
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
      ],
    );

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'A photo or a PDF, and the few details you’d look for.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        tiles,
        if (_pages.isNotEmpty) ...[const SizedBox(height: V3Space.xs), pages],
        if (!_renew) ...[
          label('NAME'),
          nameField,
          label('FOLDER'),
          folderChips,
        ],
        const SizedBox(height: V3Space.sm),
        runsOut,
        if (!_renew) ...[label('WHO SEES IT'), who],
        const SizedBox(height: V3Space.md),
        lockLine,
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3AddPaperSheet.saveKey,
          label: 'Save paper',
          expand: true,
          onPressed: () => unawaited(_save(folderId)),
        ),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: V3Sheet(
        key: V3AddPaperSheet.sheetKey,
        topBar: topBar,
        // NO-FRAME: the renew title.
        title: _renew ? 'Add the new policy' : 'Add a paper',
        onDismiss: () => unawaited(_requestClose()),
        // The form keeps its state while the gate shows (rule 6).
        child: V3DocumentsLockGate(compact: true, builder: (_) => form),
      ),
    );
  }
}

/// "Take a photo" / "Pick a file" (486:33795): a white tile, the icon over the
/// label; the last one used has an ink outline.
class _PickTile extends StatelessWidget {
  final V3IconKey icon;
  final String label;
  final bool picked;
  final VoidCallback onTap;
  const _PickTile({super.key, required this.icon, required this.label, required this.picked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
      side: picked ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke) : BorderSide.none,
    );
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.rowHeight + V3Space.xl + V3Space.xs),
            child: Padding(
              // The frame puts the label just under the icon, space below.
              padding: const EdgeInsets.fromLTRB(V3Space.gridGap, V3Space.md, V3Space.gridGap, V3Space.gridGap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  V3Icons.of(icon, size: V3Size.fabIcon, color: V3Colors.ink, excludeFromSemantics: true),
                  const SizedBox(height: V3Space.gridGap),
                  Text(label, style: V3Text.pill.copyWith(color: V3Colors.ink)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

