import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show HomeNowWidgetRef;
import '../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_secure_screen.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'documents_providers.dart';
import 'paper_file_store.dart';
import 'paper_media.dart';
import 'paper_reminders.dart' show paperRemindDays;
import 'papers_repository.dart';
import '../widgets/v3_photo_viewer.dart' show V3HiddenWhenAway, v3PhotoDecodeBox, v3PhotoProvider;
import 'v3_documents_common.dart';
import 'v3_edit_folders_page.dart' show V3PaperGrip;

/// NO-FRAME: shown when this phone has no key for the home yet (`V3.8g`).
const String kPaperNoKeyLine = 'This phone cannot lock documents yet. Try again once it has synced.';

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
///
/// With [editPaperId] and [form] it is **Edit paper** inside the paper's item
/// sheet (`V3.14f`, Figma `692:46366`): the same form filled in, the
/// sheet's Cancel · Edit paper · Save bar instead of its own title and Save,
/// and "Delete this paper" at the end (34; no Undo, V3.14b).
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
  static ValueKey<String> pageHandleKey(int i) => ValueKey('v3_add_paper_handle_$i');
  static ValueKey<String> pageThumbKey(int i) => ValueKey('v3_add_paper_thumb_$i');

  /// Add a paper › Pages (change 55, 692:46463).
  static const ValueKey<String> pagesStepKey = ValueKey('v3_add_paper_pages_step');
  static const ValueKey<String> pagesLineKey = ValueKey('v3_add_paper_pages_line');
  static const ValueKey<String> addPageKey = ValueKey('v3_add_paper_add_page');
  static const ValueKey<String> nextKey = ValueKey('v3_add_paper_next');

  /// The form's row that opens Pages again.
  static const ValueKey<String> pagesRowKey = ValueKey('v3_add_paper_pages_row');
  static const ValueKey<String> editSubtitleKey = ValueKey('v3_edit_paper_subtitle');
  static const ValueKey<String> insurerKey = ValueKey('v3_edit_paper_insurer');
  static const ValueKey<String> policyKey = ValueKey('v3_edit_paper_policy');
  static const ValueKey<String> coversKey = ValueKey('v3_edit_paper_covers');
  static const ValueKey<String> remindKey = ValueKey('v3_edit_paper_remind');

  /// "Delete this paper" (the key the paper page used).
  static const ValueKey<String> deleteKey = ValueKey('v3_paper_delete');

  final String? initialFolderId;
  final String? renewPaperId;

  /// The paper Edit paper changes (with [form]).
  final String? editPaperId;

  /// The item sheet's form hooks when this is Edit paper.
  final V3ItemForm? form;
  final V3ToastHostState? toastHost;

  /// A new paper saved: its id and its folder (`V3.19b`: Documents opens
  /// that folder in place). Not called for a renewal.
  final void Function(String paperId, String folderId)? onSaved;

  /// Entries to start with (goldens).
  final String initialName;
  final bool initialBoth;
  final List<PaperPick> initialPages;

  /// Opens on Pages (goldens).
  final bool initialOnPages;

  const V3AddPaperSheet({
    super.key,
    this.initialFolderId,
    this.renewPaperId,
    this.editPaperId,
    this.form,
    this.toastHost,
    this.onSaved,
    this.initialName = '',
    this.initialBoth = false,
    this.initialPages = const [],
    this.initialOnPages = false,
  });

  static Future<void> show(
    BuildContext context, {
    String? folderId,
    String? renewPaperId,
    void Function(String paperId, String folderId)? onSaved,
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

  /// Add a paper › Pages is on screen (step 2 of 3).
  late bool _onPages = widget.initialOnPages && widget.initialPages.isNotEmpty;
  final GlobalKey<V3DiscardGuardState> _guard = GlobalKey<V3DiscardGuardState>();

  bool get _renew => widget.renewPaperId != null;
  bool get _edit => widget.editPaperId != null;

  // --- Edit paper -----------------------------------------------------------
  final TextEditingController _insurer = TextEditingController();
  final TextEditingController _policy = TextEditingController();
  final TextEditingController _covers = TextEditingController();
  LocalPaper? _was;
  List<int> _remind = const [];

  @override
  void dispose() {
    _name.dispose();
    _insurer.dispose();
    _policy.dispose();
    _covers.dispose();
    super.dispose();
  }

  /// Fills the form from [p] once (Edit paper).
  void _load(LocalPaper p) {
    _was = p;
    final details = decodePaperDetails(p.detailsJson);
    _name.text = p.name;
    _folderId = p.folderId;
    _endsOn = parsePaperDate(p.endsOn);
    _both = p.visibility == 'both';
    _insurer.text = (details[PaperDetailKeys.insurer] as String?) ?? '';
    _policy.text = (details[PaperDetailKeys.policyLast4] as String?) ?? '';
    _covers.text = (details[PaperDetailKeys.covers] as String?) ?? '';
    _remind = paperRemindDays(p);
  }

  String? get _endsKey => _endsOn == null ? null : paperDateKey(_endsOn!);

  bool _editChanged() {
    final p = _was;
    if (p == null) return false;
    final details = decodePaperDetails(p.detailsJson);
    String d(String k) => (details[k] as String?) ?? '';
    return _pages.isNotEmpty ||
        _name.text.trim() != p.name ||
        _folderId != p.folderId ||
        _endsKey != p.endsOn ||
        _both != (p.visibility == 'both') ||
        _insurer.text.trim() != d(PaperDetailKeys.insurer) ||
        _policy.text.trim() != d(PaperDetailKeys.policyLast4) ||
        _covers.text.trim() != d(PaperDetailKeys.covers) ||
        _remind.join(',') != paperRemindDays(p).join(',');
  }

  bool get _editValid {
    final policy = _policy.text.trim();
    return _name.text.trim().isNotEmpty && (policy.isEmpty || PaperLastFour.isValid(policy));
  }

  Future<void> _saveEdit() async {
    final p = _was;
    final form = widget.form;
    if (p == null || form == null || _saving || !_editValid) return;
    _saving = true;
    final repo = ref.read(v3PapersRepositoryProvider);
    final viewer = ref.read(v3PaperViewerIdProvider);
    try {
      // PROPOSED (V3.14f): a picked file swaps the current one as a new
      // version; the old pages move to History, so nothing is lost.
      if (_pages.isNotEmpty) {
        await repo.addNewVersion(
          p.id,
          endsOn: _endsKey,
          uploads: [for (final pg in _pages) PaperUpload(pg.bytes, photo: pg.photo)],
        );
      }
      final details = {
        ...decodePaperDetails(p.detailsJson),
        PaperDetailKeys.insurer: _insurer.text.trim(),
        PaperDetailKeys.policyLast4: _policy.text.trim(),
        PaperDetailKeys.covers: _covers.text.trim(),
      }..removeWhere((_, v) => v is String && v.isEmpty);
      final endsKey = _endsKey;
      await repo.editPaper(
        p.id,
        name: _name.text.trim(),
        endsOn: () => endsKey,
        remindDays: _remind,
        details: details,
      );
      final folderId = _folderId;
      if (folderId != null && folderId != p.folderId) await repo.movePaper(p.id, folderId);
      final visibility = _both ? 'both' : 'justOwner';
      if (p.ownerMemberId == viewer && visibility != p.visibility) {
        await repo.setVisibility(p.id, visibility, viewerId: viewer);
      }
      if (!mounted) return;
      final host = form.toastHost;
      form.saved();
      host?.show(const CoveToastEntry(message: 'Saved changes'));
    } on PaperFileRefusedException catch (e) {
      _toast(e.message);
    } on PaperKeyMissingException {
      _toast(kPaperNoKeyLine);
    } finally {
      _saving = false;
    }
  }

  Future<void> _deleteEdit({required int pages, required int earlier}) async {
    final p = _was;
    final form = widget.form;
    if (p == null || form == null) return;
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
    final host = form.pageToastHost;
    await ref.read(v3PapersRepositoryProvider).deletePaper(p.id);
    form.closeSheet();
    // No Undo: the file goes too (V3.14b).
    host?.show(CoveToastEntry(message: '${p.name} deleted'));
  }

  Future<void> _pickRemind() async {
    final i = await V3PaperChoiceSheet.show(
      context,
      title: 'Remind me',
      options: [for (final c in kPaperRemindChoices) c.$2],
      selected: kPaperRemindChoices.indexWhere((c) => c.$2 == paperRemindLabel(_remind)),
    );
    if (i == null || !mounted) return;
    setState(() => _remind = kPaperRemindChoices[i].$1);
  }

  V3ToastHostState? get _host => widget.form?.toastHost ?? widget.toastHost ?? V3ToastHost.maybeOf(context);

  void _toast(String message) => _host?.show(CoveToastEntry(message: message));

  bool get _hasInput => _pages.isNotEmpty || _name.text.trim().isNotEmpty || _endsOn != null;

  Future<void> _requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return Navigator.of(context).pop();
    await guard.requestClose<void>();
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
      // V3.19d: a page picked in Add goes to Pages (692:46463).
      if (!_edit) _onPages = true;
      if (!_nameTyped && _name.text.trim().isEmpty) {
        final s = suggestPaperName(pick.fileName);
        if (s.isNotEmpty) _name.text = s;
      }
    });
  }

  Future<void> _pickDate() async {
    final today = ref.homeNow();
    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: _edit ? _dateLabel : 'Runs out on',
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
      _toast('Name the document first');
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
      if (!_renew) widget.onSaved?.call(id, folderId!);
    } on PaperFileRefusedException catch (e) {
      _toast(e.message);
    } on PaperKeyMissingException {
      _toast(kPaperNoKeyLine);
    } finally {
      _saving = false;
    }
  }

  String get _dateLabel => _was?.kind == 'renews' ? 'Renews on' : 'Ends on';

  @override
  Widget build(BuildContext context) {
    if (_edit && _was == null) {
      final paper = ref.watch(v3PaperByIdProvider(widget.editPaperId!)).value;
      if (paper == null) return const SizedBox.shrink();
      _load(paper);
    }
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

    // V3.19d: the header's paper is icon1/document (change 65), as the
    // prototype's Pages sheet draws it.
    final stepWord = _renew ? 'New version' : 'New document';
    final topBar = Row(
      children: [
        // Pages (692:46463) has the stepper alone.
        if (!_onPages) ...[
          const V3PrimaryIcon(icon: V3PrimaryIconKey.document, excludeFromSemantics: true),
          const SizedBox(width: V3Space.sm),
        ],
        // Wraps at large text rather than pushing past the edge.
        Expanded(
          child: V3InlineMonoText(
            text: _onPages ? '$stepWord · 2/3' : stepWord,
            textAlign: TextAlign.end,
            proseStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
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

    // The page rows of 692:46463: drag ⋮⋮ to reorder, × to remove. Nothing
    // is saved until Save paper (or Save in Edit).
    final pages = V3PaperPageRows(
      pages: _pages,
      onReorder: (from, to) => setState(() {
        final p = _pages.removeAt(from);
        _pages.insert(to, p);
      }),
      onRemove: (i) => setState(() {
        _pages.removeAt(i);
        if (_pages.isEmpty) _onPages = false;
      }),
    );

    // The underlined field of 692:46366: the words over an ink line, the
    // pencil at the right.
    Widget underline({
      required Key key,
      required TextEditingController controller,
      required String semantics,
      String? hint,
      List<TextInputFormatter>? formatters,
      TextInputType? keyboard,
      ValueChanged<String>? onChanged,
    }) =>
        Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: V3Colors.ink, width: V3Size.hairline)),
          ),
          padding: const EdgeInsets.only(bottom: V3Space.sm),
          child: Row(
            children: [
              Expanded(
                // 20 tall in the frame; the ring makes the target 48 (V3.8l).
                child: V3MinTapArea(
                  // Named by its caps label (V3.8l).
                  child: Semantics(
                    label: semantics,
                    child: TextField(
                      key: key,
                      controller: controller,
                      onChanged: onChanged ?? (_) => setState(() {}),
                      inputFormatters: formatters,
                      keyboardType: keyboard,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      cursorColor: V3Colors.burnt,
                      cursorWidth: V3Size.iconStroke,
                      minLines: 1,
                      maxLines: keyboard == null ? null : 1,
                      style: V3Text.planTitle.copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: hint,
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

    final nameField = underline(
      key: V3AddPaperSheet.nameKey,
      controller: _name,
      semantics: 'Name',
      hint: 'Car insurance, 2027',
      onChanged: (_) => setState(() => _nameTyped = true),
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
    final dateLabel = _edit ? _dateLabel : 'Runs out on';
    final runsOut = V3Row(
      key: V3AddPaperSheet.runsOutKey,
      title: dateLabel,
      titleWidget: Text(dateLabel, style: V3Text.secondary.copyWith(color: V3Colors.ink)),
      semanticLabel: ends == null ? '$dateLabel, add a date' : '$dateLabel ${paperFullDate(ends)}',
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

    if (_edit) {
      return _buildEdit(
        label: label,
        underline: underline,
        tiles: tiles,
        pages: pages,
        nameField: nameField,
        folderChips: folderChips,
        runsOut: runsOut,
        who: who,
        folderId: folderId,
      );
    }

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'A photo or a PDF, and the few details you’d look for.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        if (_pages.isEmpty)
          tiles
        else
          // NO-FRAME: the form's Pages row. The pages are on Pages; this
          // row opens it again (the paper page's "Pages" row, 692:46904).
          V3Row(
            key: V3AddPaperSheet.pagesRowKey,
            title: 'Pages',
            titleWidget: Text('Pages', style: V3Text.secondary.copyWith(color: V3Colors.ink)),
            semanticLabel: 'Pages, ${_pages.length}',
            excludeSemanticsWhenLabeled: true,
            trailing: V3PaperValue(value: '${_pages.length}'),
            onTap: () => setState(() => _onPages = true),
          ),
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
          label: 'Save document',
          expand: true,
          onPressed: () => unawaited(_save(folderId)),
        ),
      ],
    );

    // Add a paper › Pages (692:46463): the line, the rows, + Add a page
    // (with the way the last page came in), Next.
    final pagesStep = Column(
      key: V3AddPaperSheet.pagesStepKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          paperPagesLine(_pages.length),
          key: V3AddPaperSheet.pagesLineKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.sm),
        pages,
        const SizedBox(height: V3Space.md),
        // NO-FRAME: + Add a page picks the way the last page came in (no
        // chooser; the prototype only toasts "Camera").
        V3Button.secondary(
          key: V3AddPaperSheet.addPageKey,
          label: '+ Add a page',
          expand: true,
          onPressed: () => unawaited(_pick(photo: _lastWasPhoto ?? true)),
        ),
        const SizedBox(height: V3Space.sm),
        V3Button.primary(
          key: V3AddPaperSheet.nextKey,
          label: 'Next',
          expand: true,
          onPressed: () => setState(() => _onPages = false),
        ),
      ],
    );

    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _hasInput,
      child: V3Sheet(
        key: V3AddPaperSheet.sheetKey,
        topBar: topBar,
        // NO-FRAME: the renew title.
        title: _onPages ? 'Pages' : (_renew ? 'Add the new policy' : 'Add a document'),
        onDismiss: () => unawaited(_requestClose()),
        // The form keeps its state while the gate shows (rule 6).
        child: V3DocumentsLockGate(compact: true, builder: (_) => _onPages ? pagesStep : form),
      ),
    );
  }

  /// Edit paper (692:46366): "Swap the file, or change the details.", the
  /// two tiles, NAME, FOLDER, the insurer and policy number for insurance,
  /// the date, Remind me, WHO SEES IT for the owner, then Delete this paper.
  Widget _buildEdit({
    required Widget Function(String) label,
    required Widget Function({
      required Key key,
      required TextEditingController controller,
      required String semantics,
      String? hint,
      List<TextInputFormatter>? formatters,
      TextInputType? keyboard,
      ValueChanged<String>? onChanged,
    }) underline,
    required Widget tiles,
    required Widget pages,
    required Widget nameField,
    required Widget folderChips,
    required Widget runsOut,
    required Widget who,
    required String? folderId,
  }) {
    final p = _was!;
    final form = widget.form;
    final viewer = ref.watch(v3PaperViewerIdProvider);
    final mine = p.ownerMemberId == viewer;
    final versions = ref.watch(v3PaperVersionsProvider(p.id)).value ?? const <LocalPaperVersion>[];
    final current = versions.where((v) => v.isCurrent).firstOrNull;
    final earlier = versions.where((v) => !v.isCurrent).length;
    final files = current == null
        ? const <LocalPaperFile>[]
        : ref.watch(v3PaperVersionFilesProvider(current.id)).value ?? const <LocalPaperFile>[];
    final insurance = (folderId ?? '').endsWith(':insurance');
    if (form != null) {
      form.isChanged = _editChanged;
      form.setSave(_editValid ? () => unawaited(_saveEdit()) : null);
    }

    final remind = V3Row(
      key: V3AddPaperSheet.remindKey,
      title: 'Remind me',
      titleWidget: Text('Remind me', style: V3Text.secondary.copyWith(color: V3Colors.ink)),
      semanticLabel: 'Remind me, ${paperRemindLabel(_remind)}',
      excludeSemanticsWhenLabeled: true,
      trailing: V3PaperValue(value: paperRemindLabel(_remind)),
      onTap: () => unawaited(_pickRemind()),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Swap the file, or change the details.',
          key: V3AddPaperSheet.editSubtitleKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        tiles,
        if (_pages.isNotEmpty) ...[const SizedBox(height: V3Space.xs), pages],
        label('NAME'),
        nameField,
        label('FOLDER'),
        folderChips,
        if (insurance) ...[
          label('INSURER'),
          underline(key: V3AddPaperSheet.insurerKey, controller: _insurer, semantics: 'Insurer'),
          label('POLICY NUMBER'),
          underline(
            key: V3AddPaperSheet.policyKey,
            controller: _policy,
            semantics: 'Policy number',
            // NO-FRAME: the hint "Last four digits" (V3.8h).
            hint: 'Last four digits',
            formatters: PaperLastFour.inputFormatters,
            keyboard: TextInputType.number,
          ),
        ],
        // Covers has no field in 692:46366; it stays editable where the
        // paper has one.
        if (_covers.text.isNotEmpty || _hasCovers(p)) ...[
          label('COVERS'),
          underline(key: V3AddPaperSheet.coversKey, controller: _covers, semantics: 'Covers'),
        ],
        const SizedBox(height: V3Space.sm),
        runsOut,
        remind,
        if (mine) ...[label('WHO SEES IT'), who],
        const SizedBox(height: V3Space.md),
        V3DeleteLink(
          buttonKey: V3AddPaperSheet.deleteKey,
          label: 'Delete this document',
          onPressed: () => unawaited(
            _deleteEdit(pages: mine ? files.length : 0, earlier: mine ? earlier : 0),
          ),
        ),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
    // V3.11f: no screenshots while a paper is open, in Edit too.
    return V3SecureScope(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: V3DocumentsLockGate(compact: true, builder: (_) => body),
      ),
    );
  }

  static bool _hasCovers(LocalPaper p) =>
      ((decodePaperDetails(p.detailsJson)[PaperDetailKeys.covers] as String?) ?? '').isNotEmpty;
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


/// "Three pages, in this order. Drag to change it." (692:46463).
// NO-FRAME, PROPOSED: the count in words up to ten, in digits after; one page reads
// "One page." (no frame).
String paperPagesLine(int n) {
  if (n == 1) return 'One page.';
  const words = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten'];
  final count = n <= 10 ? words[n] : '$n';
  return '$count pages, in this order. Drag to change it.';
}

/// The page rows of Add a paper › Pages (692:46463, prototype `dv_pages`):
/// ⋮⋮ to drag, the page's thumbnail, "Page 1", × to remove. A screen reader
/// moves a row with Move up / Move down.
class V3PaperPageRows extends StatelessWidget {
  final List<PaperPick> pages;
  final void Function(int from, int to) onReorder;
  final ValueChanged<int> onRemove;
  const V3PaperPageRows({super.key, required this.pages, required this.onReorder, required this.onRemove});

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        padding: EdgeInsets.zero,
        itemCount: pages.length,
        onReorderItem: onReorder,
        proxyDecorator: (child, _, _) => Material(color: V3Colors.bg, child: child),
        itemBuilder: (context, i) => _row(i),
      );

  Widget _row(int i) {
    final n = pages.length;
    final name = 'Page ${i + 1}';
    return Semantics(
      key: ObjectKey(pages[i]),
      container: true,
      customSemanticsActions: {
        if (i > 0) CustomSemanticsAction(label: 'Move $name up'): () => onReorder(i, i - 1),
        if (i < n - 1) CustomSemanticsAction(label: 'Move $name down'): () => onReorder(i, i + 1),
      },
      child: DecoratedBox(
        key: V3AddPaperSheet.pageKey(i),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: V3Colors.line))),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.pageThumbHeight + V3Space.md + V3Space.xs),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: i,
                child: ExcludeSemantics(
                  child: MetaData(
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      key: V3AddPaperSheet.pageHandleKey(i),
                      width: V3Size.minTapTarget - V3Space.md,
                      height: V3Size.minTapTarget,
                      child: const Align(alignment: Alignment.centerLeft, child: V3PaperGrip()),
                    ),
                  ),
                ),
              ),
              _PageThumb(key: V3AddPaperSheet.pageThumbKey(i), page: pages[i]),
              const SizedBox(width: V3Space.gridGap),
              Expanded(
                child: Semantics(
                  label: name,
                  excludeSemantics: true,
                  child: V3InlineMonoText(
                    text: name,
                    proseStyle: V3Text.secondary.copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink),
                    monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.ink),
                  ),
                ),
              ),
              V3PaperIconButton(
                key: V3AddPaperSheet.removePageKey(i),
                icon: V3IconKey.close,
                semanticLabel: 'Remove page ${i + 1}',
                onTap: () => onRemove(i),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A page's thumbnail, 36 by 46: the photo, or the doc icon for a PDF, on a
/// white card with a line edge (prototype `.dv-thumb`).
class _PageThumb extends StatelessWidget {
  final PaperPick page;
  const _PageThumb({super.key, required this.page});

  @override
  Widget build(BuildContext context) {
    final Widget inner = page.photo
        ? Image(
            image: v3PhotoProvider(
              page.bytes,
              v3PhotoDecodeBox(
                const Size(V3Size.pageThumbWidth, V3Size.pageThumbHeight),
                MediaQuery.devicePixelRatioOf(context),
              ),
            ),
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
        : Center(
            child: V3Icons.of(V3IconKey.doc, size: V3Size.linkArrow, color: V3Colors.mid, excludeFromSemantics: true),
          );
    return SizedBox(
      width: V3Size.pageThumbWidth,
      height: V3Size.pageThumbHeight,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: CoveShape.decoration(
          V3Radius.pageThumb,
          side: const BorderSide(color: V3Colors.line),
          smoothing: V3Radius.smoothing,
        ),
        child: CoveShape.clip(
          V3Radius.pageThumb,
          smoothing: V3Radius.smoothing,
          ColoredBox(color: V3Colors.paper, child: V3HiddenWhenAway(color: V3Colors.paper, child: inner)),
        ),
      ),
    );
  }
}
