import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:intl/intl.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_popup.dart';

/// Strips the time-of-day from [value], preserving its calendar `year`, `month`,
/// and `day`.
DateTime v3DateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Clamps [candidate] so its calendar day is never strictly after [now]'s
/// calendar day (`V3.2e` item 3: past dates are allowed, future dates are not).
DateTime clampV3SpendDateToPastOrToday(
  DateTime candidate, {
  required DateTime now,
}) {
  final today = v3DateOnly(now);
  final candidateDay = v3DateOnly(candidate);
  if (candidateDay.isAfter(today)) {
    return DateTime(
      today.year,
      today.month,
      today.day,
      now.hour,
      now.minute,
    );
  }
  return DateTime(
    candidate.year,
    candidate.month,
    candidate.day,
    candidate.hour,
    candidate.minute,
  );
}

/// Formats [selected] for the `When` row on Add a spend and Edit spend
/// (change 28, Figma `2 Whose and how` 692:18587, `2a When picker`
/// 692:18643): the day only, never a time.
/// - Same day as [now]: `"Today"`
/// - Same year: `"Mon 19 Oct"`
/// - Other year: `"Mon 19 Oct 2025"`
String formatV3SpendWhenRow(
  DateTime selected, {
  required DateTime now,
}) {
  if (v3DateOnly(selected) == v3DateOnly(now)) return 'Today';
  if (selected.year == now.year) {
    return DateFormat('EEE d MMM').format(selected);
  }
  return DateFormat('EEE d MMM y').format(selected);
}

/// Puts the quiet time of day from [keepTimeOf] on [day] (change 28: Cove
/// keeps the time a spend was added, to order a day's list and spot the same
/// spend twice, but never asks for it). A new day is never later than [now].
DateTime v3SpendDayWithQuietTime(
  DateTime day, {
  required DateTime keepTimeOf,
  required DateTime now,
}) {
  // The same day keeps the spend's date exactly (Done without a change).
  if (v3DateOnly(day) == v3DateOnly(keepTimeOf)) return keepTimeOf;
  final composed = DateTime(
    day.year,
    day.month,
    day.day,
    keepTimeOf.hour,
    keepTimeOf.minute,
    keepTimeOf.second,
    keepTimeOf.millisecond,
    keepTimeOf.microsecond,
  );
  if (composed.isAfter(now)) return now;
  return composed;
}

/// The days the `Which day?` picker offers (change 28): the last seven days,
/// `today - 6` through `today`. PROPOSED 3 (Phase 13): when [selectedDay] is
/// older than that, it is offered first, so an old spend keeps its own date
/// when edited.
List<DateTime> buildV3WhenPickerWeekDays({
  required DateTime today,
  required DateTime selectedDay,
}) {
  final cleanToday = v3DateOnly(today);
  final cleanSelected = v3DateOnly(selectedDay);
  final lastSeven = List<DateTime>.generate(
    7,
    (index) => DateTime(
      cleanToday.year,
      cleanToday.month,
      cleanToday.day - (6 - index),
    ),
    growable: false,
  );
  if (cleanSelected.isBefore(lastSeven.first)) {
    return List<DateTime>.unmodifiable(<DateTime>[cleanSelected, ...lastSeven]);
  }
  return lastSeven;
}

const List<String> _kSingleLetterWeekdays = <String>[
  'M',
  'T',
  'W',
  'T',
  'F',
  'S',
  'S',
];

/// `Which day?` picker for `When` on Add a spend and Edit spend (change 28;
/// Figma `Cove · Add · Spend · 2a When picker` 692:18643, sheet 692:18699,
/// 246 high): the last seven days, then Done. No time wheel: the sheet
/// returns the chosen day with [initialDateTime]'s time of day kept quietly
/// ([v3SpendDayWithQuietTime]).
class V3SpendWhenPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spend_when_picker_sheet');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_spend_when_done_button');

  static ValueKey<String> dayTileKey(DateTime day) {
    final d = v3DateOnly(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return ValueKey<String>('v3_spend_when_day_${d.year}_${mm}_$dd');
  }

  static const double _kDayTileHeight = 62.0;

  final DateTime initialDateTime;
  final DateTime now;
  final ValueChanged<DateTime> onDone;
  final VoidCallback onCancel;

  const V3SpendWhenPickerSheet({
    super.key,
    required this.initialDateTime,
    required this.now,
    required this.onDone,
    required this.onCancel,
  });

  /// Presents [V3SpendWhenPickerSheet] over [V3Colors.scrim] and resolves to the
  /// chosen day (with the quiet time kept) when `"Done"` is pressed, or `null`
  /// when dismissed.
  static Future<DateTime?> show({
    required BuildContext context,
    required DateTime initialDateTime,
    required DateTime now,
  }) {
    return V3Popup.show<DateTime>(
      context: context,
      barrierLabel: 'Dismiss when picker',
      builder: (dialogContext) => V3SpendWhenPickerSheet(
        initialDateTime: initialDateTime,
        now: now,
        onDone: (picked) => Navigator.of(dialogContext).pop(picked),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3SpendWhenPickerSheet> createState() => _V3SpendWhenPickerSheetState();
}

class _V3SpendWhenPickerSheetState extends State<V3SpendWhenPickerSheet> {
  late final DateTime _initial;
  late DateTime _selectedDay;
  late final List<DateTime> _days;
  final ScrollController _weekScrollController = ScrollController();

  DateTime get _today => v3DateOnly(widget.now);

  @override
  void initState() {
    super.initState();
    _initial = clampV3SpendDateToPastOrToday(
      widget.initialDateTime,
      now: widget.now,
    );
    _selectedDay = v3DateOnly(_initial);
    _days = buildV3WhenPickerWeekDays(
      today: _today,
      selectedDay: _selectedDay,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Show the chosen day: the older date sits first, so stay at the start.
      if (_selectedDay == _days.first && _days.length > 7) return;
      if (!mounted || !_weekScrollController.hasClients) return;
      final pos = _weekScrollController.position;
      if (pos.maxScrollExtent > 0) _weekScrollController.jumpTo(pos.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _weekScrollController.dispose();
    super.dispose();
  }

  void _selectDay(DateTime day) {
    final clean = v3DateOnly(day);
    if (clean.isAfter(_today)) return;
    setState(() => _selectedDay = clean);
  }

  void _handleDone() {
    widget.onDone(
      v3SpendDayWithQuietTime(
        _selectedDay,
        keepTimeOf: _initial,
        now: widget.now,
      ),
    );
  }

  /// `"Monday 19 October"` (with the year when it is not this year).
  String _daySemanticLabel(DateTime day) => day.year == _today.year
      ? DateFormat('EEEE d MMMM').format(day)
      : DateFormat('EEEE d MMMM y').format(day);

  Widget _buildDayTile(DateTime day, {double? minWidth}) {
    final isSelected = day == _selectedDay;
    // NO-FRAME: PROPOSED 3, the older date offered before the last seven days
    // shows its month (`SEP`) where the others show the weekday letter.
    final isOlder = _days.length > 7 && day == _days.first;
    final topLabel = isOlder
        ? DateFormat('MMM').format(day).toUpperCase()
        : _kSingleLetterWeekdays[day.weekday - 1];

    final shape = CoveShape.border(
      V3Space.sheetTopPadding,
      smoothing: V3Radius.smoothing,
    );

    final tile = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minWidth ?? 0.0,
        minHeight: V3SpendWhenPickerSheet._kDayTileHeight,
      ),
      child: Material(
        color: isSelected ? V3Colors.ink : V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3SpendWhenPickerSheet.dayTileKey(day),
          customBorder: shape,
          onTap: () => _selectDay(day),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: V3Space.xs,
              vertical: V3Space.navPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  topLabel,
                  style: V3Text.monoCaps.copyWith(
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.0,
                    color: isSelected ? V3Colors.ghost : V3Colors.midText,
                  ),
                ),
                const SizedBox(height: V3Space.navPadding),
                Text(
                  '${day.day}',
                  style: V3Text.monoAmount.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isSelected ? V3Colors.paper : V3Colors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Widget wrap(Widget child) => Semantics(
          container: true,
          button: true,
          selected: isSelected,
          label: _daySemanticLabel(day),
          onTap: () => _selectDay(day),
          excludeSemantics: true,
          child: child,
        );

    if (minWidth != null) return wrap(tile);

    // A 45 dp tile (Figma) keeps a 48 dp hit area.
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.maxWidth.isFinite ||
            constraints.maxWidth >= V3Size.minTapTarget) {
          return wrap(tile);
        }
        return OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          minWidth: V3Size.minTapTarget,
          maxWidth: V3Size.minTapTarget,
          child: wrap(
            Center(
              child: SizedBox(width: constraints.maxWidth, child: tile),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWeekStrip(BuildContext context) {
    const gap = V3Space.navPadding;
    final count = _days.length;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    // Full-size tap targets at 320 wide, at 200% text, and with the eighth
    // (older) day.
    final needsHorizontalScroll =
        viewportWidth < 360.0 || textScale > 1.35 || count > 7;

    if (needsHorizontalScroll) {
      return SingleChildScrollView(
        controller: _weekScrollController,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              _buildDayTile(_days[i], minWidth: V3Size.minTapTarget),
            ],
          ],
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: gap),
          Expanded(child: _buildDayTile(_days[i])),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // NO-FRAME (V3.14j): a picker moved from a sheet to a pop-up (change
    // 59); no frame draws this one as a pop-up.
    return V3Popup(
      key: V3SpendWhenPickerSheet.sheetKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Which day?',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.md),
          _buildWeekStrip(context),
          const SizedBox(height: V3Space.pickerGap),
          V3Button.primary(
            key: V3SpendWhenPickerSheet.doneButtonKey,
            label: 'Done',
            expand: true,
            onPressed: _handleDone,
          ),
        ],
      ),
    );
  }
}
