import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/app_shell.dart' show AppShell;
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/cove_sync_providers.dart'
    show appDatabaseProvider;
import '../../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../../add/v3_inline_mono_text.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, HomeNowWidgetRef;
import '../../privacy/share_providers.dart' show shareSwitchesProvider;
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
import 'mood_data.dart';
import 'mood_day_pick.dart';
import 'mood_insights.dart';
import 'mood_providers.dart';
import 'mood_reminder.dart';
import 'v3_mood_add_sheet.dart';
import 'v3_mood_day_sheet.dart';
import 'v3_mood_insights_page.dart';
import 'v3_mood_sheets.dart';
import 'v3_mood_widgets.dart';

/// Cove v3 **Mood** (`V3.8e`, `V3.19f`; Figma 692:43034, 692:43242,
/// 692:46342; day one 486:36124; prototype `wave7.js` `mdHome`).
///
/// - Opens on the week (entry 33): on top a white Today card ("How was
///   today?", one line, your partner's check-in, the burnt **Add today's
///   mood**), then This week, mostly; Day by day (tap a day); Felt most;
///   Stands out; Three good things.
/// - Add today's mood is a sheet ([V3MoodAddSheet]); nothing is written
///   until Save mood. Once saved, the card becomes a Today section with a
///   row for you and one for your partner.
/// - Under 3 check-ins this week (yours and your partner's shared ones,
///   PROPOSED 3) it opens on "Not enough yet" instead of the week.
/// - A day opens as a sheet ([V3MoodDaySheet]): yours today has Edit, which
///   ends with Delete today's mood; your partner's are read only.
/// - Sharing works as before (`V3.19g` changes it): a new day is "Just me";
///   the words after "Saved" switch it, with Undo.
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
  static const ValueKey<String> todayCardKey = ValueKey<String>(
    'v3_mood_today_card',
  );
  static const ValueKey<String> addKey = ValueKey<String>('v3_mood_add');
  static const ValueKey<String> todayKey = ValueKey<String>('v3_mood_today');
  static const ValueKey<String> savedKey = ValueKey<String>('v3_mood_saved');
  static const ValueKey<String> shareKey = ValueKey<String>('v3_mood_share');
  static const ValueKey<String> partnerLineKey = ValueKey<String>(
    'v3_mood_partner_line',
  );
  static const ValueKey<String> myRowKey = ValueKey<String>('v3_mood_my_row');
  static const ValueKey<String> partnerRowKey = ValueKey<String>(
    'v3_mood_partner_row',
  );
  static const ValueKey<String> notEnoughKey = ValueKey<String>(
    'v3_mood_not_enough',
  );
  static const ValueKey<String> notEnoughTitleKey = ValueKey<String>(
    'v3_mood_not_enough_title',
  );
  static const ValueKey<String> weekKey = ValueKey<String>('v3_mood_week_body');
  static const ValueKey<String> viewSubKey = ValueKey<String>(
    'v3_mood_view_sub',
  );
  static const ValueKey<String> partnerViewKey = ValueKey<String>(
    'v3_mood_partner_view',
  );

  /// The day control (V3.21e, PROPOSED 6, NO-FRAME).
  static const ValueKey<String> pickDayKey = ValueKey<String>(
    'v3_mood_pick_day',
  );

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3MoodPage({
    super.key,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3MoodPage(
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
      ),
    ),
  );

  @override
  ConsumerState<V3MoodPage> createState() => _V3MoodPageState();
}

/// "Two more check-ins and Cove shows how your week feels." (Figma
/// 692:46342); the number follows.
String moodNotEnoughLine(int checkIns) {
  final left = (kMoodInsightsMinCheckIns - checkIns).clamp(
    1,
    kMoodInsightsMinCheckIns,
  );
  const words = ['One', 'Two', 'Three'];
  return left == 1
      ? 'One more check-in and Cove shows how your week feels.'
      : '${words[left - 1]} more check-ins and Cove shows how your week feels.';
}

/// "Ancy checked in: Good, calm and grateful." (Figma 692:43034).
String moodCheckedInLine(String name, LocalMoodEntry e) {
  final feelings = orderedMoodFeelings(decodeMoodFeelings(e.feelingsJson));
  final level = moodLevelName(e.level);
  if (feelings.isEmpty) return '$name checked in: $level.';
  return '$name checked in: $level, '
      '${joinMoodWords([for (final f in feelings) f.toLowerCase()])}.';
}

class _V3MoodPageState extends ConsumerState<V3MoodPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();

  /// Files of a deleted day, kept until the page closes so Undo can bring
  /// the day back whole.
  final Map<String, LocalMoodAttachment> _removed = {};
  // Read when the page opens: `dispose` cleans with it, when `ref` can no
  // longer be used (V3.19j).
  late final MoreFilesRoot _filesRoot;

  @override
  void initState() {
    super.initState();
    _filesRoot = ref.read(v3MoodFilesRootProvider);
  }

  @override
  void dispose() {
    unawaited(_cleanRemoved());
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cleanRemoved() async {
    if (_removed.isEmpty) return;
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

  DateTime get _today => moodDay(ref.homeNow());

  // --- add, open, delete ----------------------------------------------------

  Future<void> _add([DateTime? day]) async {
    final shared = await V3MoodAddSheet.show(
      context,
      day: day ?? _today,
      onOpenDay: (d) => unawaited(_openPicked(d)),
    );
    if (shared == null || !mounted) return;
    // Entry 48 and prototype `ACT.mdSave`.
    _toast(
      shared
          ? MoodJustMeCopy.savedShared(
              ref.read(v3MoodPeopleProvider).partnerName,
            )
          : MoodJustMeCopy.savedJustMe,
    );
  }

  Future<void> _openDay(
    DateTime day, {
    required bool mine,
    bool editPast = false,
  }) => V3MoodDaySheet.show(
    context,
    day: day,
    today: _today,
    canEdit: true,
    mine: mine,
    editPast: editPast,
    onDelete: mine ? () => _delete(day) : null,
  );

  /// The day control (V3.21e): a day with your mood opens to update, any
  /// other day opens Add for that day.
  Future<void> _pickDay() async {
    final day = await pickMoodDay(context, ref, initial: _today);
    if (day == null || !mounted) return;
    await _openPicked(day);
  }

  Future<void> _openPicked(DateTime day) async {
    if (!mounted) return;
    if (moodHasMine(ref, day)) {
      await _openDay(day, mine: true, editPast: true);
    } else {
      await _add(day);
    }
  }

  /// Delete today's mood (prototype `SHEETS.delMood`): asks once, then the
  /// toast's Undo puts the day back with its good things and files.
  Future<bool> _delete(DateTime day) async {
    final people = ref.read(v3MoodPeopleProvider);
    final db = ref.read(appDatabaseProvider);
    final id = moodEntryId(people.viewerId, moodDateKey(day));
    final entry = await (db.select(
      db.localMoodEntries,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (entry == null || !mounted) return false;
    final goods = await (db.select(
      db.localGoodThings,
    )..where((t) => t.entryId.equals(id))).get();
    final files = await (db.select(
      db.localMoodAttachments,
    )..where((t) => t.entryId.equals(id))).get();
    if (!mounted) return false;
    final yes = await V3MoodDeleteConfirm.ask(
      context,
      levelName: moodLevelName(entry.level),
      hasVoice: files.any((a) => a.kind == 'voice'),
      shared: entry.isShared,
      partnerName: people.partnerName,
      today: moodDay(day) == _today,
    );
    if (!yes || !mounted) return false;
    final writer = ref.read(v3MoodWriterProvider);
    final uploads = ref.read(v3MoodFileUploadsProvider);
    try {
      await writer.deleteMoodEntry(id);
    } catch (_) {
      return false;
    }
    for (final a in files) {
      _removed[a.id] = a;
    }
    _toast(
      'Mood deleted',
      onUndo: () async {
        final text = ['', '', ''];
        for (final g in goods) {
          if (g.position >= 1 && g.position <= 3) text[g.position - 1] = g.body;
        }
        await writer.saveMoodEntry(entry, goodThings: text);
        for (final a in files) {
          _removed.remove(a.id);
          await db.into(db.localMoodAttachments).insertOnConflictUpdate(a);
        }
        if (uploads != null) {
          unawaited(uploads.queueEntry(id).then((_) {}, onError: (_) {}));
        }
      },
    );
    return true;
  }

  void _toggleShare(LocalMoodEntry entry, String partnerName) {
    final writer = ref.read(v3MoodWriterProvider);
    final db = ref.read(appDatabaseProvider);
    Future<void> set(bool shared) async {
      final goods = await (db.select(
        db.localGoodThings,
      )..where((t) => t.entryId.equals(entry.id))).get();
      final text = ['', '', ''];
      for (final g in goods) {
        if (g.position >= 1 && g.position <= 3) text[g.position - 1] = g.body;
      }
      final now = await (db.select(
        db.localMoodEntries,
      )..where((t) => t.id.equals(entry.id))).getSingleOrNull();
      if (now == null) return;
      try {
        await writer.saveMoodEntry(
          now.copyWith(isShared: shared && moodHasLevel(now.level)),
          goodThings: text,
        );
      } catch (_) {}
    }

    final shared = !entry.isShared;
    unawaited(set(shared));
    _toast(
      shared ? 'Shared with $partnerName' : 'Only you',
      onUndo: () => unawaited(set(!shared)),
    );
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
          onAdd: () => V3AddFlow.show(navContext, anchor: ref.homeNow()),
        ),
      ),
    );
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
    // Loads Privacy's Your mood before Add opens (`V3.20h`): the add sheet
    // starts a new day from it.
    ref.watch(shareSwitchesProvider.select((s) => s.mood));
    final people = ref.watch(v3MoodPeopleProvider);
    final today = moodDay(ref.watch(homeClockNowProvider));
    final key = moodDateKey(today);
    final entries = ref.watch(v3MoodEntriesProvider).value;
    final insights = ref.watch(v3MoodInsightsProvider).value;
    final bottomBar = _bottomBar(context);

    if (entries == null || insights == null) {
      return V3Scaffold(
        key: V3MoodPage.pageKey,
        controller: _scroll,
        hasBottomNav: widget.hasBottomNav,
        topPadding: _topPadding(context),
        bottomBar: bottomBar,
        header: V3PageHeader(
          title: 'Mood',
          onBack: () => Navigator.of(context).maybePop(),
          backButtonKey: V3MoodPage.backKey,
        ),
        body: const SizedBox.shrink(),
      );
    }

    // V3.15f: whose week shows. Without a partner it is always yours.
    final view = people.hasPartner
        ? ref.watch(v3ViewProvider)
        : V3View.together;
    final partnerView = view == V3View.partner;
    final mine = entries
        .where(
          (e) =>
              e.memberId == people.viewerId &&
              e.date == key &&
              moodHasLevel(e.level),
        )
        .firstOrNull;
    final theirs = people.hasPartner && view != V3View.viewer
        ? entries
              .where(
                (e) =>
                    e.memberId == people.partnerId &&
                    e.date == key &&
                    e.isShared &&
                    moodHasLevel(e.level),
              )
              .firstOrNull
        : null;

    final hasAnyMine = entries.any((e) => e.memberId == people.viewerId);
    final hasAnyTheirs = entries.any(
      (e) => e.memberId == people.partnerId && e.isShared,
    );
    if (!partnerView && !hasAnyMine && !hasAnyTheirs) {
      return _dayOne(context, bottomBar);
    }

    Widget sorted(double order, Widget child) => Semantics(
      sortKey: OrdinalSortKey(order),
      container: true,
      explicitChildNodes: true,
      child: child,
    );

    final enough = insights.enough;
    final Widget? todayPart;
    if (partnerView) {
      todayPart = _partnerToday(people, theirs);
    } else if (mine != null) {
      todayPart = _todaySection(people, mine, theirs);
    } else if (enough) {
      todayPart = _todayCard(people, theirs);
    } else {
      // Figma 692:46342: the Not enough yet card carries the button.
      todayPart = null;
    }
    final canAdd = !partnerView && mine == null;

    final body = Column(
      key: partnerView ? V3MoodPage.partnerViewKey : null,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (todayPart != null) sorted(2, todayPart),
        if (todayPart != null)
          SizedBox(height: enough ? V3Space.pickerSectionTop : V3Space.lg),
        sorted(
          3,
          enough
              ? V3MoodWeekInsights(
                  key: V3MoodPage.weekKey,
                  insights: insights,
                  people: people,
                  view: view,
                  onOpenDay: (d, {required mine}) =>
                      unawaited(_openDay(d, mine: mine)),
                )
              : _notEnough(insights.checkIns, canAdd: canAdd),
        ),
      ],
    );

    return V3Scaffold(
      key: V3MoodPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: _topPadding(context),
      headerGap: V3Space.md,
      bottomBar: bottomBar,
      header: sorted(
        1,
        _header(people, view: view, day: today, enough: enough),
      ),
      body: body,
    );
  }

  /// The white Today card before you check in (Figma 692:43034).
  Widget _todayCard(V3MoodPeople people, LocalMoodEntry? theirs) {
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return V3WidgetCard(
      key: V3MoodPage.todayCardKey,
      padding: const EdgeInsets.all(V3Space.pickerGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'TODAY',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
          const SizedBox(height: V3Space.navPadding),
          Text(
            'How was today?',
            style: V3Text.planTitle.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Text(
            'A face, a few words, three good things. It takes a minute.',
            style: graphite,
          ),
          if (theirs != null && people.partner != null) ...[
            const SizedBox(height: V3Space.xs),
            V3MinTapArea(
              child: Semantics(
                button: true,
                label: moodCheckedInLine(people.partnerName, theirs),
                excludeSemantics: true,
                onTap: () => unawaited(_openDay(_today, mine: false)),
                child: GestureDetector(
                  key: V3MoodPage.partnerLineKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(_openDay(_today, mine: false)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: V3Space.sheetTopPadding,
                    ),
                    child: Row(
                      children: [
                        V3AvatarStack(
                          people: [people.partner!],
                          size: V3AvatarSize.s20,
                        ),
                        const SizedBox(width: V3Space.sm),
                        Expanded(
                          child: Text(
                            moodCheckedInLine(people.partnerName, theirs),
                            style: V3Text.secondary.copyWith(
                              color: V3Colors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: V3Space.sm),
          V3Button.primary(
            key: V3MoodPage.addKey,
            label: 'Add today’s mood',
            expand: true,
            onPressed: () => unawaited(_add()),
          ),
        ],
      ),
    );
  }

  /// After saving: "Today" with "Saved · …" and a row each (692:43242).
  Widget _todaySection(
    V3MoodPeople people,
    LocalMoodEntry mine,
    LocalMoodEntry? theirs,
  ) {
    final small = V3Text.small.copyWith(color: V3Colors.graphite);
    final shared = mine.isShared;
    final words = moodShareWords(
      shared: shared,
      partnerName: people.partnerName,
    );
    final canToggle = people.hasPartner;
    final saved = V3MinTapArea(
      child: Semantics(
        button: canToggle,
        label:
            'Saved, ${shared ? 'shared with ${people.partnerName}' : 'only you can see this entry'}',
        hint: canToggle
            ? (shared
                  ? 'Double tap to keep it to yourself'
                  : 'Double tap to share it with ${people.partnerName}')
            : null,
        onTap: canToggle ? () => _toggleShare(mine, people.partnerName) : null,
        excludeSemantics: true,
        child: GestureDetector(
          key: V3MoodPage.shareKey,
          behavior: HitTestBehavior.opaque,
          onTap: canToggle
              ? () => _toggleShare(mine, people.partnerName)
              : null,
          child: Text('Saved · $words', key: V3MoodPage.savedKey, style: small),
        ),
      ),
    );
    return Column(
      key: V3MoodPage.todayKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Section(label: 'Today', trailing: saved),
        _dayRow(
          key: V3MoodPage.myRowKey,
          person: people.viewer,
          name: 'You',
          entry: mine,
          last: theirs == null,
          onTap: () => unawaited(_openDay(_today, mine: true)),
        ),
        if (theirs != null && people.partner != null)
          _dayRow(
            key: V3MoodPage.partnerRowKey,
            person: people.partner!,
            name: people.partnerName,
            entry: theirs,
            last: true,
            onTap: () => unawaited(_openDay(_today, mine: false)),
          ),
      ],
    );
  }

  /// Your partner's view (`V3.15f`, prototype `mdHome`, Ancy only): their
  /// shared day, read only, or that they have not checked in.
  // NO-FRAME: Mood in the partner's view ("Ancy hasn’t checked in yet." /
  // "It shows here once Ancy saves it." from the prototype).
  Widget _partnerToday(V3MoodPeople people, LocalMoodEntry? theirs) {
    final name = people.partnerName;
    if (theirs != null && people.partner != null) {
      return Column(
        key: V3MoodPage.todayKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(
            label: 'Today',
            trailing: Text(
              'From $name',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
          _dayRow(
            key: V3MoodPage.partnerRowKey,
            person: people.partner!,
            name: name,
            entry: theirs,
            last: true,
            onTap: () => unawaited(_openDay(_today, mine: false)),
          ),
        ],
      );
    }
    return V3WidgetCard(
      key: V3MoodPage.todayCardKey,
      padding: const EdgeInsets.all(V3Space.pickerGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'TODAY',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.navPadding),
          Text(
            '$name hasn’t checked in yet.',
            style: V3Text.planTitle.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Text(
            'It shows here once $name saves it.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }

  /// "You felt good", "Calm, Grateful · Voice note · “Walked Lyla…”" and the
  /// face (prototype `mdRow`).
  Widget _dayRow({
    required Key key,
    required V3AvatarPerson person,
    required String name,
    required LocalMoodEntry entry,
    required bool last,
    required VoidCallback onTap,
  }) {
    final files =
        ref.watch(v3MoodAttachmentsProvider(entry.id)).value ?? const [];
    final feelings = orderedMoodFeelings(
      decodeMoodFeelings(entry.feelingsJson),
    );
    final line = entry.line?.trim() ?? '';
    final short = line.length > 26 ? '${line.substring(0, 25).trim()}…' : line;
    final meta = [
      if (feelings.isNotEmpty) feelings.join(', '),
      if (files.any((a) => a.kind == 'voice')) 'Voice note',
      if (files.any((a) => a.kind == 'photo')) 'Photo',
      if (short.isNotEmpty) '“$short”',
    ].join(' · ');
    final title = '$name felt ${moodLevelName(entry.level).toLowerCase()}';
    return V3Row(
      key: key,
      title: title,
      subLine: meta.isEmpty ? null : meta,
      leading: V3AvatarStack(people: [person], size: V3AvatarSize.s32),
      // The whole row opens the day; the frame shows only the face.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: V3Size.avatar,
            height: V3Size.avatar,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: V3Colors.moodLevels[entry.level - 1],
            ),
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size.square(V3Size.avatar * 0.8),
              painter: V3MoodFacePainter(
                level: entry.level,
                color: V3Colors.paper,
              ),
            ),
          ),
        ],
      ),
      showSeparator: !last,
      onTap: onTap,
    );
  }

  /// Under 3 check-ins (Figma 692:46342, prototype `dv_moodFew`).
  Widget _notEnough(int checkIns, {required bool canAdd}) {
    final n = checkIns.clamp(0, kMoodInsightsMinCheckIns);
    return V3WidgetCard(
      key: V3MoodPage.notEnoughKey,
      padding: const EdgeInsets.all(V3Space.pickerGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'NOT ENOUGH YET',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
          const SizedBox(height: V3Space.navPadding),
          Text(
            moodNotEnoughLine(n),
            key: V3MoodPage.notEnoughTitleKey,
            style: V3Text.planTitle.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < kMoodInsightsMinCheckIns; i++) ...[
                  if (i > 0) const SizedBox(width: V3Space.navPadding),
                  Container(
                    width: V3Size.avatarSmall,
                    height: V3Space.navPadding,
                    decoration: CoveShape.decoration(
                      V3Space.navPadding / 2,
                      color: i < n ? V3Colors.ink : V3Colors.line,
                      smoothing: V3Radius.smoothing,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: V3Space.navPadding),
          V3InlineMonoText(
            text:
                '$n of $kMoodInsightsMinCheckIns · Insights start after '
                '$kMoodInsightsMinCheckIns check-ins.',
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          if (canAdd) ...[
            const SizedBox(height: V3Space.cardPadding),
            V3Button.primary(
              key: V3MoodPage.addKey,
              label: 'Add today’s mood',
              expand: true,
              onPressed: () => unawaited(_add()),
            ),
          ],
        ],
      ),
    );
  }

  /// "Mood", the date (Together) or "Saba's week" (a person's view), and
  /// the view pill where the two photos were (`V3.15f`, prototype `mdHome`).
  Widget _header(
    V3MoodPeople people, {
    required V3View view,
    required DateTime day,
    required bool enough,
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
          // Figma 692:43034 "Wed 21 Oct · this week"; 692:46342 "This week".
          ? V3InlineMonoText(
              text: enough ? '${formatDayMonth(day)} · this week' : 'This week',
              proseStyle: graphite,
            )
          : Text(sub, key: V3MoodPage.viewSubKey, style: graphite),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // PROPOSED 6, NO-FRAME (V3.21e): the day control. Not in your
          // partner's view: their days are read only.
          if (view != V3View.partner)
            V3HeaderIconButton(
              key: V3MoodPage.pickDayKey,
              semanticLabel: kMoodPickDayLabel,
              filled: false,
              onTap: () => unawaited(_pickDay()),
              icon: V3Icons.of(
                V3IconKey.calendar,
                size: V3Size.navIcon,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ),
          if (people.hasPartner)
            const V3ViewPill()
          else
            V3AvatarStack(people: [people.viewer], size: V3AvatarSize.s32),
        ],
      ),
    );
  }

  /// The back chevron's centre sits where the frame has it (y 75).
  double _topPadding(BuildContext context) =>
      V3Scaffold.topPaddingFor(context) - V3Space.gridGap;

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
            onTap: () => unawaited(_add()),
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
