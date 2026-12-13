import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../home/home_headline.dart' show homeClockNowProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/habits/habits_data.dart' show formatDayMonth;
import '../../widgets/v3_widgets.dart';
import '../files/file_transfer_line.dart';
import '../files/file_transfers.dart' show FileTransferDirection;
import 'mood_data.dart';
import 'mood_form.dart';
import 'mood_providers.dart';
import 'v3_mood_widgets.dart';

/// One mood day as a short item sheet over Mood (V3.14c, `V3.19f`; Figma
/// `692:43826` "Cove · More · Mood · Today (view, Edit on top) · sheet",
/// prototype `wave7.js` `SCREENS.moodEntry`).
///
/// - **View:** "Today" (or the day), its date and who sees it, the face and
///   its word, the ruler, the feelings, the day in a line, the photo and the
///   voice note, the three good things, your partner's shared day under yours
///   today, and who can change it.
/// - **Yours, today:** Edit on top turns the sheet into the check-in form
///   (the same form as Add today's mood) under Cancel · Edit today · Save,
///   and the form ends with **Delete today's mood**. A past day stays read
///   only (V3.8e) unless opened through the day control ([editPast],
///   V3.21e), where it has the same Edit.
/// - **Your partner's day** is read only: no Edit.
abstract final class V3MoodDaySheet {
  static const ValueKey<String> viewKey = ValueKey<String>('v3_mood_day_view');
  static const ValueKey<String> editKey = ValueKey<String>('v3_mood_day_edit');
  static const ValueKey<String> formKey = ValueKey<String>('v3_mood_day_form');
  static const ValueKey<String> deleteKey = ValueKey<String>(
    'v3_mood_day_delete',
  );

  static V3ItemPage page({
    required DateTime day,
    required DateTime today,
    required bool canEdit,
    bool mine = true,
    bool editPast = false,
    Future<bool> Function()? onDelete,
  }) {
    final isToday = moodDay(day) == moodDay(today);
    final title = isToday ? 'Today' : formatDayMonth(day);
    return V3ItemPage(
      id: 'mood:${mine ? 'mine' : 'partner'}:${moodDateKey(day)}',
      name: title,
      editTitle: isToday ? 'Edit today' : 'Edit $title',
      editKey: editKey,
      view: (_) => V3MoodDayView(day: moodDay(day), mine: mine),
      edit: mine && canEdit && (isToday || editPast)
          ? (_, form) => _V3MoodDayForm(
              day: moodDay(day),
              isToday: isToday,
              form: form,
              onDelete: onDelete,
            )
          : null,
    );
  }

  /// Opens [day] over Mood: yours ([mine]) or your partner's (read only).
  /// Edit shows only when [canEdit], [mine] and [day] is today, or a past
  /// day with [editPast] (the day control, V3.21e).
  static Future<void> show(
    BuildContext context, {
    required DateTime day,
    required DateTime today,
    required bool canEdit,
    bool mine = true,
    bool editPast = false,
    Future<bool> Function()? onDelete,
  }) => V3ItemSheet.open(
    context,
    page(
      day: day,
      today: today,
      canEdit: canEdit,
      mine: mine,
      editPast: editPast,
      onDelete: onDelete,
    ),
  );
}

/// The read-only day (692:43826).
class V3MoodDayView extends ConsumerWidget {
  static const ValueKey<String> voiceKey = ValueKey<String>(
    'v3_mood_day_voice',
  );
  static const ValueKey<String> photoKey = ValueKey<String>(
    'v3_mood_day_photo',
  );

  final DateTime day;

  /// Your day, or your partner's shared one.
  final bool mine;

  const V3MoodDayView({super.key, required this.day, this.mine = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(v3MoodPeopleProvider);
    final today = moodDay(ref.watch(homeClockNowProvider));
    final key = moodDateKey(day);
    final isToday = day == today;
    final entries = ref.watch(v3MoodEntriesProvider).value ?? const [];
    final memberId = mine ? people.viewerId : people.partnerId;
    final entry = entries
        .where(
          (e) =>
              e.memberId == memberId &&
              e.date == key &&
              (mine || (e.isShared && moodHasLevel(e.level))),
        )
        .firstOrNull;
    final entryId = moodEntryId(memberId ?? '', key);
    final goods =
        ref.watch(v3MoodGoodThingsProvider(entryId)).value ??
        const <LocalGoodThing>[];
    final attachments =
        ref.watch(v3MoodAttachmentsProvider(entryId)).value ??
        const <LocalMoodAttachment>[];
    final partnerDay = mine && isToday && people.hasPartner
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

    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final title = isToday ? 'Today' : formatDayMonth(day);
    final dateText = formatDayMonth(day);
    final person = mine ? people.viewer : people.partner;

    if (entry == null) {
      return Column(
        key: V3MoodDaySheet.viewKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          // Prototype wave7.js SCREENS.moodEntry, an empty day.
          Text(
            'Nothing saved for this day.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      );
    }

    final shared = entry.isShared && moodHasLevel(entry.level);
    final feelings = orderedMoodFeelings(
      decodeMoodFeelings(entry.feelingsJson),
    );
    final goodLines = [
      for (final g in [...goods]..sort((a, b) => a.position - b.position))
        if (g.body.trim().isNotEmpty) g.body.trim(),
    ];
    final line = entry.line?.trim() ?? '';
    final photo = attachments.where((a) => a.kind == 'photo').firstOrNull;
    final voice = attachments.where((a) => a.kind == 'voice').firstOrNull;
    final home = ref.watch(activeHomeIdProvider) ?? '';
    // NO-FRAME (PROPOSED, V3.19f): the partner's day, read only. Words from
    // the prototype `SCREENS.moodEntry`: "<date> · Ancy’s, read only".
    final sub = mine
        ? '$dateText · ${moodShareWords(shared: shared, partnerName: people.partnerName)}'
        : '$dateText · ${people.partnerName}’s, read only';

    return Column(
      key: V3MoodDaySheet.viewKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: sub,
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
            if (person != null)
              V3AvatarStack(people: [person], size: V3AvatarSize.s32),
          ],
        ),
        if (moodHasLevel(entry.level)) ...[
          const SizedBox(height: V3Space.lg),
          _Hero(level: entry.level),
          const SizedBox(height: V3Space.cardPadding),
          V3MoodRuler(fine: entry.fine),
        ],
        if (feelings.isNotEmpty) ...[
          const SizedBox(height: V3Space.cardPadding),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [for (final f in feelings) _FeelingPill(f)],
          ),
        ],
        const SizedBox(height: V3Space.lg),
        Semantics(
          header: true,
          child: Text(
            (isToday ? 'Today in a line' : 'The day in a line').toUpperCase(),
            style: caps,
          ),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          line.isEmpty ? 'No line this day.' : line,
          style: V3Text.secondary.copyWith(
            color: line.isEmpty ? V3Colors.midText : V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        const ColoredBox(
          color: V3Colors.line,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        // `V3.18i`: each file says how its trip went, under it; theirs still
        // coming says "On its way".
        if (photo != null) ...[
          const SizedBox(height: V3Space.gridGap),
          Align(
            alignment: Alignment.centerLeft,
            child: V3MinTapArea(
              key: V3MoodDayView.photoKey,
              child: V3MoodPhotoThumb(
                attachment: photo,
                vault: ref.read(v3MoodFileVaultProvider),
                homeId: home,
              ),
            ),
          ),
          V3FileTransferLineFor(parentId: entry.id, fileIds: {photo.id}),
        ],
        if (voice != null) ...[
          const SizedBox(height: V3Space.gridGap),
          V3MoodVoiceNote(key: V3MoodDayView.voiceKey, saved: voice),
          V3FileTransferLineFor(parentId: entry.id, fileIds: {voice.id}),
        ],
        if (!mine)
          V3FileTransferLineFor(
            parentId: entry.id,
            excludeFileIds: {for (final a in attachments) a.id},
            direction: FileTransferDirection.down,
          ),
        const SizedBox(height: V3Space.lg),
        Semantics(header: true, child: Text('THREE GOOD THINGS', style: caps)),
        const SizedBox(height: V3Space.xs),
        if (goodLines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: V3Space.sheetTopPadding,
            ),
            child: Text(
              'None added.',
              style: V3Text.small.copyWith(color: V3Colors.midText),
            ),
          )
        else
          for (var i = 0; i < goodLines.length; i++)
            Container(
              constraints: const BoxConstraints(
                minHeight: V3Size.sectionHeight,
              ),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: V3Colors.line,
                    width: V3Size.hairline,
                  ),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  SizedBox(
                    width: V3Space.md,
                    child: Text(
                      '${i + 1}',
                      style: V3Text.monoSmall.copyWith(
                        color: V3Colors.graphite,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      goodLines[i],
                      style: V3Text.secondary.copyWith(color: V3Colors.ink),
                    ),
                  ),
                ],
              ),
            ),
        if (partnerDay != null && people.partner != null) ...[
          const SizedBox(height: V3Space.pageMargin),
          _PartnerRow(person: people.partner!, entry: partnerDay),
        ],
        const SizedBox(height: V3Space.cardPadding),
        Text(
          !mine
              // Prototype `SCREENS.moodEntry`.
              ? 'Only ${people.partnerName} can change this.'
              : shared
              // Figma 692:44140.
              ? 'Only you two see this. ${people.partnerName} can’t change it.'
              // Entry 48.
              : MoodJustMeCopy.on,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  final int level;
  const _Hero({required this.level});

  @override
  Widget build(BuildContext context) => Semantics(
    label: moodLevelName(level),
    excludeSemantics: true,
    child: Wrap(
      spacing: V3Space.cardPadding,
      runSpacing: V3Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          moodLevelName(level),
          style: V3Text.pageTitle.copyWith(
            color: V3Colors.ink,
            fontSize: V3Text.monoHero.fontSize,
            height: V3Text.monoHero.height,
          ),
        ),
        _FaceDot(level: level, size: V3MoodControl.faceSize),
      ],
    ),
  );
}

class _FaceDot extends StatelessWidget {
  final int level;
  final double size;
  const _FaceDot({required this.level, required this.size});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: V3Colors.moodLevels[level - 1],
    ),
    alignment: Alignment.center,
    child: CustomPaint(
      size: Size.square(size / 2),
      painter: V3MoodFacePainter(level: level, color: V3Colors.paper),
    ),
  );
}

class _PartnerRow extends StatelessWidget {
  final V3AvatarPerson person;
  final LocalMoodEntry entry;
  const _PartnerRow({required this.person, required this.entry});

  @override
  Widget build(BuildContext context) {
    final feelings = orderedMoodFeelings(
      decodeMoodFeelings(entry.feelingsJson),
    );
    final line = entry.line?.trim() ?? '';
    final meta = [
      if (feelings.isNotEmpty) feelings.join(', '),
      if (line.isNotEmpty) '“$line”',
    ].join(' · ');
    final title =
        '${person.name} felt ${moodLevelName(entry.level).toLowerCase()}';
    return Semantics(
      container: true,
      label: meta.isEmpty ? title : '$title. $meta',
      excludeSemantics: true,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Row(
          children: [
            V3AvatarStack(people: [person], size: V3AvatarSize.s32),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V3Text.small.copyWith(color: V3Colors.graphite),
                    ),
                ],
              ),
            ),
            const SizedBox(width: V3Space.gridGap),
            _FaceDot(level: entry.level, size: V3Size.avatarMedium),
          ],
        ),
      ),
    );
  }
}

/// Edit today inside the day's sheet: the same form as Add today's mood
/// (prototype `SHEETS.addMood` in edit mode), saved once by the bar's Save,
/// ending with **Delete today's mood** (entry 33).
class _V3MoodDayForm extends ConsumerStatefulWidget {
  final DateTime day;
  final bool isToday;
  final V3ItemForm form;
  final Future<bool> Function()? onDelete;

  const _V3MoodDayForm({
    required this.day,
    required this.isToday,
    required this.form,
    this.onDelete,
  });

  @override
  ConsumerState<_V3MoodDayForm> createState() => _V3MoodDayFormState();
}

class _V3MoodDayFormState extends ConsumerState<_V3MoodDayForm> {
  MoodFormController? _c;
  LocalMoodEntry? _entry;
  bool _saving = false;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c?.removeListener(_changed);
    _c?.discard();
    _c?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = _c;
    final entry = _entry;
    if (c == null || entry == null || _saving) return;
    _saving = true;
    final ok = await saveMoodForm(
      ref,
      c,
      memberId: entry.memberId,
      dateKey: entry.date,
      createdAt: entry.createdAt,
    );
    _saving = false;
    if (!ok || !mounted) return;
    widget.form.toastHost?.show(const CoveToastEntry(message: 'Saved changes'));
    widget.form.saved();
  }

  Future<void> _delete() async {
    final onDelete = widget.onDelete;
    if (onDelete == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (await onDelete() && mounted) widget.form.closeSheet();
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3MoodPeopleProvider);
    final key = moodDateKey(widget.day);
    final entryId = moodEntryId(people.viewerId, key);
    final entries = ref.watch(v3MoodEntriesProvider).value;
    final goodsAsync = ref.watch(v3MoodGoodThingsProvider(entryId));
    final filesAsync = ref.watch(v3MoodAttachmentsProvider(entryId));
    if (_c == null &&
        entries != null &&
        goodsAsync.hasValue &&
        filesAsync.hasValue) {
      _entry = entries
          .where((e) => e.memberId == people.viewerId && e.date == key)
          .firstOrNull;
      final files = filesAsync.value!;
      _c = MoodFormController(
        initial: _entry == null
            ? const MoodDraft()
            : MoodDraft.fromEntry(_entry!, goodsAsync.value!),
        savedPhoto: files.where((a) => a.kind == 'photo').firstOrNull,
        savedVoice: files.where((a) => a.kind == 'voice').firstOrNull,
      )..addListener(_changed);
    }
    final c = _c;
    widget.form.isChanged = () => c?.changed ?? false;
    widget.form.setSave(c == null || _entry == null ? null : _save);
    if (c == null) return const SizedBox.shrink();

    final shared = c.draft.shared && c.draft.hasLevel;
    return Padding(
      key: V3MoodDaySheet.formKey,
      padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            // Prototype SHEETS.addMood (edit) and entry 48.
            shared
                ? MoodJustMeCopy.editLine(people.partnerName)
                : MoodJustMeCopy.on,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pickerGap),
          V3MoodForm(controller: c, shared: shared),
          // V3.19g item 3: Edit keeps the day's setting; the switch changes
          // it on Save (withdrawn, or shared with its files).
          if (people.hasPartner) ...[
            const SizedBox(height: V3Space.pageMargin),
            V3MoodJustMeRow(
              on: !c.draft.shared,
              partnerName: people.partnerName,
              onChanged: (on) => c.draft = c.draft.copyWith(shared: !on),
            ),
          ],
          if (widget.onDelete != null && _entry != null) ...[
            const SizedBox(height: V3Space.lg),
            V3DeleteLink(
              buttonKey: V3MoodDaySheet.deleteKey,
              // PROPOSED (V3.21e): a past day's words.
              label: widget.isToday
                  ? 'Delete today’s mood'
                  : 'Delete this day’s mood',
              onPressed: () => unawaited(_delete()),
            ),
          ],
        ],
      ),
    );
  }
}

/// A feeling in the read-only view: an ink pill (692:43826), not a dimmed
/// disabled chip.
class _FeelingPill extends StatelessWidget {
  const _FeelingPill(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: CoveShape.decoration(
      V3Radius.chip,
      color: V3Colors.ink,
      smoothing: V3Radius.smoothing,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: V3Space.cardPadding,
          vertical: V3Space.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: V3Text.pill.copyWith(
                color: V3Colors.paper,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
