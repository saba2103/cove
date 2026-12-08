import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_avatar_stack.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_picker.dart';
import 'picker_maths.dart';

// The pickers of who and which (change 61, kept by 63, Goal changed by 67;
// Figma "Pickers (from the developer)" `692:45435`: Who `692:45833`, Who puts
// in `692:45854`, Which fund `692:45908`, Goal `692:45934`, Pause a habit
// `692:45967`, Move a plan `692:46070`, Add to what's there? `692:45621`;
// prototype `wave10.js` `P3.who`, `fund`, `goal`, `pause`, `move`, and
// `wave9.js` `addto`). Each option says what the pick means; one tap picks
// and closes, except Pause, which previews and keeps on Done.

/// Who a pick is for: you, your partner, or both of you.
enum V3WhoPick { you, partner, both }

// ------------------------------------------------------------ Face tiles

/// One face tile: the photo (two for Both), the name and one line under it.
class _Face {
  final V3WhoPick value;
  final List<V3AvatarPerson> people;
  final String name;
  final String? sub;
  final String? amount;
  final bool each;
  const _Face(
    this.value,
    this.people,
    this.name, {
    this.sub,
    this.amount,
    this.each = false,
  });
}

/// Three face tiles in a row (change 61): 44 photos, the pick white with a
/// 1.5 ink outline. A tap picks and closes.
class V3FaceTiles extends StatelessWidget {
  static ValueKey<String> tileKey(V3WhoPick w) =>
      ValueKey<String>('v3_picker_face_${w.name}');

  final List<_Face> _faces;
  final V3WhoPick picked;

  const V3FaceTiles._(this._faces, this.picked);

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _faces.length; i++) ...[
          if (i > 0) const SizedBox(width: V3Space.sm),
          Expanded(child: _tile(context, _faces[i])),
        ],
      ],
    ),
  );

  Widget _tile(BuildContext context, _Face f) {
    final on = f.value == picked;
    void pick() => Navigator.of(context).pop(V3Picked<V3WhoPick>(f.value));
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
      side: BorderSide(
        color: on ? V3Colors.ink : V3Colors.line,
        width: on ? V3Size.iconStroke : V3Size.hairline,
      ),
    );
    final sub = f.amount != null
        ? '${f.amount}${f.each ? ' each' : ''}'
        : f.sub;
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: f.name,
      value: sub,
      excludeSemantics: true,
      onTap: pick,
      child: Material(
        color: on ? V3Colors.paper : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: tileKey(f.value),
          customBorder: shape,
          onTap: pick,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              V3Space.navPadding,
              V3Space.md,
              V3Space.navPadding,
              V3Space.gridGap,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3AvatarStack(
                  people: f.people,
                  size: V3AvatarSize.s44,
                  overlap: V3Space.md,
                  ringColor: null,
                ),
                const SizedBox(height: V3Space.sm),
                Text(
                  f.name,
                  textAlign: TextAlign.center,
                  style: V3Text.pill.copyWith(color: V3Colors.ink),
                ),
                const SizedBox(height: V3Space.xxs),
                if (f.amount != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: f.amount,
                          style: V3Text.monoSmall.copyWith(
                            color: V3Colors.ink,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        if (f.each)
                          TextSpan(
                            text: ' each',
                            style: V3Text.small.copyWith(
                              color: V3Colors.graphite,
                            ),
                          ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  )
                else if (f.sub != null)
                  Text(
                    f.sub!,
                    textAlign: TextAlign.center,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Who (change 61): Saba, Ancy, Both, with "You", "Your partner" and
/// "Together" under the names. Used by Plan.
Future<V3WhoPick?> showV3WhoPicker(
  BuildContext context, {
  required V3WhoPick current,
  required V3AvatarPerson you,
  required V3AvatarPerson partner,
  String? foot,
}) async {
  final r = await V3Picker.show<V3WhoPick>(
    context,
    builder: (c) => v3WhoPicker(
      c,
      current: current,
      you: you,
      partner: partner,
      foot: foot,
    ),
  );
  return r?.value;
}

/// The picker [showV3WhoPicker] shows, built for a pop-up or a golden.
Widget v3WhoPicker(
  BuildContext context, {
  required V3WhoPick current,
  required V3AvatarPerson you,
  required V3AvatarPerson partner,
  String? foot,
}) {
  return V3Picker(
    label: 'Who',
    rule: false,
    foot: foot,
    chooser: V3FaceTiles._([
      _Face(V3WhoPick.you, [you], you.name, sub: 'You'),
      _Face(V3WhoPick.partner, [partner], partner.name, sub: 'Your partner'),
      _Face(V3WhoPick.both, [you, partner], 'Both', sub: 'Together'),
    ], current),
  );
}

/// Who puts in (change 61): You, Ancy, Both, each with their share of
/// [amount]: all of it for one of you, half each for Both (decision n13:
/// 50-50 only). [monthly] adds "a month" to the line (a SIP).
Future<V3WhoPick?> showV3WhoPutsInPicker(
  BuildContext context, {
  required V3WhoPick current,
  required V3AvatarPerson you,
  required V3AvatarPerson partner,
  num? amount,
  bool monthly = false,
}) async {
  final r = await V3Picker.show<V3WhoPick>(
    context,
    builder: (c) => v3WhoPutsInPicker(
      c,
      current: current,
      you: you,
      partner: partner,
      amount: amount,
      monthly: monthly,
    ),
  );
  return r?.value;
}

/// The picker [showV3WhoPutsInPicker] shows, built for a pop-up or a golden.
Widget v3WhoPutsInPicker(
  BuildContext context, {
  required V3WhoPick current,
  required V3AvatarPerson you,
  required V3AvatarPerson partner,
  num? amount,
  bool monthly = false,
}) {
  final has = amount != null && amount > 0;
  String money(num v) => formatCoveAmount(v, symbol: '₹');
  return V3Picker(
    label: 'Who puts in',
    // NO-FRAME: a one-time saving says "Of ₹15,000." (no "a month").
    line: has ? 'Of ${money(amount)}${monthly ? ' a month' : ''}.' : null,
    rule: false,
    chooser: V3FaceTiles._([
      _Face(V3WhoPick.you, [you], 'You', amount: has ? money(amount) : null),
      _Face(
        V3WhoPick.partner,
        [partner],
        partner.name,
        amount: has ? money(amount) : null,
      ),
      _Face(
        V3WhoPick.both,
        [you, partner],
        'Both',
        amount: has ? money(pickerHalfShare(amount)) : null,
        each: true,
      ),
    ], current),
  );
}

/// Half of [amount], to the paisa (Both puts in half each).
num pickerHalfShare(num amount) => (amount * 100 / 2).round() / 100;

// -------------------------------------------------------------- Tall rows

/// A row with a line under its name (Which fund, Goal, Move, Add to what's
/// there?): the name Medium 17 (Bold when picked), an optional value on the
/// right in 13 graphite (digits mono), an optional [below] (the Goal strip,
/// a line), and the check on the picked row.
class V3PickerTallRow extends StatelessWidget {
  final String name;
  final String? right;
  final List<Widget> below;
  final String semantics;
  final bool picked;
  final bool first;
  final bool chevron;
  final VoidCallback onTap;

  const V3PickerTallRow({
    super.key,
    required this.name,
    this.right,
    this.below = const [],
    required this.semantics,
    required this.picked,
    required this.first,
    this.chevron = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nameStyle = V3Text.rowTitle.copyWith(
      color: V3Colors.ink,
      fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
    );
    final rightProse = V3Text.small.copyWith(
      color: picked ? V3Colors.ink : V3Colors.graphite,
    );
    final rightMono = V3Text.monoSmall.copyWith(
      color: picked ? V3Colors.ink : V3Colors.graphite,
      fontWeight: FontWeight.w400,
    );
    return Semantics(
      button: true,
      selected: chevron ? null : picked,
      inMutuallyExclusiveGroup: !chevron,
      label: semantics,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: V3PickerRows.rowKey(name),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: V3PickerRows.minRowHeight,
          ),
          padding: const EdgeInsets.symmetric(vertical: V3Space.md),
          decoration: first
              ? null
              : const BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: V3Colors.line,
                      width: V3Size.hairline,
                    ),
                  ),
                ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: V3Space.sm,
                      children: [
                        Text(name, style: nameStyle),
                        if (right != null)
                          V3InlineMonoText(
                            text: right!,
                            proseStyle: rightProse,
                            monoStyle: rightMono,
                          ),
                      ],
                    ),
                    ...below,
                  ],
                ),
              ),
              const SizedBox(width: V3Space.gridGap),
              SizedBox(
                width: V3Space.pickerGap,
                child: chevron
                    ? const V3Icon(
                        icon: V3IconKey.chevronRight,
                        size: V3Space.pickerGap,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      )
                    : picked
                    ? const V3Icon(
                        icon: V3IconKey.check,
                        size: V3Space.pickerGap,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 13 line under a tall row's name.
Widget _subLine(String text, {Color color = V3Colors.graphite, Key? key}) =>
    Padding(
      padding: const EdgeInsets.only(top: V3Space.navPadding),
      child: V3InlineMonoText(
        key: key,
        text: text,
        proseStyle: V3Text.small.copyWith(color: color),
        monoStyle: V3Text.monoSmall.copyWith(
          color: color,
          fontWeight: FontWeight.w400,
        ),
      ),
    );

// ------------------------------------------------------------ Which fund

/// What Which fund gives back: a fund from the list, or [typeNew] to type a
/// new name.
class V3FundPick {
  final String? name;
  const V3FundPick(this.name);
  bool get typeNew => name == null;
}

/// Which fund (change 61): the funds already in Cove, each with one line on
/// what it is, then "+ New" to type another. Only the name; Cove never
/// connects to a fund house.
Future<V3FundPick?> showV3FundPicker(
  BuildContext context, {
  required List<String> funds,
  required String? current,
}) async {
  final r = await V3Picker.show<V3FundPick>(
    context,
    builder: (c) => v3FundPicker(c, funds: funds, current: current),
  );
  return r?.value;
}

/// The picker [showV3FundPicker] shows, built for a pop-up or a golden.
Widget v3FundPicker(
  BuildContext ctx, {
  required List<String> funds,
  required String? current,
}) {
  return V3Picker(
    label: 'Which fund',
    foot: 'Only the name. Cove never connects to your fund house.',
    chooser: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < funds.length; i++)
          _fundRow(ctx, funds[i], current, first: i == 0),
        // NO-FRAME: the frame lists four funds; a name not yet in Cove is
        // typed from "+ New" (the form's existing words for a new kind).
        V3PickerTallRow(
          name: '+ New',
          semantics: 'New fund name',
          picked: false,
          first: funds.isEmpty,
          chevron: true,
          onTap: () => Navigator.of(ctx).pop(const V3Picked(V3FundPick(null))),
        ),
      ],
    ),
  );
}

Widget _fundRow(
  BuildContext context,
  String fund,
  String? current, {
  required bool first,
}) {
  final kind = pickerFundKindLine(fund);
  return V3PickerTallRow(
    name: fund,
    below: [if (kind != null) _subLine(kind)],
    semantics: kind == null ? fund : '$fund, $kind',
    picked: fund == current,
    first: first,
    onTap: () => Navigator.of(context).pop(V3Picked(V3FundPick(fund))),
  );
}

// ------------------------------------------------------------------ Goal

/// One goal in the Goal picker: how far along it is and when it is done.
class V3GoalOption {
  final String id;
  final String name;
  final num putIn;
  final num target;

  /// `Done by May 2027` (green) when money is in, else `Starts 25 Nov`.
  final String? when;
  final bool started;

  const V3GoalOption({
    required this.id,
    required this.name,
    required this.putIn,
    required this.target,
    this.when,
    this.started = true,
  });

  /// The strip's share, at least a sliver so an empty goal still shows one.
  double get share {
    if (target <= 0) return 0;
    final s = (putIn / target).clamp(0.0, 1.0).toDouble();
    return s < 0.02 ? 0.02 : s;
  }
}

/// What Goal gives back: a goal id, No goal (`id == null`), or + New goal.
class V3GoalPick {
  final String? id;
  final bool newGoal;
  const V3GoalPick(this.id) : newGoal = false;
  const V3GoalPick.create() : id = null, newGoal = true;
}

/// The Goal picker's green 3 px strip (change 67).
class V3GoalStrip extends StatelessWidget {
  static ValueKey<String> fillKey(String id) =>
      ValueKey<String>('v3_picker_goal_strip_$id');
  final String id;
  final double share;
  const V3GoalStrip({super.key, required this.id, required this.share});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: V3Space.sm),
    child: ClipPath.shape(
      shape: const StadiumBorder(),
      child: SizedBox(
        height: V3Size.pickerStrip,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: V3Colors.line)),
            FractionallySizedBox(
              widthFactor: share,
              heightFactor: 1,
              child: ColoredBox(key: fillKey(id), color: V3Colors.good),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Goal (changes 61 and 67): each goal with "₹1.8L of ₹3L", a green strip
/// and "Done by May 2027" in green or "Starts 25 Nov" in graphite; then No
/// goal. With [canCreate], "+ New goal" closes the list.
Future<V3GoalPick?> showV3GoalPicker(
  BuildContext context, {
  required List<V3GoalOption> goals,
  required String? current,
  bool canCreate = false,
}) async {
  final r = await V3Picker.show<V3GoalPick>(
    context,
    builder: (c) =>
        v3GoalPicker(c, goals: goals, current: current, canCreate: canCreate),
  );
  return r?.value;
}

/// The picker [showV3GoalPicker] shows, built for a pop-up or a golden.
Widget v3GoalPicker(
  BuildContext ctx, {
  required List<V3GoalOption> goals,
  required String? current,
  bool canCreate = false,
}) {
  String short(num v) => formatCoveAmount(v, compact: true, symbol: '₹');
  return V3Picker(
    label: 'Goal',
    chooser: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < goals.length; i++)
          V3PickerTallRow(
            name: goals[i].name,
            right: '${short(goals[i].putIn)} of ${short(goals[i].target)}',
            below: [
              V3GoalStrip(id: goals[i].id, share: goals[i].share),
              if (goals[i].when != null)
                _subLine(
                  goals[i].when!,
                  key: ValueKey<String>('v3_picker_goal_when_${goals[i].id}'),
                  color: goals[i].started
                      ? V3Colors.goodText
                      : V3Colors.graphite,
                ),
            ],
            semantics: [
              goals[i].name,
              '${short(goals[i].putIn)} of ${short(goals[i].target)}',
              ?goals[i].when,
            ].join(', '),
            picked: goals[i].id == current,
            first: i == 0,
            onTap: () =>
                Navigator.of(ctx).pop(V3Picked(V3GoalPick(goals[i].id))),
          ),
        V3PickerTallRow(
          name: 'No goal',
          semantics: 'No goal',
          picked: current == null,
          first: goals.isEmpty,
          onTap: () => Navigator.of(ctx).pop(const V3Picked(V3GoalPick(null))),
        ),
        if (canCreate)
          // NO-FRAME: the form's "+ New goal" chip, kept as the last row.
          V3PickerTallRow(
            name: '+ New goal',
            semantics: 'Add new goal',
            picked: false,
            first: false,
            chevron: true,
            onTap: () =>
                Navigator.of(ctx).pop(const V3Picked(V3GoalPick.create())),
          ),
      ],
    ),
  );
}

// ------------------------------------------------- Add to what's there?

/// Add to what's there? (Bring in, a kind already in Cove; prototype
/// `PK.addto`): Add to it or Keep it separate, each with a line. Resolves
/// to true for Add to it, false for Keep it separate.
Future<bool?> showV3AddToWhatsTherePicker(
  BuildContext context, {
  required String kind,
  required num worth,
  required num putIn,
}) async {
  final r = await V3Picker.show<bool>(
    context,
    builder: (c) =>
        v3AddToWhatsTherePicker(c, kind: kind, worth: worth, putIn: putIn),
  );
  return r?.value;
}

/// The picker [showV3AddToWhatsTherePicker] shows, built for a pop-up or a golden.
Widget v3AddToWhatsTherePicker(
  BuildContext ctx, {
  required String kind,
  required num worth,
  required num putIn,
}) {
  String full(num v) => formatCoveAmount(v, symbol: '₹');
  Widget row(BuildContext ctx, bool add, {required bool first}) {
    final name = add ? 'Add to it' : 'Keep it separate';
    final line = add
        ? 'Put in and worth go up by what you bring in'
        : 'A second $kind row, with its own name';
    return V3PickerTallRow(
      name: name,
      below: [_subLine(line)],
      semantics: '$name, $line',
      picked: add,
      first: first,
      onTap: () => Navigator.of(ctx).pop(V3Picked<bool>(add)),
    );
  }

  return V3Picker(
    label: 'You already have $kind',
    hero: const V3PickerHero.word('Add to what’s there?'),
    line: 'Worth ${full(worth)} now, put in ${full(putIn)}.',
    chooser: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row(ctx, true, first: true), row(ctx, false, first: false)],
    ),
  );
}

// ------------------------------------------------------------ Move a plan

/// One way to move a plan, with its real time and who is free then.
class V3MoveOption {
  final PickerMove move;
  final DateTime day;
  final int start;

  /// `Both free`, or who is busy with what: `Ancy has Call with Amma`.
  final String who;
  final bool free;

  const V3MoveOption({
    required this.move,
    required this.day,
    required this.start,
    required this.who,
    required this.free,
  });
}

/// What Move a plan gives back: an option, or null for Pick a day and time.
class V3MovePick {
  final V3MoveOption? option;
  const V3MovePick(this.option);
}

/// Move a plan (change 61): the plan's name, "Now Wed 21 Oct, 7:30 PM. Ancy
/// gets told once you pick.", each way with its real time and who is free
/// (in words, green ink with a tick or burnt), then Pick a day and time.
/// Nothing is written or sent until a row is tapped.
Future<V3MovePick?> showV3MovePicker(
  BuildContext context, {
  required String name,
  required DateTime day,
  required int start,
  required List<V3MoveOption> options,
  String? tells,
}) async {
  final r = await V3Picker.show<V3MovePick>(
    context,
    builder: (c) => v3MovePicker(
      c,
      name: name,
      day: day,
      start: start,
      options: options,
      tells: tells,
    ),
  );
  return r?.value;
}

/// The picker [showV3MovePicker] shows, built for a pop-up or a golden.
Widget v3MovePicker(
  BuildContext ctx, {
  required String name,
  required DateTime day,
  required int start,
  required List<V3MoveOption> options,
  String? tells,
}) {
  return V3Picker(
    label: 'Move it to',
    hero: V3PickerHero.word(name),
    line: pickerMoveLine(day, start, tells: tells),
    chooser: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++)
          _moveRow(ctx, options[i], first: i == 0),
        V3PickerTallRow(
          name: 'Pick a day and time',
          semantics: 'Pick a day and time',
          picked: false,
          first: options.isEmpty,
          chevron: true,
          onTap: () => Navigator.of(ctx).pop(const V3Picked(V3MovePick(null))),
        ),
      ],
    ),
  );
}

Widget _moveRow(BuildContext context, V3MoveOption o, {required bool first}) {
  final name = pickerMoveName(o.move);
  final when = pickerMoveWhen(o.day, o.start);
  final color = o.free ? V3Colors.goodText : V3Colors.burnt;
  return V3PickerTallRow(
    name: name,
    right: when,
    below: [
      Padding(
        padding: const EdgeInsets.only(top: V3Space.navPadding),
        child: Row(
          key: ValueKey<String>('v3_picker_move_who_${o.move.name}'),
          children: [
            if (o.free) ...[
              V3Icon(
                icon: V3IconKey.check,
                size: V3Space.gridGap,
                color: color,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: V3Space.xs),
            ],
            Flexible(
              child: Text(o.who, style: V3Text.small.copyWith(color: color)),
            ),
          ],
        ),
      ),
    ],
    semantics: '$name, $when, ${o.who}',
    picked: false,
    first: first,
    onTap: () => Navigator.of(context).pop(V3Picked(V3MovePick(o))),
  );
}

// ----------------------------------------------------------- Pause a habit

/// Pause a habit (change 61): the one picker besides Time that previews and
/// keeps on Done. The hero reads "Back on Sat 24 Oct"; a four-way switch,
/// the next 15 days as squares (today outlined in burnt, the paused days
/// hatched, the day it's back outlined in ink), and Pick a date. Resolves
/// to the day the habit is back.
Future<DateTime?> showV3PausePicker(
  BuildContext context, {
  required DateTime today,
  required Future<DateTime?> Function(BuildContext context, DateTime back)
  pickDate,
}) async {
  final r = await V3Picker.show<DateTime>(
    context,
    builder: (_) => V3PausePicker(today: today, pickDate: pickDate),
  );
  return r?.value;
}

class V3PausePicker extends StatefulWidget {
  static const ValueKey<String> doneKey = ValueKey<String>(
    'v3_picker_pause_done',
  );
  static const ValueKey<String> pickDateKey = ValueKey<String>(
    'v3_picker_pause_pick_date',
  );
  static ValueKey<String> lengthKey(int days) =>
      ValueKey<String>('v3_picker_pause_$days');
  static ValueKey<String> dayKey(int i) =>
      ValueKey<String>('v3_picker_pause_day_$i');

  final DateTime today;
  final Future<DateTime?> Function(BuildContext context, DateTime back)
  pickDate;

  const V3PausePicker({super.key, required this.today, required this.pickDate});

  @override
  State<V3PausePicker> createState() => _V3PausePickerState();
}

class _V3PausePickerState extends State<V3PausePicker> {
  late DateTime _today = DateTime.utc(
    widget.today.year,
    widget.today.month,
    widget.today.day,
  );
  int? _days = 3;
  DateTime? _picked;

  DateTime get _back => _picked ?? _today.add(Duration(days: _days!));
  int get _off => _back.difference(_today).inDays;

  Future<void> _pickDate() async {
    final d = await widget.pickDate(context, _back);
    if (d == null || !mounted) return;
    final day = DateTime.utc(d.year, d.month, d.day);
    if (!day.isAfter(_today)) return;
    setState(() {
      _picked = day;
      _days = kPickerPauseDays.contains(_off) ? _off : null;
      if (_days != null) _picked = null;
    });
  }

  @override
  void didUpdateWidget(covariant V3PausePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _today = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
  }

  @override
  Widget build(BuildContext context) => V3Picker(
    label: 'Pause for',
    hero: V3PickerHero.word(pickerPauseHero(_back)),
    line: 'The streak waits. Rest days aren’t used.',
    rule: false,
    chooser: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _switch(),
        const SizedBox(height: V3Space.md),
        _strip(),
        const SizedBox(height: V3Space.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Today, ${pickerWeekdayDayMonth(_today)}',
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ),
            const SizedBox(width: V3Space.sm),
            Flexible(
              child: Text(
                'Two weeks on',
                textAlign: TextAlign.right,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: 'Pick a date',
            excludeSemantics: true,
            onTap: _pickDate,
            child: InkWell(
              key: V3PausePicker.pickDateKey,
              onTap: _pickDate,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pick a date',
                      style: V3Text.secondary.copyWith(color: V3Colors.ink),
                    ),
                    const SizedBox(width: V3Space.xs),
                    const V3Icon(
                      icon: V3IconKey.chevronRight,
                      size: V3Space.md,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        V3Button.primary(
          key: V3PausePicker.doneKey,
          label: 'Done',
          expand: true,
          onPressed: () => Navigator.of(context).pop(V3Picked<DateTime>(_back)),
        ),
      ],
    ),
  );

  /// 1 day | 3 days | 1 week | 2 weeks on a white pill, the pick in ink.
  /// Each segment is 36 tall inside a 44 pill; its tap area is 48 tall.
  Widget _switch() {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final cells = [
      for (final d in kPickerPauseDays)
        _segment(d, pickerPauseName(d), _days == d),
    ];
    // Large text: two rows of two, each on its own pill.
    if (scale > 1.35) {
      return Column(
        children: [
          for (var r = 0; r < 2; r++)
            _pill(
              Row(
                children: [
                  Expanded(child: cells[r * 2]),
                  const SizedBox(width: V3Space.xs),
                  Expanded(child: cells[r * 2 + 1]),
                ],
              ),
            ),
        ],
      );
    }
    return _pill(
      Row(
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) const SizedBox(width: V3Space.xs),
            Expanded(child: cells[i]),
          ],
        ],
      ),
    );
  }

  Widget _pill(Widget row) => Stack(
    children: [
      Positioned.fill(
        top: (V3Size.minTapTarget - V3Size.chipHeight) / 2 - V3Space.xs,
        bottom: (V3Size.minTapTarget - V3Size.chipHeight) / 2 - V3Space.xs,
        child: DecoratedBox(
          decoration: CoveShape.decoration(
            V3Radius.toast,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
        child: row,
      ),
    ],
  );

  Widget _segment(int days, String label, bool on) {
    void pick() => setState(() {
      _days = days;
      _picked = null;
    });
    final style = V3Text.pill.copyWith(
      color: on ? V3Colors.paper : V3Colors.ink,
    );
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      onTap: pick,
      child: GestureDetector(
        key: V3PausePicker.lengthKey(days),
        behavior: HitTestBehavior.opaque,
        onTap: pick,
        child: SizedBox(
          height: V3Size.minTapTarget,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: on ? V3Colors.ink : null,
                shape: const StadiumBorder(),
              ),
              child: SizedBox(
                height: V3Size.chipHeight,
                width: double.infinity,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: V3InlineMonoText(
                      text: label,
                      textAlign: TextAlign.center,
                      proseStyle: style,
                      monoStyle: style.copyWith(
                        fontFamily: V3Text.monoFamily,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The next 15 days as squares.
  Widget _strip() {
    final off = _off;
    return Semantics(
      label:
          'Paused for ${off == 1 ? '1 day' : '$off days'}, back on '
          '${pickerWeekdayDayMonth(_back)}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < kPickerPauseStripDays; i++) ...[
            if (i > 0) const SizedBox(width: V3Size.pickerStrip),
            Expanded(child: _day(i, off)),
          ],
        ],
      ),
    );
  }

  Widget _day(int i, int off) {
    final today = i == 0;
    final back = i == off;
    final paused = i < off;
    final Color? edge = back
        ? V3Colors.ink
        : today
        ? V3Colors.burnt
        : null;
    final date = _today.add(Duration(days: i));
    return Column(
      key: V3PausePicker.dayKey(i),
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: CoveShape.decoration(
              V3Radius.pauseDay,
              color: paused ? null : V3Colors.paper,
              smoothing: V3Radius.smoothing,
              side: edge == null
                  ? BorderSide.none
                  : BorderSide(color: edge, width: V3Size.iconStroke),
            ),
            child: paused
                ? CustomPaint(painter: _HatchPainter(today: today))
                : null,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        SizedBox(
          height: V3Text.monoSmall.fontSize! * 1.3,
          child: today || back
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${date.day}',
                    style: V3Text.monoSmall.copyWith(
                      color: back ? V3Colors.ink : V3Colors.burnt,
                      fontWeight: back ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

/// Paused days: ghost lines at 135° on paper (prototype `.pk3-strip .off`).
class _HatchPainter extends CustomPainter {
  final bool today;
  const _HatchPainter({required this.today});

  @override
  void paint(Canvas canvas, Size size) {
    final shape = CoveShape.border(
      V3Radius.pauseDay,
      smoothing: V3Radius.smoothing,
    );
    final path = shape.getOuterPath(Offset.zero & size);
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(Offset.zero & size, Paint()..color = V3Colors.paper);
    final line = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = V3Size.hairline;
    const step = V3Space.xs;
    for (var x = -size.height; x < size.width; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.restore();
    if (today) {
      canvas.drawPath(
        path,
        Paint()
          ..color = V3Colors.burnt
          ..style = PaintingStyle.stroke
          ..strokeWidth = V3Size.iconStroke,
      );
    }
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.today != today;
}
