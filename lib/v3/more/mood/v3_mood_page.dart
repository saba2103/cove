import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/app_shell.dart' show AppShell;
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../core/utils/uuid_generator.dart';
import '../../../sync/providers/cove_sync_providers.dart'
    show appDatabaseProvider;
import '../../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../../add/v3_inline_mono_text.dart';
import '../../home/home_headline.dart' show homeClockNowProvider, HomeNowWidgetRef;
import '../../shell/v3_nav.dart';
import '../../shell/v3_shell.dart' show V3Shell;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../view/v3_view.dart';
import '../../view/v3_view_pill.dart';
import '../../time/habits/habits_data.dart' show formatDayMonth;
import '../../widgets/v3_day_one.dart';
import '../../widgets/v3_widgets.dart';
import '../more_files.dart';
import '../more_writer.dart';
import 'mood_data.dart';
import 'mood_files.dart';
import 'mood_insights.dart';
import '../../widgets/v3_photo_loading.dart';
import '../../widgets/v3_photo_viewer.dart';
import '../files/file_transfer_line.dart';
import '../files/file_transfers.dart' show FileTransferDirection;
import 'mood_file_sync.dart';
import 'mood_providers.dart';
import 'mood_reminder.dart';
import 'v3_mood_day_sheet.dart';
import 'v3_mood_insights_page.dart';
import 'v3_mood_sheets.dart';
import 'v3_mood_widgets.dart';

/// Cove v3 **Mood**, the check-in (`V3.8e`, Figma 486:33228; day one
/// 486:36124).
///
/// - One entry per person per day. Every change saves at once (words after a
///   short pause in typing); there is no Save button.
/// - A new entry is private. "only you" / "shared with Ancy" switches the
///   whole entry, with Undo. A photo or voice note goes to the other phone
///   only on a shared day (`V3.18g`); its sheet says so (`V3.18i`).
/// - A past day opens read-only.
class V3MoodPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/mood';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_mood_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_mood_back');
  static const ValueKey<String> dayOneKey = ValueKey<String>('v3_mood_day_one');
  static const ValueKey<String> checkInKey = ValueKey<String>(
    'v3_mood_check_in',
  );
  static const ValueKey<String> reminderKey = ValueKey<String>(
    'v3_mood_reminder',
  );
  static const ValueKey<String> savedKey = ValueKey<String>('v3_mood_saved');
  static const ValueKey<String> shareKey = ValueKey<String>('v3_mood_share');
  static const ValueKey<String> partnerLineKey = ValueKey<String>(
    'v3_mood_partner_line',
  );
  static const ValueKey<String> lineKey = ValueKey<String>('v3_mood_line');
  static const ValueKey<String> photoKey = ValueKey<String>('v3_mood_photo');
  static const ValueKey<String> voiceKey = ValueKey<String>('v3_mood_voice');
  static const ValueKey<String> mostlyKey = ValueKey<String>('v3_mood_mostly');
  static const ValueKey<String> insightsKey = ValueKey<String>(
    'v3_mood_insights',
  );
  static const ValueKey<String> footKey = ValueKey<String>('v3_mood_foot');
  static const ValueKey<String> viewSubKey = ValueKey<String>(
    'v3_mood_view_sub',
  );
  static const ValueKey<String> partnerViewKey = ValueKey<String>(
    'v3_mood_partner_view',
  );
  static const ValueKey<String> photoAttachmentKey = ValueKey<String>(
    'v3_mood_photo_attachment',
  );
  static const ValueKey<String> voiceAttachmentKey = ValueKey<String>(
    'v3_mood_voice_attachment',
  );
  static const ValueKey<String> playKey = ValueKey<String>('v3_mood_play');
  static const ValueKey<String> photoOpenKey = ValueKey<String>(
    'v3_mood_photo_open',
  );
  static const ValueKey<String> removePhotoKey = ValueKey<String>(
    'v3_mood_remove_photo',
  );
  static const ValueKey<String> deleteVoiceKey = ValueKey<String>(
    'v3_mood_delete_voice',
  );
  static ValueKey<String> feelingKey(String f) =>
      ValueKey<String>('v3_mood_feeling_$f');
  static ValueKey<String> goodKey(int position) =>
      ValueKey<String>('v3_mood_good_$position');

  /// The day to open (null: today). Any day before today is read-only.
  final DateTime? date;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3MoodPage({
    super.key,
    this.date,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    DateTime? date,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3MoodPage(
        date: date,
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
      ),
    ),
  );

  @override
  ConsumerState<V3MoodPage> createState() => _V3MoodPageState();
}

class _V3MoodPageState extends ConsumerState<V3MoodPage> {
  static const Duration _typingPause = Duration(milliseconds: 600);

  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _line = TextEditingController();
  final List<TextEditingController> _goods = List.generate(
    3,
    (_) => TextEditingController(),
  );

  late final MoreWriter _writer = ref.read(v3MoodWriterProvider);
  late final V3MoodMedia _media = ref.read(v3MoodMediaProvider);
  late final MoreFilesRoot _filesRoot = ref.read(v3MoodFilesRootProvider);
  late final MoodFileVault _vault;

  /// Read when a file is first removed; the page tells it about removed
  /// files as it closes (`V3.18h`), when `ref` can no longer be used.
  (MoodFileUploads?, MoreWriter)? _takeBack;

  MoodDraft? _draft;
  DateTime? _createdAt;
  bool _exists = false;
  bool _started = false;
  String? _homeId;
  String? _viewerId;
  String? _dateKey;
  Timer? _typing;
  Future<void> _queue = Future<void>.value();

  /// Files whose rows were removed; deleted when the page closes unless
  /// Undo put the row back.
  final Map<String, LocalMoodAttachment> _removed = {};
  String? _playing;
  StreamSubscription<void>? _playDone;

  /// Whether today's entry is shared, for the photo and voice note sheets'
  /// privacy line while they are open (`V3.18i`).
  final ValueNotifier<bool> _sharedNow = ValueNotifier(false);

  void _noteShared() {
    final d = _draft;
    _sharedNow.value = d != null && d.shared && d.hasLevel;
  }

  @override
  void initState() {
    super.initState();
    _vault = ref.read(v3MoodFileVaultProvider);
    _playDone = _media.playbackDone.listen((_) {
      unawaited(_vault.clearPlayback());
      if (mounted) setState(() => _playing = null);
    });
  }

  @override
  void dispose() {
    if (_typing?.isActive ?? false) {
      _typing!.cancel();
      _save(rebuild: false);
    }
    unawaited(_playDone?.cancel());
    unawaited(_closeFiles(stop: _playing != null));
    _sharedNow.dispose();
    _scroll.dispose();
    _line.dispose();
    for (final c in _goods) {
      c.dispose();
    }
    super.dispose();
  }

  /// Stops playback and removes its decrypted copy, then the removed files.
  Future<void> _closeFiles({required bool stop}) async {
    try {
      if (stop) await _media.stopPlaying();
    } catch (_) {}
    await _vault.clearPlayback();
    await _cleanRemoved();
  }

  void _noteRemoved() =>
      _takeBack ??= (ref.read(v3MoodFileUploadsProvider), _writer);

  Future<void> _cleanRemoved() async {
    if (_removed.isEmpty) return;
    // `V3.18h`: the other phone's copy and the stored copy go too.
    final (uploads, writer) = _takeBack ?? (null, null);
    if (uploads != null && writer != null) {
      for (final a in _removed.values) {
        try {
          await uploads.attachmentRemoved(a, writer);
        } catch (_) {}
      }
    }
    final root = await _filesRoot();
    if (root == null) return;
    for (final a in _removed.values) {
      final rel = safeMoreRelativePath(a.localPath);
      if (rel == null) continue;
      try {
        await moreFileAt(root, rel).delete();
      } catch (_) {}
    }
  }

  V3ToastHostState? get _toasts =>
      V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;

  void _toast(String message, {VoidCallback? onUndo}) =>
      _toasts?.show(CoveToastEntry(message: message, onUndo: onUndo));

  // --- saving -------------------------------------------------------------

  void _change(MoodDraft next, {bool typing = false}) {
    setState(() => _draft = next);
    _noteShared();
    _typing?.cancel();
    if (typing) {
      _typing = Timer(_typingPause, _save);
    } else {
      _save();
    }
  }

  /// Writes the draft now, in order after any earlier write.
  void _save({bool rebuild = true}) {
    final draft = _draft;
    final home = _homeId;
    final me = _viewerId;
    final key = _dateKey;
    if (draft == null || home == null || me == null || key == null) return;
    if (draft.isBlank && !_exists) return;
    final now = DateTime.now().toUtc();
    final first = !_exists;
    _createdAt ??= now;
    _exists = true;
    final entry = draft.toEntry(
      homeId: home,
      memberId: me,
      dateKey: key,
      createdAt: _createdAt!,
      now: now,
    );
    _queue = _queue.then((_) async {
      try {
        await _writer.saveMoodEntry(entry, goodThings: draft.goodThings);
      } catch (_) {
        // Never log the entry: it is private.
      }
    });
    if (first) {
      unawaited(_queue.then((_) => syncMoodReminderFromWidget(ref)));
    }
    if (rebuild && mounted) setState(() {});
  }

  void _toggleShare(String partnerName) {
    final d = _draft;
    if (d == null || !d.hasLevel) return;
    final shared = !d.shared;
    _change(d.copyWith(shared: shared));
    _toast(
      shared ? 'Shared with $partnerName' : 'Only you',
      onUndo: () {
        final now = _draft;
        if (now == null || !mounted) return;
        _change(now.copyWith(shared: !shared));
      },
    );
  }

  /// Makes sure today's entry exists (so an attachment has an entry id).
  Future<String?> _ensureEntry() async {
    final d = _draft;
    final me = _viewerId;
    final key = _dateKey;
    if (d == null || me == null || key == null) return null;
    if (!_exists) {
      _exists = true;
      _createdAt ??= DateTime.now().toUtc();
      final home = _homeId!;
      final entry = d.toEntry(
        homeId: home,
        memberId: me,
        dateKey: key,
        createdAt: _createdAt!,
        now: DateTime.now().toUtc(),
      );
      _queue = _queue.then(
        (_) => _writer.saveMoodEntry(entry, goodThings: d.goodThings),
      );
      setState(() {});
    }
    await _queue;
    return moodEntryId(me, key);
  }

  // --- photo and voice ----------------------------------------------------

  Future<void> _addPhoto() async {
    final camera = await V3MoodPhotoSheet.show(context, shared: _sharedNow);
    if (camera == null || !mounted) return;
    List<int>? bytes;
    try {
      bytes = await _media.photo(camera: camera);
    } catch (_) {
      bytes = null;
    }
    if (bytes == null || !mounted) return;
    final home = _homeId;
    final entryId = await _ensureEntry();
    if (home == null || entryId == null) return;
    final db = ref.read(appDatabaseProvider);
    final old = await (db.select(
      db.localMoodAttachments,
    )..where((t) => t.entryId.equals(entryId) & t.kind.equals('photo'))).get();
    final id = generateCoveUuid();
    final rel = 'mood/$entryId/$id.enc';
    // Sealed before it touches the disk; with no key nothing is kept.
    if (!await _vault.write(homeId: home, rel: rel, bytes: bytes)) return;
    await db.transaction(() async {
      for (final o in old) {
        _removed[o.id] = o;
        _noteRemoved();
        await (db.delete(
          db.localMoodAttachments,
        )..where((t) => t.id.equals(o.id))).go();
      }
      await db
          .into(db.localMoodAttachments)
          .insert(
            LocalMoodAttachment(
              id: id,
              entryId: entryId,
              kind: 'photo',
              localPath: rel,
            ),
          );
    });
    _queueUp(entryId);
    if (mounted) _toast('Photo added');
  }

  Future<void> _addVoice() async {
    final me = _viewerId;
    final key = _dateKey;
    final home = _homeId;
    if (me == null || key == null || home == null) return;
    final entryId = moodEntryId(me, key);
    final id = generateCoveUuid();
    final rel = 'mood/$entryId/$id.enc';
    // The recorder writes to a scratch file; only the sealed copy is kept.
    final raw = await _vault.recorderFile(id);
    if (raw == null || !mounted) return;
    final done = await V3MoodVoiceSheet.show(
      context,
      media: _media,
      path: raw.path,
      shared: _sharedNow,
    );
    if (done != true || !mounted) {
      try {
        if (await raw.exists()) await raw.delete();
      } catch (_) {}
      return;
    }
    if (!await _vault.keepRecording(recorded: raw, homeId: home, rel: rel)) {
      return;
    }
    await _ensureEntry();
    final db = ref.read(appDatabaseProvider);
    final old = await (db.select(
      db.localMoodAttachments,
    )..where((t) => t.entryId.equals(entryId) & t.kind.equals('voice'))).get();
    await db.transaction(() async {
      for (final o in old) {
        _removed[o.id] = o;
        _noteRemoved();
        await (db.delete(
          db.localMoodAttachments,
        )..where((t) => t.id.equals(o.id))).go();
      }
      await db
          .into(db.localMoodAttachments)
          .insert(
            LocalMoodAttachment(
              id: id,
              entryId: entryId,
              kind: 'voice',
              localPath: rel,
            ),
          );
    });
    _queueUp(entryId);
    if (mounted) _toast('Voice note added');
  }

  Future<void> _removeAttachment(LocalMoodAttachment a) async {
    // Only the author removes or replaces their own attachment (`V3.18g`).
    final me = _viewerId;
    final key = _dateKey;
    if (me == null || key == null || a.entryId != moodEntryId(me, key)) return;
    final db = ref.read(appDatabaseProvider);
    if (_playing == a.id) {
      await _media.stopPlaying();
      _playing = null;
      await _vault.clearPlayback();
    }
    _removed[a.id] = a;
    _noteRemoved();
    await (db.delete(
      db.localMoodAttachments,
    )..where((t) => t.id.equals(a.id))).go();
    if (!mounted) return;
    _toast(
      a.kind == 'photo' ? 'Photo removed' : 'Voice note deleted',
      onUndo: () async {
        _removed.remove(a.id);
        await db.into(db.localMoodAttachments).insertOnConflictUpdate(a);
        _queueUp(a.entryId);
      },
    );
  }

  /// A shared day's attachment goes to the other phone (`V3.18g`); a "Just
  /// me" day queues nothing. Never waits for the network.
  void _queueUp(String entryId) {
    final uploads = ref.read(v3MoodFileUploadsProvider);
    if (uploads == null) return;
    unawaited(uploads.queueEntry(entryId).then((_) {}, onError: (_) {}));
  }

  Future<void> _togglePlay(LocalMoodAttachment a) async {
    if (_playing == a.id) {
      await _media.stopPlaying();
      await _vault.clearPlayback();
      if (mounted) setState(() => _playing = null);
      return;
    }
    final home = _homeId;
    if (home == null) return;
    setState(() => _playing = a.id);
    try {
      await _media.stopPlaying();
      await _vault.clearPlayback();
      final copy = await _vault.playbackCopy(homeId: home, rel: a.localPath);
      if (copy == null || !mounted || _playing != a.id) {
        if (mounted && _playing == a.id) setState(() => _playing = null);
        return;
      }
      await _media.play(copy.path);
    } catch (_) {
      if (mounted) setState(() => _playing = null);
    }
  }

  // --- navigation ---------------------------------------------------------

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.more) {
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.jumpTo(0);
        return;
      }
      if (nav.canPop()) {
        nav.maybePop();
      } else {
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    if (widget.onSelectNavPlace != null) return widget.onSelectNavPlace!(place);
    AppShell.maybeNavigateTo(context, switch (place) {
      V3NavPlace.home => 'home',
      V3NavPlace.money => 'money',
      V3NavPlace.time => 'day',
      V3NavPlace.more => 'more',
    });
  }

  Widget? _bottomBar(BuildContext context) {
    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return Semantics(
      sortKey: const OrdinalSortKey(20),
      container: true,
      explicitChildNodes: true,
      child: Builder(
        builder: (navContext) => V3Nav(
          selected: V3NavPlace.more,
          onSelect: (p) => _handleNavSelect(navContext, p),
          onAdd: () => V3AddFlow.show(
            navContext,
            anchor: ref.homeNow(),
          ),
        ),
      ),
    );
  }

  // --- build --------------------------------------------------------------

  /// Opens [day] as a sheet over Mood; today's own entry has the pencil.
  /// The check-in reloads after, so an edit made in the sheet shows here.
  Future<void> _openDay(DateTime day, DateTime today) async {
    if (_typing?.isActive ?? false) {
      _typing!.cancel();
      _save(rebuild: false);
    }
    await _queue;
    if (!mounted) return;
    await V3MoodDaySheet.show(context, day: day, today: today, canEdit: true);
    if (mounted) setState(() => _draft = null);
  }

  void _load(LocalMoodEntry? entry, List<LocalGoodThing> goods) {
    final d = entry == null
        ? const MoodDraft()
        : MoodDraft.fromEntry(entry, goods);
    _draft = d;
    _noteShared();
    _exists = entry != null;
    _createdAt = entry?.createdAt;
    _line.text = d.line;
    for (var i = 0; i < 3; i++) {
      _goods[i].text = d.goodThings[i];
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _buildPage(context);
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(
      key: _localToastHost,
      aboveNavBar: widget.hasBottomNav,
      child: page,
    );
  }

  Widget _buildPage(BuildContext context) {
    final people = ref.watch(v3MoodPeopleProvider);
    final now = ref.watch(homeClockNowProvider);
    final today = moodDay(now);
    final day = moodDay(widget.date ?? today);
    final readOnly = day.isBefore(today);
    final key = moodDateKey(day);
    _homeId = ref.watch(activeHomeIdProvider);
    _viewerId = people.viewerId;
    _dateKey = key;

    final entriesAsync = ref.watch(v3MoodEntriesProvider);
    final entries = entriesAsync.value;
    final entryId = moodEntryId(people.viewerId, key);
    final goodsAsync = ref.watch(v3MoodGoodThingsProvider(entryId));
    final attachments =
        ref.watch(v3MoodAttachmentsProvider(entryId)).value ?? const [];

    final mine = entries
        ?.where((e) => e.memberId == people.viewerId && e.date == key)
        .firstOrNull;
    if (entries != null && goodsAsync.hasValue && _draft == null) {
      _load(mine, goodsAsync.value!);
    }
    final draft = _draft;

    void back() => Navigator.of(context).maybePop();
    final bottomBar = _bottomBar(context);

    if (entries == null || draft == null) {
      return V3Scaffold(
        key: V3MoodPage.pageKey,
        controller: _scroll,
        hasBottomNav: widget.hasBottomNav,
        topPadding: _topPadding(context),
        bottomBar: bottomBar,
        header: V3PageHeader(
          title: 'Mood',
          onBack: back,
          backButtonKey: V3MoodPage.backKey,
        ),
        body: const SizedBox.shrink(),
      );
    }

    // V3.15f: whose week shows. Without a partner it is always yours.
    final view = people.hasPartner
        ? ref.watch(v3ViewProvider)
        : V3View.together;
    if (view == V3View.partner) {
      return _partnerView(
        context,
        people: people,
        entries: entries,
        day: day,
        today: readOnly ? day : today,
        bottomBar: bottomBar,
      );
    }

    final hasAny = entries.any((e) => e.memberId == people.viewerId);
    if (!readOnly && !_started && !hasAny && draft.isBlank) {
      return _dayOne(context, bottomBar);
    }
    final together = view == V3View.together;

    final partnerToday = people.hasPartner
        ? entries
              .where((e) => e.memberId == people.partnerId && e.date == key)
              .firstOrNull
        : null;
    // Your own view leaves Ancy's line and row out.
    final partnerLine = together
        ? moodPartnerLine(people.partnerName, partnerToday)
        : null;
    final week = buildMoodWeek(
      entries: entries,
      viewerId: people.viewerId,
      partnerId: together ? people.partnerId : null,
      today: readOnly ? day : today,
    );
    // A tie is never settled silently: "Mostly okay and good" (V3.8f).
    final mostly = moodMostlyLevels([
      for (final d in [...week.you, ...week.partner])
        if (d.level != null) d.level!,
    ]);

    Widget sorted(double order, Widget child) => Semantics(
      sortKey: OrdinalSortKey(order),
      container: true,
      explicitChildNodes: true,
      child: child,
    );

    final header = sorted(1, _header(people, view: view, day: day));

    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final large = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;

    final saved = _savedLine(draft, people, readOnly: readOnly);
    final howRow = large
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('HOW WAS TODAY?', style: caps),
              ),
              const SizedBox(height: V3Space.xs),
              saved,
            ],
          )
        : Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('HOW WAS TODAY?', style: caps),
                ),
              ),
              saved,
            ],
          );

    final control = V3MoodControl(
      level: draft.level,
      fine: draft.fine,
      onChanged: readOnly
          ? null
          : (l, f) => _change(draft.copyWith(level: l, fine: f)),
    );

    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final f in kMoodFeelings) ...[
            V3Chip(
              key: V3MoodPage.feelingKey(f),
              label: f,
              variant: V3ChipVariant.filter,
              selected: draft.feelings.contains(f),
              onSelected: readOnly
                  ? null
                  : (on) {
                      final d = _draft!;
                      final next = on
                          ? orderedMoodFeelings([...d.feelings, f])
                          : [
                              for (final x in d.feelings)
                                if (x != f) x,
                            ];
                      _change(d.copyWith(feelings: next));
                    },
            ),
            const SizedBox(width: V3Space.sm),
          ],
        ],
      ),
    );

    final line = _field(
      key: V3MoodPage.lineKey,
      controller: _line,
      hint: 'Start writing',
      label: 'Today in a line',
      readOnly: readOnly,
      onChanged: (v) => _change(_draft!.copyWith(line: v), typing: true),
      leading: null,
      trailing: readOnly
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconButton(
                  key: V3MoodPage.photoKey,
                  icon: V3IconKey.image,
                  label: 'Add a photo',
                  onTap: () => unawaited(_addPhoto()),
                ),
                _iconButton(
                  key: V3MoodPage.voiceKey,
                  icon: V3IconKey.mic,
                  label: 'Record a voice note',
                  onTap: () => unawaited(_addVoice()),
                ),
              ],
            ),
    );

    final mono = V3Text.monoSmall.copyWith(
      color: V3Colors.graphite,
      fontWeight: FontWeight.w400,
    );
    final goods = [
      for (var i = 0; i < 3; i++)
        _field(
          key: V3MoodPage.goodKey(i + 1),
          controller: _goods[i],
          hint: 'Add one',
          label: 'Good thing ${i + 1}',
          readOnly: readOnly,
          leading: SizedBox(
            width: V3Space.md,
            child: Text('${i + 1}', style: mono),
          ),
          onChanged: (v) {
            final g = [..._draft!.goodThings];
            g[i] = v;
            _change(_draft!.copyWith(goodThings: g), typing: true);
          },
        ),
    ];

    final todayShared = draft.shared && draft.hasLevel;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        sorted(2, howRow),
        const SizedBox(height: V3Space.md),
        sorted(3, control),
        sorted(4, chips),
        if (partnerLine != null) ...[
          const SizedBox(height: V3Space.sm),
          sorted(
            5,
            Row(
              key: V3MoodPage.partnerLineKey,
              children: [
                V3AvatarStack(
                  people: [people.partner!],
                  size: V3AvatarSize.s20,
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: Text(
                    partnerLine,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: V3Space.lg),
        sorted(
          6,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text('TODAY IN A LINE', style: caps),
              ),
              line,
              if (attachments.isNotEmpty) ...[
                const SizedBox(height: V3Space.sm),
                _attachments(attachments, readOnly: readOnly),
              ],
            ],
          ),
        ),
        const SizedBox(height: V3Space.lg),
        sorted(
          7,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text('THREE GOOD THINGS', style: caps),
              ),
              ...goods,
            ],
          ),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        sorted(
          8,
          V3Section(
            label: 'This week',
            trailing: mostly.isEmpty
                ? null
                : Text(
                    'Mostly ${moodMostlyWords(mostly).toLowerCase()}',
                    key: V3MoodPage.mostlyKey,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
          ),
        ),
        sorted(
          9,
          V3MoodWeekView(
            week: week,
            viewer: people.viewer,
            partner: together ? people.partner : null,
            // V3.14c: a day opens as a sheet over Mood, not as a page.
            onOpenDay: readOnly ? null : (d) => unawaited(_openDay(d, today)),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        sorted(
          10,
          Align(
            alignment: Alignment.centerRight,
            child: _link(
              key: V3MoodPage.insightsKey,
              label: 'Mood insights',
              onTap: () => unawaited(
                V3MoodInsightsPage.push(
                  context,
                  hasBottomNav: widget.hasBottomNav,
                  onSelectNavPlace: widget.onSelectNavPlace,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        sorted(
          11,
          Text(
            people.hasPartner
                ? moodFootLine(todayShared: todayShared)
                : moodFootLine(todayShared: false),
            key: V3MoodPage.footKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
      ],
    );

    return V3Scaffold(
      key: V3MoodPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: _topPadding(context),
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: header,
      body: body,
    );
  }

  /// "Mood", the date (Together) or "Saba's week" (a person's view), and
  /// the view pill where the two photos were (`V3.15f`, prototype `mdHome`).
  Widget _header(
    V3MoodPeople people, {
    required V3View view,
    required DateTime day,
  }) {
    final graphite = V3Text.small.copyWith(color: V3Colors.graphite);
    final sub = moodViewSub(
      view,
      viewerName: people.viewer.name,
      partnerName: people.partnerName,
    );
    return V3PageHeader(
      title: 'Mood',
      onBack: () => Navigator.of(context).maybePop(),
      backButtonKey: V3MoodPage.backKey,
      subtitleChild: sub == null
          ? V3InlineMonoText(text: formatDayMonth(day), proseStyle: graphite)
          : Text(sub, key: V3MoodPage.viewSubKey, style: graphite),
      trailing: people.hasPartner
          ? const V3ViewPill()
          : V3AvatarStack(people: [people.viewer], size: V3AvatarSize.s32),
    );
  }

  /// The partner's week, read only with no Add (`V3.15f`, change 36): their
  /// shared check-ins only, so a "Just me" day never shows here.
  // NO-FRAME: Mood in the partner's view. Built from the prototype's
  // `mdHome` (Ancy only: "Ancy hasn’t checked in yet." / "It shows here once
  // Ancy saves it.") on the check-in page's This week, Mood insights and foot.
  Widget _partnerView(
    BuildContext context, {
    required V3MoodPeople people,
    required List<LocalMoodEntry> entries,
    required DateTime day,
    required DateTime today,
    required Widget? bottomBar,
  }) {
    final name = people.partnerName;
    final graphite = V3Text.small.copyWith(color: V3Colors.graphite);
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final shared = [
      for (final e in entries)
        if (e.memberId == people.partnerId && e.isShared) e,
    ];
    final todayEntry = shared
        .where((e) => e.date == moodDateKey(today))
        .firstOrNull;
    final line = moodPartnerLine(name, todayEntry);
    final week = buildMoodWeek(
      entries: shared,
      viewerId: people.viewerId,
      partnerId: people.partnerId,
      today: today,
    );
    final mostly = moodMostlyLevels([
      for (final d in week.partner)
        if (d.level != null) d.level!,
    ]);
    Widget sorted(double order, Widget child) => Semantics(
      sortKey: OrdinalSortKey(order),
      container: true,
      explicitChildNodes: true,
      child: child,
    );

    final body = Column(
      key: V3MoodPage.partnerViewKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        sorted(
          2,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text('TODAY', style: caps)),
              const SizedBox(height: V3Space.sm),
              if (line != null)
                Row(
                  key: V3MoodPage.partnerLineKey,
                  children: [
                    V3AvatarStack(
                      people: [people.partner!],
                      size: V3AvatarSize.s20,
                    ),
                    const SizedBox(width: V3Space.sm),
                    Expanded(child: Text(line, style: graphite)),
                  ],
                )
              else ...[
                Text(
                  '$name hasn’t checked in yet.',
                  style: V3Text.secondary.copyWith(
                    color: V3Colors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: V3Space.xxs),
                Text('It shows here once $name saves it.', style: graphite),
              ],
              // `V3.18g`: their photo and voice note on a shared day, where
              // your own would be, read only (only the author removes it).
              if (todayEntry != null) _partnerAttachments(todayEntry.id),
            ],
          ),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        sorted(
          3,
          V3Section(
            label: 'This week',
            trailing: mostly.isEmpty
                ? null
                : Text(
                    'Mostly ${moodMostlyWords(mostly).toLowerCase()}',
                    key: V3MoodPage.mostlyKey,
                    style: graphite,
                  ),
          ),
        ),
        sorted(
          4,
          V3MoodWeekView(
            week: week,
            viewer: people.viewer,
            partner: people.partner,
            showViewer: false,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        sorted(
          5,
          Align(
            alignment: Alignment.centerRight,
            child: _link(
              key: V3MoodPage.insightsKey,
              label: 'Mood insights',
              onTap: () => unawaited(
                V3MoodInsightsPage.push(
                  context,
                  hasBottomNav: widget.hasBottomNav,
                  onSelectNavPlace: widget.onSelectNavPlace,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        sorted(
          6,
          Text(
            moodFootLine(todayShared: true),
            key: V3MoodPage.footKey,
            style: graphite,
          ),
        ),
      ],
    );

    return V3Scaffold(
      key: V3MoodPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: _topPadding(context),
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: sorted(
        1,
        _header(people, view: V3View.partner, day: day),
      ),
      body: body,
    );
  }

  Widget _partnerAttachments(String entryId) {
    final list =
        ref.watch(v3MoodAttachmentsProvider(entryId)).value ?? const [];
    // `V3.18i`: their photo or voice note still coming says "On its way".
    final coming = V3FileTransferLineFor(
      parentId: entryId,
      excludeFileIds: {for (final a in list) a.id},
      direction: FileTransferDirection.down,
    );
    if (list.isEmpty) return coming;
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_attachments(list, readOnly: true), coming],
      ),
    );
  }

  /// The back chevron's centre sits where the frame has it (y 75).
  double _topPadding(BuildContext context) =>
      V3Scaffold.topPaddingFor(context) - V3Space.gridGap;

  Widget _savedLine(
    MoodDraft draft,
    V3MoodPeople people, {
    required bool readOnly,
  }) {
    final small = V3Text.small.copyWith(color: V3Colors.graphite);
    if (!_exists && draft.isBlank) {
      return Text('Saves as you go', key: V3MoodPage.savedKey, style: small);
    }
    final shared = draft.shared && draft.hasLevel;
    final words = moodShareWords(
      shared: shared,
      partnerName: people.partnerName,
    );
    final canToggle = !readOnly && people.hasPartner && draft.hasLevel;
    // The ring sits outside the named node so the screen reader's box is
    // 48 tall too (V3.8l).
    final share = V3MinTapArea(
      child: Semantics(
        button: canToggle,
        label: shared
            ? 'Shared with ${people.partnerName}'
            : 'Only you can see this entry',
        hint: canToggle
            ? (shared ? 'Double tap to keep it to yourself' : null)
            : null,
        onTap: canToggle ? () => _toggleShare(people.partnerName) : null,
        excludeSemantics: true,
        child: GestureDetector(
          key: V3MoodPage.shareKey,
          behavior: HitTestBehavior.opaque,
          onTap: canToggle ? () => _toggleShare(people.partnerName) : null,
          child: Text(' · $words', style: small),
        ),
      ),
    );
    return Row(
      key: V3MoodPage.savedKey,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!readOnly) ...[
          V3Icons.of(
            V3IconKey.tick,
            size: V3Size.linkArrow,
            color: V3Colors.goodTextOnBg,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.xs),
          Text(
            'Saved',
            style: V3Text.small.copyWith(color: V3Colors.goodTextOnBg),
          ),
        ],
        Flexible(child: share),
      ],
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    required String label,
    required bool readOnly,
    required ValueChanged<String> onChanged,
    Widget? leading,
    Widget? trailing,
  }) => Container(
    // 44 (rule 6) where the frame's rows are 39 apart.
    constraints: const BoxConstraints(minHeight: V3Size.sectionHeight),
    decoration: const BoxDecoration(
      border: Border(
        bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
      ),
    ),
    child: Row(
      children: [
        // The number is in the field's name ("Good thing 1").
        if (leading != null) ExcludeSemantics(child: leading),
        Expanded(
          // 44 tall row (rule 6); the ring makes the target 48, and the
          // field is named by its label (V3.8l).
          child: V3MinTapArea(
            child: Semantics(
              label: label,
              child: TextField(
                key: key,
                controller: controller,
                readOnly: readOnly,
                onChanged: readOnly ? null : onChanged,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: V3Text.secondary.copyWith(color: V3Colors.ink),
                cursorColor: V3Colors.burnt,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  hintText: readOnly ? null : hint,
                  hintStyle: V3Text.secondary.copyWith(color: V3Colors.midText),
                  semanticCounterText: null,
                  labelText: null,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: V3Space.sheetTopPadding,
                  ),
                ),
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _iconButton({
    required Key key,
    required V3IconKey icon,
    required String label,
    required VoidCallback onTap,
  }) => V3MinTapArea(
    // 36 wide in the frame; the ring makes the target 48 (V3.8l).
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        key: key,
        onTap: onTap,
        radius: V3Size.minTapTarget / 2,
        child: SizedBox(
          width: V3Size.minTapTarget * 3 / 4,
          height: V3Size.minTapTarget,
          child: Center(
            child: V3Icons.of(
              icon,
              size: V3Size.navIcon,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _link({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) => V3MinTapArea(
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: V3Text.small.copyWith(color: V3Colors.graphite)),
            const SizedBox(width: V3Space.sm),
            V3Icons.of(
              V3IconKey.arrowRight,
              size: V3Size.linkArrow,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
          ],
        ),
      ),
    ),
  );

  /// The photo and voice note on the line (sent on a shared day, `V3.18g`).
  // NO-FRAME: Mood line attachments (a photo thumbnail and a voice note
  // play / delete pill), built from the chip and icon-button patterns.
  Widget _attachments(
    List<LocalMoodAttachment> list, {
    required bool readOnly,
  }) {
    final photo = list.where((a) => a.kind == 'photo').firstOrNull;
    final voice = list.where((a) => a.kind == 'voice').firstOrNull;
    return Wrap(
      spacing: V3Space.sm,
      runSpacing: V3Space.sm,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        if (photo != null)
          _withLine(
            photo,
            Row(
            key: V3MoodPage.photoAttachmentKey,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Thumb(attachment: photo, vault: _vault, homeId: _homeId ?? ''),
              if (!readOnly)
                _iconButton(
                  key: V3MoodPage.removePhotoKey,
                  icon: V3IconKey.close,
                  label: 'Remove the photo',
                  onTap: () => unawaited(_removeAttachment(photo)),
                ),
            ],
          ),
          ),
        if (voice != null)
          _withLine(
            voice,
            Row(
            key: V3MoodPage.voiceAttachmentKey,
            mainAxisSize: MainAxisSize.min,
            children: [
              V3Chip(
                key: V3MoodPage.playKey,
                label: _playing == voice.id ? 'Stop' : 'Play voice note',
                variant: V3ChipVariant.filter,
                selected: _playing == voice.id,
                onSelected: (_) => unawaited(_togglePlay(voice)),
              ),
              if (!readOnly)
                _iconButton(
                  key: V3MoodPage.deleteVoiceKey,
                  icon: V3IconKey.close,
                  label: 'Delete the voice note',
                  onTap: () => unawaited(_removeAttachment(voice)),
                ),
            ],
          ),
          ),
      ],
    );
  }

  /// [child] with the one small line of [a]'s trip under it (`V3.18i`):
  /// nothing when all is well. Each item is at least the tap size tall and
  /// the row is top-aligned, so a line never moves its neighbour.
  Widget _withLine(LocalMoodAttachment a, Widget child) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: child,
      ),
      V3FileTransferLineFor(parentId: a.entryId, fileIds: {a.id}),
    ],
  );

  // --- day one (486:36124) --------------------------------------------------

  Widget _dayOne(BuildContext context, Widget? bottomBar) {
    final reminder = ref.watch(v3MoodReminderProvider).value;
    return V3Scaffold(
      key: V3MoodPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.md,
      bottomBar: bottomBar,
      header: V3PageHeader(
        title: 'Mood',
        onBack: () => Navigator.of(context).maybePop(),
        backButtonKey: V3MoodPage.backKey,
      ),
      body: V3DayOneBody(
        key: V3MoodPage.dayOneKey,
        topGap: V3Space.md,
        picture: V3Art.mood,
        headline: 'How was today?',
        line: 'A face, a few words, three good things. Only you two see this.',
        steps: [
          // Change 35: the first step is "Add today's mood". It opens
          // today's check-in, as "Check in tonight" did.
          V3DayOneStep(
            key: V3MoodPage.checkInKey,
            title: 'Add today’s mood',
            subtitle: 'A face and a few words. It takes a minute.',
            onTap: () => setState(() => _started = true),
          ),
          V3DayOneStep(
            key: V3MoodPage.reminderKey,
            title: 'Set a reminder',
            subtitle: '9:30 PM works for most.',
            done: reminder != null,
            onTap: () => unawaited(_setReminder(reminder)),
          ),
        ],
      ),
    );
  }

  Future<void> _setReminder(int? before) async {
    await ref
        .read(v3MoodReminderProvider.notifier)
        .set(kMoodReminderDefaultMinutes);
    if (!mounted) return;
    _toast(
      'Reminder set',
      onUndo: () =>
          unawaited(ref.read(v3MoodReminderProvider.notifier).set(before)),
    );
  }
}

class _Thumb extends StatefulWidget {
  final LocalMoodAttachment attachment;
  final MoodFileVault vault;
  final String homeId;
  const _Thumb({
    required this.attachment,
    required this.vault,
    required this.homeId,
  });

  @override
  State<_Thumb> createState() => _ThumbState();
}

/// Decrypts the photo into memory once per attachment; never to disk.
class _ThumbState extends State<_Thumb> {
  late Future<Uint8List?> _bytes = _load();

  Future<Uint8List?> _load() => widget.vault.read(
    homeId: widget.homeId,
    rel: widget.attachment.localPath,
  );

  @override
  void didUpdateWidget(_Thumb old) {
    super.didUpdateWidget(old);
    if (old.attachment.id != widget.attachment.id ||
        old.attachment.localPath != widget.attachment.localPath) {
      _bytes = _load();
    }
  }

  /// The same loader while the bytes decrypt and while they decode (`V3.11f`).
  final GlobalKey _reveal = GlobalKey();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _bytes,
    builder: (context, snap) {
      final bytes = snap.data;
      final size = V3Size.minTapTarget;
      final placeholder = Container(
        width: size,
        height: size,
        decoration: CoveShape.decoration(
          V3Radius.iconPlate,
          color: V3Colors.mist,
          smoothing: V3Radius.smoothing,
        ),
        alignment: Alignment.center,
        child: V3Icons.of(
          V3IconKey.image,
          size: V3Size.navIcon,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      );
      Widget thumb(ImageProvider? image, {bool failed = false}) => CoveShape.clip(
        V3Radius.iconPlate,
        smoothing: V3Radius.smoothing,
        SizedBox(
          width: size,
          height: size,
          child: V3PhotoReveal(
            key: _reveal,
            image: image,
            failed: failed,
            failedChild: placeholder,
          ),
        ),
      );
      // Still decrypting: the calm loader in the thumbnail's box (V3.11f).
      if (snap.connectionState != ConnectionState.done) {
        return Semantics(image: true, label: 'Photo', child: thumb(null));
      }
      // No photo on this phone (missing or cannot open): nothing to open.
      if (bytes == null) {
        return Semantics(image: true, label: 'Photo', child: placeholder);
      }
      // V3.10f: a tap opens it full screen, from the same bytes in memory.
      void open() =>
          unawaited(V3PhotoViewerPage.push(context, pages: [() => _bytes]));
      return Semantics(
        image: true,
        button: true,
        label: 'Photo',
        onTap: open,
        excludeSemantics: true,
        child: GestureDetector(
          key: V3MoodPage.photoOpenKey,
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: thumb(ResizeImage(
            MemoryImage(bytes),
            width: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          )),
        ),
      );
    },
  );
}
