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
import 'mood_data.dart';
import 'mood_providers.dart';
import 'v3_mood_widgets.dart';

/// One mood day as a short item sheet over Mood (V3.14c; Figma `692:43826`
/// "Cove · More · Mood · Today (view, Edit on top) · sheet", prototype
/// `wave7.js` `SCREENS.moodEntry`, `wave8.js` `IV.moodEntry`).
///
/// - **View:** "Today" (or the day), its date and who sees it, the face and
///   its word, the ruler, the feelings, the day in a line, the three good
///   things, your partner's shared day under yours today, and who can change
///   it. Read only.
/// - **Pencil:** only on your own entry for today (a past day stays read only,
///   V3.8e). It turns the sheet into the check-in form under
///   Cancel · Edit today · Save; Save writes the entry once and lands on the
///   view with "Saved changes". A photo or voice note is added on the Mood
///   page itself.
abstract final class V3MoodDaySheet {
  static const ValueKey<String> viewKey = ValueKey<String>('v3_mood_day_view');
  static const ValueKey<String> editKey = ValueKey<String>('v3_mood_day_edit');
  static const ValueKey<String> formKey = ValueKey<String>('v3_mood_day_form');
  static const ValueKey<String> lineKey = ValueKey<String>('v3_mood_day_line');
  static ValueKey<String> goodKey(int position) =>
      ValueKey<String>('v3_mood_day_good_$position');
  static ValueKey<String> feelingKey(String f) =>
      ValueKey<String>('v3_mood_day_feeling_$f');

  static V3ItemPage page({
    required DateTime day,
    required DateTime today,
    required bool canEdit,
  }) {
    final isToday = moodDay(day) == moodDay(today);
    final title = isToday ? 'Today' : formatDayMonth(day);
    return V3ItemPage(
      id: 'mood:${moodDateKey(day)}',
      name: title,
      editTitle: isToday ? 'Edit today' : 'Edit $title',
      editKey: editKey,
      view: (_) => V3MoodDayView(day: moodDay(day)),
      edit: canEdit && isToday
          ? (_, form) => _V3MoodDayForm(day: moodDay(day), form: form)
          : null,
    );
  }

  /// Opens [day] over Mood. The pencil shows only when [canEdit] and [day]
  /// is today.
  static Future<void> show(
    BuildContext context, {
    required DateTime day,
    required DateTime today,
    required bool canEdit,
  }) =>
      V3ItemSheet.open(
        context,
        page(day: day, today: today, canEdit: canEdit),
      );
}

/// The read-only day (692:44041).
class V3MoodDayView extends ConsumerWidget {
  final DateTime day;

  const V3MoodDayView({super.key, required this.day});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(v3MoodPeopleProvider);
    final today = moodDay(ref.watch(homeClockNowProvider));
    final key = moodDateKey(day);
    final isToday = day == today;
    final entries = ref.watch(v3MoodEntriesProvider).value ?? const [];
    final mine = entries
        .where((e) => e.memberId == people.viewerId && e.date == key)
        .firstOrNull;
    final goods =
        ref
            .watch(v3MoodGoodThingsProvider(moodEntryId(people.viewerId, key)))
            .value ??
        const <LocalGoodThing>[];
    final partnerDay = isToday && people.hasPartner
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

    if (mine == null) {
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

    final shared = mine.isShared && moodHasLevel(mine.level);
    final feelings = orderedMoodFeelings(decodeMoodFeelings(mine.feelingsJson));
    final goodLines = [
      for (final g in [...goods]..sort((a, b) => a.position - b.position))
        if (g.body.trim().isNotEmpty) g.body.trim(),
    ];
    final line = mine.line?.trim() ?? '';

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
                    text:
                        '$dateText · ${moodShareWords(shared: shared, partnerName: people.partnerName)}',
                    proseStyle: V3Text.small.copyWith(
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
            V3AvatarStack(people: [people.viewer], size: V3AvatarSize.s32),
          ],
        ),
        if (moodHasLevel(mine.level)) ...[
          const SizedBox(height: V3Space.lg),
          _Hero(level: mine.level),
          const SizedBox(height: V3Space.cardPadding),
          V3MoodRuler(fine: mine.fine),
        ],
        if (feelings.isNotEmpty) ...[
          const SizedBox(height: V3Space.cardPadding),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [
              for (final f in feelings) _FeelingPill(f),
            ],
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
        const SizedBox(height: V3Space.lg),
        Semantics(
          header: true,
          child: Text('THREE GOOD THINGS', style: caps),
        ),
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
          shared
              // Figma 692:44140.
              ? 'Only you two see this. ${people.partnerName} can’t change it.'
              : moodFootLine(todayShared: false),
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
    final feelings = orderedMoodFeelings(decodeMoodFeelings(entry.feelingsJson));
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

/// The check-in form inside the day's sheet (prototype `SHEETS.addMood` in
/// edit mode). Saves once, on the bar's Save.
// NO-FRAME: no Figma frame for Edit today; the fields and their order follow
// the Mood page's check-in, under the item sheet's bar.
class _V3MoodDayForm extends ConsumerStatefulWidget {
  final DateTime day;
  final V3ItemForm form;

  const _V3MoodDayForm({required this.day, required this.form});

  @override
  ConsumerState<_V3MoodDayForm> createState() => _V3MoodDayFormState();
}

class _V3MoodDayFormState extends ConsumerState<_V3MoodDayForm> {
  final TextEditingController _line = TextEditingController();
  final List<TextEditingController> _goods = List.generate(
    3,
    (_) => TextEditingController(),
  );
  MoodDraft? _initial;
  MoodDraft? _draft;
  LocalMoodEntry? _entry;
  bool _saving = false;

  @override
  void dispose() {
    _line.dispose();
    for (final c in _goods) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _changed {
    final a = _initial, b = _draft;
    if (a == null || b == null) return false;
    return a.level != b.level ||
        a.fine != b.fine ||
        a.line != b.line ||
        a.feelings.join('|') != b.feelings.join('|') ||
        a.goodThings.join('|') != b.goodThings.join('|');
  }

  Future<void> _save() async {
    final draft = _draft;
    final entry = _entry;
    final home = ref.read(activeHomeIdProvider);
    if (draft == null || entry == null || home == null || _saving) return;
    _saving = true;
    final row = draft.toEntry(
      homeId: home,
      memberId: entry.memberId,
      dateKey: entry.date,
      createdAt: entry.createdAt,
      now: DateTime.now().toUtc(),
    );
    try {
      await ref
          .read(v3MoodWriterProvider)
          .saveMoodEntry(row, goodThings: draft.goodThings);
    } catch (_) {
      // Never log the entry: it is private.
      _saving = false;
      return;
    }
    if (!mounted) return;
    widget.form.toastHost?.show(
      const CoveToastEntry(message: 'Saved changes'),
    );
    widget.form.saved();
  }

  void _set(MoodDraft next) => setState(() => _draft = next);

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    required String label,
    required ValueChanged<String> onChanged,
    Widget? leading,
  }) => Container(
    constraints: const BoxConstraints(minHeight: V3Size.sectionHeight),
    decoration: const BoxDecoration(
      border: Border(
        bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
      ),
    ),
    child: Row(
      children: [
        if (leading != null) ExcludeSemantics(child: leading),
        Expanded(
          child: V3MinTapArea(
            child: Semantics(
              label: label,
              child: TextField(
                key: key,
                controller: controller,
                onChanged: onChanged,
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
                  hintText: hint,
                  hintStyle: V3Text.secondary.copyWith(color: V3Colors.midText),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: V3Space.sheetTopPadding,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3MoodPeopleProvider);
    final key = moodDateKey(widget.day);
    final entries = ref.watch(v3MoodEntriesProvider).value;
    final goodsAsync = ref.watch(
      v3MoodGoodThingsProvider(moodEntryId(people.viewerId, key)),
    );
    if (_draft == null && entries != null && goodsAsync.hasValue) {
      _entry = entries
          .where((e) => e.memberId == people.viewerId && e.date == key)
          .firstOrNull;
      final d = _entry == null
          ? const MoodDraft()
          : MoodDraft.fromEntry(_entry!, goodsAsync.value!);
      _initial = d;
      _draft = d;
      _line.text = d.line;
      for (var i = 0; i < 3; i++) {
        _goods[i].text = d.goodThings[i];
      }
    }
    final draft = _draft;
    widget.form.isChanged = () => _changed;
    widget.form.setSave(draft == null || _entry == null ? null : _save);
    if (draft == null) return const SizedBox.shrink();

    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final shared = draft.shared && draft.hasLevel;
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
                ? '${people.partnerName} sees the change right away.'
                : 'Only you see this day.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pickerGap),
          V3MoodControl(
            level: draft.level,
            fine: draft.fine,
            onChanged: (l, f) => _set(draft.copyWith(level: l, fine: f)),
          ),
          const SizedBox(height: V3Space.cardPadding),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [
              for (final f in kMoodFeelings)
                V3Chip(
                  key: V3MoodDaySheet.feelingKey(f),
                  label: f,
                  variant: V3ChipVariant.filter,
                  selected: draft.feelings.contains(f),
                  onSelected: (on) => _set(
                    draft.copyWith(
                      feelings: on
                          ? orderedMoodFeelings([...draft.feelings, f])
                          : [
                              for (final x in draft.feelings)
                                if (x != f) x,
                            ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.lg),
          Semantics(
            header: true,
            child: Text('TODAY IN A LINE', style: caps),
          ),
          _field(
            key: V3MoodDaySheet.lineKey,
            controller: _line,
            hint: 'Start writing',
            label: 'Today in a line',
            onChanged: (v) => _set(_draft!.copyWith(line: v)),
          ),
          const SizedBox(height: V3Space.lg),
          Semantics(
            header: true,
            child: Text('THREE GOOD THINGS', style: caps),
          ),
          for (var i = 0; i < 3; i++)
            _field(
              key: V3MoodDaySheet.goodKey(i + 1),
              controller: _goods[i],
              hint: 'Add one',
              label: 'Good thing ${i + 1}',
              leading: SizedBox(
                width: V3Space.md,
                child: Text(
                  '${i + 1}',
                  style: V3Text.monoSmall.copyWith(
                    color: V3Colors.graphite,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              onChanged: (v) {
                final g = [..._draft!.goodThings];
                g[i] = v;
                _set(_draft!.copyWith(goodThings: g));
              },
            ),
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
