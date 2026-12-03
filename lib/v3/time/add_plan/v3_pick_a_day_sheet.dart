import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../sheets/time_sheet_widgets.dart';
import '../sheets/v3_plan_sheet.dart' show timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'add_plan_data.dart';

const List<String> _weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Pick a day (Add plan 3, 486:29895): the month with a green dot on the days
/// the plan's people are free, Starts and Ends, the burnt line when someone
/// is busy, and Done. Returns the picked slot.
class V3PickADaySheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_pick_a_day');
  static const ValueKey<String> startsKey = ValueKey<String>(
    'v3_pick_a_day_starts',
  );
  static const ValueKey<String> endsKey = ValueKey<String>('v3_pick_a_day_ends');
  static const ValueKey<String> busyKey = ValueKey<String>('v3_pick_a_day_busy');
  static const ValueKey<String> refusedKey = ValueKey<String>(
    'v3_pick_a_day_refused',
  );
  static const ValueKey<String> doneKey = ValueKey<String>('v3_pick_a_day_done');
  static const ValueKey<String> prevKey = ValueKey<String>('v3_pick_a_day_prev');
  static const ValueKey<String> nextKey = ValueKey<String>('v3_pick_a_day_next');
  static ValueKey<String> dayKey(DateTime d) =>
      ValueKey<String>('v3_pick_a_day_${isoDate(d)}');

  final AddPlanSlot initial;
  final AddPlanWho who;

  const V3PickADaySheet({super.key, required this.initial, required this.who});

  static Future<AddPlanSlot?> show(
    BuildContext context, {
    required AddPlanSlot initial,
    required AddPlanWho who,
  }) => V3Sheet.show<AddPlanSlot>(
    context: context,
    barrierLabel: 'Close Pick a day',
    builder: (_) => V3PickADaySheet(initial: initial, who: who),
  );

  @override
  ConsumerState<V3PickADaySheet> createState() => _V3PickADaySheetState();
}

class _V3PickADaySheetState extends ConsumerState<V3PickADaySheet> {
  late AddPlanSlot _slot = widget.initial;
  late DateTime _month = DateTime.utc(
    widget.initial.day.year,
    widget.initial.day.month,
  );

  void _pickDay(DateTime d) => setState(() => _slot = _slot.copyWith(day: d));

  Future<void> _pickStart() async {
    final v = await showAddPlanClockPicker(
      context,
      title: 'Starts',
      value: _slot.startMinute,
      min: 0,
      max: kMinutesPerDay - kAddPlanStep,
      label: (m) => addPlanStartsLabel(_slot.day, m),
    );
    if (v == null || !mounted) return;
    // Moving the start keeps the length.
    setState(
      () => _slot = _slot.copyWith(
        startMinute: v,
        endMinute: v + _slot.lengthMinutes.clamp(kAddPlanStep, kMinutesPerDay),
      ),
    );
  }

  Future<void> _pickEnd() async {
    final v = await showAddPlanClockPicker(
      context,
      title: 'Ends',
      value: _slot.endMinute,
      min: 0,
      max: _slot.startMinute + kMinutesPerDay,
      label: (m) => addPlanEndsLabel(_slot.day, m),
    );
    if (v == null || !mounted) return;
    setState(() => _slot = _slot.copyWith(endMinute: v));
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final members = addPlanMembers(widget.who, people);
    final parsed = sources == null ? null : CalendarParsed(sources);
    final free = parsed == null
        ? const <DateTime>{}
        : addPlanFreeDays(
            now: now.instant,
            month: _month,
            plans: parsed.plans,
            routines: parsed.routines,
            members: members,
            zone: now.zone,
          );
    final busy = parsed == null || !_slot.isValid
        ? null
        : addPlanBusyWith(
            slot: _slot,
            plans: parsed.plans,
            routines: parsed.routines,
            members: members,
            zone: now.zone,
          );
    final freeWords = addPlanFreeLabel(widget.who, people);
    // NO-FRAME: the legend for one person ("you're free", "Ancy's free").
    final legend =
        'Green dot: ${freeWords[0].toLowerCase()}${freeWords.substring(1)}.';
    final canGoBack = _month.isAfter(DateTime.utc(today.year, today.month));

    final meta = V3Text.secondary.copyWith(color: V3Colors.burnt);
    return V3Sheet(
      key: V3PickADaySheet.sheetKey,
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const V3TimeSheetTitle('Pick a day'),
          const SizedBox(height: V3Space.md),
          Row(
            children: [
              Expanded(
                child: V3InlineMonoText(
                  text: addPlanMonthLabel(_month),
                  proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
              ),
              _ArrowButton(
                key: V3PickADaySheet.prevKey,
                icon: V3IconKey.chevronLeft,
                label: 'Previous month',
                onTap: canGoBack
                    ? () => setState(
                        () => _month = DateTime.utc(
                          _month.year,
                          _month.month - 1,
                        ),
                      )
                    : null,
              ),
              _ArrowButton(
                key: V3PickADaySheet.nextKey,
                icon: V3IconKey.chevronRight,
                label: 'Next month',
                onTap: () => setState(
                  () => _month = DateTime.utc(_month.year, _month.month + 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
          _MonthGrid(
            month: _month,
            today: today,
            selected: _slot.day,
            free: free,
            freeWords: freeWords,
            onPick: _pickDay,
          ),
          const SizedBox(height: V3Space.sm),
          Text(legend, style: V3Text.small.copyWith(color: V3Colors.graphite)),
          const SizedBox(height: V3Space.gridGap),
          AddPlanRow(
            key: V3PickADaySheet.startsKey,
            label: 'Starts',
            value: addPlanStartsLabel(_slot.day, _slot.startMinute),
            onTap: _pickStart,
          ),
          AddPlanRow(
            key: V3PickADaySheet.endsKey,
            label: 'Ends',
            value: addPlanEndsLabel(_slot.day, _slot.endMinute),
            onTap: _pickEnd,
          ),
          if (!_slot.isValid) ...[
            const SizedBox(height: V3Space.sm),
            // NO-FRAME: the wording when the end is before the start.
            Text(
              kAddPlanRefusedLine,
              key: V3PickADaySheet.refusedKey,
              style: meta,
            ),
          ] else if (busy != null) ...[
            const SizedBox(height: V3Space.sm),
            V3InlineMonoText(
              key: V3PickADaySheet.busyKey,
              text: addPlanBusyLine(busy, people),
              proseStyle: meta,
              monoStyle: V3Text.monoRow.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.burnt,
              ),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3PickADaySheet.doneKey,
            label: 'Done',
            expand: true,
            onPressed: _slot.isValid
                ? () => Navigator.of(context).pop(_slot)
                : null,
          ),
        ],
      ),
    );
  }
}

/// `Ends before it starts.` (no frame; flagged for review).
const String kAddPlanRefusedLine = 'Ends before it starts.';

class _ArrowButton extends StatelessWidget {
  final V3IconKey icon;
  final String label;
  final VoidCallback? onTap;
  const _ArrowButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: V3Size.minTapTarget / 2,
      child: SizedBox(
        width: V3Size.minTapTarget,
        height: V3Size.minTapTarget,
        child: Center(
          child: V3Icons.of(
            icon,
            size: V3Size.addHeaderChevron,
            color: onTap == null ? V3Colors.midMark : V3Colors.ink,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final Set<DateTime> free;
  final String freeWords;
  final ValueChanged<DateTime> onPick;

  const _MonthGrid({
    required this.month,
    required this.today,
    required this.selected,
    required this.free,
    required this.freeWords,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final first = DateTime.utc(month.year, month.month);
    final lead = first.weekday - 1;
    final count = daysInMonth(month.year, month.month);
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= count; d++) DateTime.utc(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final weekdays = Row(
      children: [
        for (final l in kAddPlanWeekdayLetters)
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                l,
                textAlign: TextAlign.center,
                textScaler: scaler,
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        weekdays,
        const SizedBox(height: V3Space.navPadding),
        for (var r = 0; r < cells.length ~/ 7; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: V3Space.xs),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: cells[r * 7 + c] == null
                        ? const SizedBox(height: V3Size.sectionHeight)
                        : _DayCell(
                            day: cells[r * 7 + c]!,
                            today: today,
                            selected: selected,
                            free: free.contains(cells[r * 7 + c]),
                            freeWords: freeWords,
                            scaler: scaler,
                            onPick: onPick,
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

const List<String> kAddPlanWeekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

class _DayCell extends StatelessWidget {
  final DateTime day;
  final DateTime today;
  final DateTime selected;
  final bool free;
  final String freeWords;
  final TextScaler scaler;
  final ValueChanged<DateTime> onPick;

  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.free,
    required this.freeWords,
    required this.scaler,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final past = day.isBefore(today);
    final isToday = day == today;
    final on = day == selected;
    final colour = past
        ? V3Colors.midText
        : isToday
        ? V3Colors.burnt
        : V3Colors.ink;
    final cell = Container(
      constraints: const BoxConstraints(minHeight: V3Size.sectionHeight),
      margin: const EdgeInsets.symmetric(horizontal: V3Space.xxs),
      decoration: on
          ? const ShapeDecoration(
              color: V3Colors.paper,
              shape: StadiumBorder(
                side: BorderSide(color: V3Colors.ink, width: V3Size.iconStroke),
              ),
            )
          : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${day.day}',
            textScaler: scaler,
            style: V3Text.monoAmount.copyWith(color: colour),
          ),
          const SizedBox(height: V3Space.xxs),
          Container(
            width: V3Space.xs,
            height: V3Space.xs,
            decoration: BoxDecoration(
              color: free && !past ? V3Colors.good : null,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
    final label = [
      '${_weekdayLong[day.weekday - 1]} ${day.day}',
      if (isToday) 'today',
      if (free && !past) freeWords,
    ].join(', ');
    return Semantics(
      key: V3PickADaySheet.dayKey(day),
      button: true,
      enabled: !past,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: past ? null : () => onPick(day),
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: cell,
      ),
    );
  }
}

/// One row of Add plan: label, value with mono figures, chevron. Keyboard
/// focusable; one button for the screen reader.
class AddPlanRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool firstRule;
  final bool strong;
  final Widget? trailing;

  const AddPlanRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.firstRule = false,
    this.strong = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    excludeFromSemantics: true,
    child: V3TimeDetailRow(
      label: label,
      value: value,
      trailing: trailing,
      firstRule: firstRule,
      onTap: onTap,
    ),
  );
}

/// One time, in 15-minute steps, with Done.
// NO-FRAME: the Starts and Ends pickers of Pick a day (the V3.7f stepper).
Future<int?> showAddPlanClockPicker(
  BuildContext context, {
  required String title,
  required int value,
  required int min,
  required int max,
  required String Function(int) label,
}) => V3Sheet.show<int>(
  context: context,
  barrierLabel: 'Dismiss picker',
  builder: (_) => _ClockPicker(
    title: title,
    value: value,
    min: min,
    max: max,
    label: label,
  ),
);

/// Keys of the clock picker.
abstract final class V3AddPlanClockKeys {
  static const ValueKey<String> earlier = ValueKey<String>(
    'v3_add_plan_clock_earlier',
  );
  static const ValueKey<String> later = ValueKey<String>(
    'v3_add_plan_clock_later',
  );
  static const ValueKey<String> done = ValueKey<String>(
    'v3_add_plan_clock_done',
  );
}

class _ClockPicker extends StatefulWidget {
  final String title;
  final int value;
  final int min;
  final int max;
  final String Function(int) label;
  const _ClockPicker({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
  });

  @override
  State<_ClockPicker> createState() => _ClockPickerState();
}

class _ClockPickerState extends State<_ClockPicker> {
  late int _v = widget.value;

  void _by(int d) =>
      setState(() => _v = (_v + d).clamp(widget.min, widget.max));

  @override
  Widget build(BuildContext context) => V3Sheet(
    title: widget.title,
    onDismiss: () => Navigator.of(context).pop(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            V3Button.secondary(
              key: V3AddPlanClockKeys.earlier,
              label: '−',
              size: V3ButtonSize.small,
              semanticLabel: '${widget.title} earlier',
              onPressed: () => _by(-kAddPlanStep),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: V3InlineMonoText(
                  text: widget.label(_v),
                  textAlign: TextAlign.center,
                  proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
            V3Button.secondary(
              key: V3AddPlanClockKeys.later,
              label: '+',
              size: V3ButtonSize.small,
              semanticLabel: '${widget.title} later',
              onPressed: () => _by(kAddPlanStep),
            ),
          ],
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3Button.primary(
          key: V3AddPlanClockKeys.done,
          label: 'Done',
          expand: true,
          onPressed: () => Navigator.of(context).pop(_v),
        ),
      ],
    ),
  );
}
