import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:intl/intl.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_chip.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_sheet.dart';
import 'v3_inline_mono_text.dart';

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

/// Formats [selected] for the `When` row on Step 2 (`486:15579`, `486:16191`,
/// `486:14073`):
/// - Same day as [now]: `"Today, 6:30 PM"`
/// - `now - 1` day: `"Yesterday, 6:30 PM"`
/// - Same year: `"Tue 20 Oct, 9:40 PM"`
/// - Other year: `"Tue 20 Oct 2025, 9:40 PM"`
String formatV3SpendWhenRow(
  DateTime selected, {
  required DateTime now,
}) {
  final day = v3DateOnly(selected);
  final today = v3DateOnly(now);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final timePart = DateFormat('h:mm a').format(selected);

  if (day == today) {
    return 'Today, $timePart';
  }
  if (day == yesterday) {
    return 'Yesterday, $timePart';
  }
  if (day.year == today.year) {
    return '${DateFormat('EEE d MMM').format(selected)}, $timePart';
  }
  return '${DateFormat('EEE d MMM y').format(selected)}, $timePart';
}

/// Returns the 7 calendar days displayed in the `When was it?` week strip
/// (`486:15651`).
///
/// - When [selectedDay] falls within `[today - 6 .. today]`, returns the 7 days
///   ending at [today] (`today - 6` through `today`).
/// - When [selectedDay] is an older past date chosen via `"Pick a date"`,
///   returns the 7 days ending at [selectedDay] (`selectedDay - 6` through
///   `selectedDay`, never exceeding [today]).
List<DateTime> buildV3WhenPickerWeekDays({
  required DateTime today,
  required DateTime selectedDay,
}) {
  final cleanToday = v3DateOnly(today);
  final clampedSelected =
      v3DateOnly(selectedDay).isAfter(cleanToday) ? cleanToday : v3DateOnly(selectedDay);
  final earliestDefault =
      DateTime(cleanToday.year, cleanToday.month, cleanToday.day - 6);
  final anchorEnd =
      clampedSelected.isBefore(earliestDefault) ? clampedSelected : cleanToday;

  return List<DateTime>.generate(
    7,
    (index) => DateTime(
      anchorEnd.year,
      anchorEnd.month,
      anchorEnd.day - (6 - index),
    ),
    growable: false,
  );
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

/// Bottom sheet picker for `When` on Step 2 of Add a spend (`V3.2e` item 3;
/// Figma `486:15590` `Cove · Add · Spend · 2a When picker`).
///
/// Supports:
/// - **Today** & **Yesterday** directly in the 7-day week strip (and as quick
///   chips inside the `"Pick a date"` calendar view).
/// - **Pick a date**: inline calendar view allowing any past date across earlier
///   weeks/months/years while strictly disabling future dates (`> today`) and
///   future months.
/// - **Time**: 3-column wheel (`1..12` hour, `00..59` minute, `AM` / `PM`) over
///   the `40dp` white `r12` highlight bar, plus `"Now"` in `burnt` to snap back
///   to [now].
class V3SpendWhenPickerSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spend_when_picker_sheet');
  static const ValueKey<String> pickDateButtonKey =
      ValueKey<String>('v3_spend_when_pick_date_button');
  static const ValueKey<String> calendarBackButtonKey =
      ValueKey<String>('v3_spend_when_calendar_back');
  static const ValueKey<String> calendarPrevMonthKey =
      ValueKey<String>('v3_spend_when_calendar_prev_month');
  static const ValueKey<String> calendarNextMonthKey =
      ValueKey<String>('v3_spend_when_calendar_next_month');
  static const ValueKey<String> calendarTodayChipKey =
      ValueKey<String>('v3_spend_when_calendar_today_chip');
  static const ValueKey<String> calendarYesterdayChipKey =
      ValueKey<String>('v3_spend_when_calendar_yesterday_chip');
  static const ValueKey<String> nowButtonKey =
      ValueKey<String>('v3_spend_when_now_button');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_spend_when_done_button');
  static const ValueKey<String> hourWheelKey =
      ValueKey<String>('v3_spend_when_hour_wheel');
  static const ValueKey<String> minuteWheelKey =
      ValueKey<String>('v3_spend_when_minute_wheel');
  static const ValueKey<String> meridiemWheelKey =
      ValueKey<String>('v3_spend_when_meridiem_wheel');

  static ValueKey<String> dayTileKey(DateTime day) {
    final d = v3DateOnly(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return ValueKey<String>('v3_spend_when_day_${d.year}_${mm}_$dd');
  }

  static ValueKey<String> calendarDayKey(DateTime day) {
    final d = v3DateOnly(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return ValueKey<String>('v3_spend_when_cal_day_${d.year}_${mm}_$dd');
  }

  static const double _kDayTileHeight = 62.0;
  static const double _kWheelBaseItemExtent = 34.0;
  static const double _kWheelBaseHeight = 170.0;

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
  /// chosen [DateTime] when `"Done"` is pressed (or `null` when dismissed).
  static Future<DateTime?> show({
    required BuildContext context,
    required DateTime initialDateTime,
    required DateTime now,
  }) {
    return V3Sheet.show<DateTime>(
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
  late DateTime _selectedDay;
  late int _hour12; // 1..12
  late int _minute; // 0..59
  late bool _isPm;
  bool _showingCalendar = false;
  late DateTime _calendarMonth;

  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;
  late FixedExtentScrollController _meridiemController;
  final ScrollController _weekScrollController = ScrollController();

  DateTime get _today => v3DateOnly(widget.now);

  DateTime get _yesterday =>
      DateTime(_today.year, _today.month, _today.day - 1);

  @override
  void initState() {
    super.initState();
    final clamped = clampV3SpendDateToPastOrToday(
      widget.initialDateTime,
      now: widget.now,
    );
    _selectedDay = v3DateOnly(clamped);
    _isPm = clamped.hour >= 12;
    final rawHour = clamped.hour % 12;
    _hour12 = rawHour == 0 ? 12 : rawHour;
    _minute = clamped.minute.clamp(0, 59);
    _calendarMonth = DateTime(_selectedDay.year, _selectedDay.month, 1);

    _hourController = FixedExtentScrollController(initialItem: _hour12 - 1);
    _minuteController = FixedExtentScrollController(initialItem: _minute);
    _meridiemController =
        FixedExtentScrollController(initialItem: _isPm ? 1 : 0);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollWeekStripToEndIfNeeded();
    });
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    _meridiemController.dispose();
    _weekScrollController.dispose();
    super.dispose();
  }

  void _scrollWeekStripToEndIfNeeded() {
    if (!mounted || !_weekScrollController.hasClients) return;
    final pos = _weekScrollController.position;
    if (pos.maxScrollExtent > 0) {
      _weekScrollController.jumpTo(pos.maxScrollExtent);
    }
  }

  int get _resolvedHour24 {
    final base = _hour12 % 12;
    return _isPm ? base + 12 : base;
  }

  DateTime get _composedDateTime => clampV3SpendDateToPastOrToday(
        DateTime(
          _selectedDay.year,
          _selectedDay.month,
          _selectedDay.day,
          _resolvedHour24,
          _minute,
        ),
        now: widget.now,
      );

  void _selectDay(DateTime day) {
    final clean = v3DateOnly(day);
    if (clean.isAfter(_today)) return;
    setState(() {
      _selectedDay = clean;
      _calendarMonth = DateTime(clean.year, clean.month, 1);
      _showingCalendar = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollWeekStripToEndIfNeeded();
    });
  }

  void _handleNowTap() {
    final clampedNow = widget.now;
    final nextIsPm = clampedNow.hour >= 12;
    final rawH = clampedNow.hour % 12;
    final nextHour12 = rawH == 0 ? 12 : rawH;
    final nextMin = clampedNow.minute.clamp(0, 59);

    setState(() {
      _selectedDay = _today;
      _calendarMonth = DateTime(_today.year, _today.month, 1);
      _hour12 = nextHour12;
      _minute = nextMin;
      _isPm = nextIsPm;
    });

    if (_hourController.hasClients) {
      _hourController.jumpToItem(_hour12 - 1);
    }
    if (_minuteController.hasClients) {
      _minuteController.jumpToItem(_minute);
    }
    if (_meridiemController.hasClients) {
      _meridiemController.jumpToItem(_isPm ? 1 : 0);
    }
  }

  void _jumpWheel(FixedExtentScrollController controller, int index) {
    if (!controller.hasClients) return;
    final duration = V3Motion.resolve(context, V3Motion.quick);
    if (duration == Duration.zero) {
      controller.jumpToItem(index);
    } else {
      controller.animateToItem(
        index,
        duration: duration,
        curve: V3Motion.easing,
      );
    }
  }

  void _handleDone() {
    widget.onDone(_composedDateTime);
  }

  String _daySemanticLabel(DateTime day) {
    final full = DateFormat('EEE d MMM').format(day);
    if (day == _today) return 'Today, $full';
    if (day == _yesterday) return 'Yesterday, $full';
    return full;
  }

  Widget _buildDayTile(DateTime day, {double? minWidth}) {
    final isSelected = day == _selectedDay;
    final weekdayLetter = _kSingleLetterWeekdays[day.weekday - 1];
    final dayNumber = '${day.day}';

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
                  weekdayLetter,
                  style: V3Text.monoCaps.copyWith(
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.0,
                    color: isSelected ? V3Colors.ghost : V3Colors.midText,
                  ),
                ),
                const SizedBox(height: V3Space.navPadding),
                Text(
                  dayNumber,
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

    Widget buildSemanticWrap(Widget child) {
      return Semantics(
        container: true,
        button: true,
        selected: isSelected,
        label: _daySemanticLabel(day),
        onTap: () => _selectDay(day),
        excludeSemantics: true,
        child: child,
      );
    }

    if (minWidth != null) {
      return buildSemanticWrap(tile);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.maxWidth.isFinite ||
            constraints.maxWidth >= V3Size.minTapTarget) {
          return buildSemanticWrap(tile);
        }
        return OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          minWidth: V3Size.minTapTarget,
          maxWidth: V3Size.minTapTarget,
          child: buildSemanticWrap(
            Center(
              child: SizedBox(
                width: constraints.maxWidth,
                child: tile,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWeekStrip(BuildContext context) {
    final weekDays = buildV3WhenPickerWeekDays(
      today: _today,
      selectedDay: _selectedDay,
    );
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    // Guarantee >= 44x44dp tap targets even at 320dp or 200% text scale.
    final needsHorizontalScroll = viewportWidth < 360.0 || textScale > 1.35;

    if (needsHorizontalScroll) {
      return SingleChildScrollView(
        controller: _weekScrollController,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < weekDays.length; i++) ...[
              if (i > 0) const SizedBox(width: V3Space.navPadding),
              _buildDayTile(
                weekDays[i],
                minWidth: V3Size.minTapTarget,
              ),
            ],
          ],
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < weekDays.length; i++) ...[
          if (i > 0) const SizedBox(width: V3Space.navPadding),
          Expanded(child: _buildDayTile(weekDays[i])),
        ],
      ],
    );
  }

  TextStyle _monoWheelStyle(int distance, BuildContext context) {
    if (distance == 0) {
      return V3Text.planTitle
          .copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.0,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: V3Colors.ink,
          )
          .resolveBold(context);
    }
    if (distance == 1) {
      return V3Text.monoAmount
          .copyWith(color: V3Colors.midText)
          .resolveBold(context);
    }
    return V3Text.monoRow
        .copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.midMark,
        )
        .resolveBold(context);
  }

  TextStyle _meridiemWheelStyle(bool selected, BuildContext context) {
    if (selected) {
      return V3Text.planTitle
          .copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.0,
            color: V3Colors.ink,
          )
          .resolveBold(context);
    }
    return V3Text.cardTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.midText,
        )
        .resolveBold(context);
  }

  Widget _buildTimeWheels(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = math.max(1.0, textScale);
    final itemExtent =
        V3SpendWhenPickerSheet._kWheelBaseItemExtent * effectiveScale;
    final wheelHeight =
        V3SpendWhenPickerSheet._kWheelBaseHeight * effectiveScale;
    final highlightHeight = V3Size.iconPlate * effectiveScale;

    return SizedBox(
      height: wheelHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: Container(
              width: double.infinity,
              height: highlightHeight,
              decoration: CoveShape.decoration(
                V3Radius.iconPlate,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
            ),
          ),
          Row(
            children: [
              // Column 1: Hour 1..12
              Expanded(
                child: Semantics(
                  container: true,
                  label: 'Hour',
                  value: '$_hour12',
                  increasedValue: '${(_hour12 % 12) + 1}',
                  decreasedValue: '${((_hour12 + 10) % 12) + 1}',
                  onIncrease: () {
                    final nextIndex = _hour12 % 12;
                    setState(() => _hour12 = nextIndex + 1);
                    _jumpWheel(_hourController, nextIndex);
                  },
                  onDecrease: () {
                    final prevIndex = (_hour12 + 10) % 12;
                    setState(() => _hour12 = prevIndex + 1);
                    _jumpWheel(_hourController, prevIndex);
                  },
                  excludeSemantics: true,
                  child: ListWheelScrollView.useDelegate(
                    key: V3SpendWhenPickerSheet.hourWheelKey,
                    controller: _hourController,
                    itemExtent: itemExtent,
                    physics: const FixedExtentScrollPhysics(),
                    perspective: 0.001,
                    onSelectedItemChanged: (idx) {
                      final next = (idx % 12) + 1;
                      if (next != _hour12) {
                        setState(() => _hour12 = next);
                      }
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 12,
                      builder: (context, index) {
                        if (index < 0 || index >= 12) return null;
                        final hourVal = index + 1;
                        final dist = (hourVal - _hour12).abs();
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() => _hour12 = hourVal);
                            _jumpWheel(_hourController, index);
                          },
                          child: Center(
                            child: Text(
                              '$hourVal',
                              style: _monoWheelStyle(dist, context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              // Column 2: Minute 00..59
              Expanded(
                child: Semantics(
                  container: true,
                  label: 'Minute',
                  value: _minute.toString().padLeft(2, '0'),
                  increasedValue:
                      ((_minute + 1) % 60).toString().padLeft(2, '0'),
                  decreasedValue:
                      ((_minute + 59) % 60).toString().padLeft(2, '0'),
                  onIncrease: () {
                    final next = (_minute + 1) % 60;
                    setState(() => _minute = next);
                    _jumpWheel(_minuteController, next);
                  },
                  onDecrease: () {
                    final prev = (_minute + 59) % 60;
                    setState(() => _minute = prev);
                    _jumpWheel(_minuteController, prev);
                  },
                  excludeSemantics: true,
                  child: ListWheelScrollView.useDelegate(
                    key: V3SpendWhenPickerSheet.minuteWheelKey,
                    controller: _minuteController,
                    itemExtent: itemExtent,
                    physics: const FixedExtentScrollPhysics(),
                    perspective: 0.001,
                    onSelectedItemChanged: (idx) {
                      final next = idx.clamp(0, 59);
                      if (next != _minute) {
                        setState(() => _minute = next);
                      }
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 60,
                      builder: (context, index) {
                        if (index < 0 || index >= 60) return null;
                        final dist = (index - _minute).abs();
                        final label = index.toString().padLeft(2, '0');
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() => _minute = index);
                            _jumpWheel(_minuteController, index);
                          },
                          child: Center(
                            child: Text(
                              label,
                              style: _monoWheelStyle(dist, context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              // Column 3: AM / PM
              Expanded(
                child: Semantics(
                  container: true,
                  label: 'Period',
                  value: _isPm ? 'PM' : 'AM',
                  increasedValue: _isPm ? 'AM' : 'PM',
                  decreasedValue: _isPm ? 'AM' : 'PM',
                  onIncrease: () {
                    final nextPm = !_isPm;
                    setState(() => _isPm = nextPm);
                    _jumpWheel(_meridiemController, nextPm ? 1 : 0);
                  },
                  onDecrease: () {
                    final nextPm = !_isPm;
                    setState(() => _isPm = nextPm);
                    _jumpWheel(_meridiemController, nextPm ? 1 : 0);
                  },
                  excludeSemantics: true,
                  child: ListWheelScrollView.useDelegate(
                    key: V3SpendWhenPickerSheet.meridiemWheelKey,
                    controller: _meridiemController,
                    itemExtent: itemExtent,
                    physics: const FixedExtentScrollPhysics(),
                    perspective: 0.001,
                    onSelectedItemChanged: (idx) {
                      final nextPm = idx == 1;
                      if (nextPm != _isPm) {
                        setState(() => _isPm = nextPm);
                      }
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: 2,
                      builder: (context, index) {
                        if (index < 0 || index > 1) return null;
                        final isItemPm = index == 1;
                        final isSelected = isItemPm == _isPm;
                        final text = isItemPm ? 'PM' : 'AM';
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() => _isPm = isItemPm);
                            _jumpWheel(_meridiemController, index);
                          },
                          child: Center(
                            child: Text(
                              text,
                              style: _meridiemWheelStyle(isSelected, context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMainWhenBody(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isOlderThanWeek = _selectedDay.isBefore(
      DateTime(_today.year, _today.month, _today.day - 6),
    );
    final pickDateShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    final pickDateAction = Semantics(
      container: true,
      button: true,
      label: isOlderThanWeek
          ? 'Pick a date, ${DateFormat('d MMM y').format(_selectedDay)}'
          : 'Pick a date',
      onTap: () => setState(() => _showingCalendar = true),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: pickDateShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3SpendWhenPickerSheet.pickDateButtonKey,
          customBorder: pickDateShape,
          onTap: () => setState(() => _showingCalendar = true),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const V3Icon(
                    icon: V3IconKey.calendar,
                    size: V3Size.linkArrow,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.xs),
                  Text(
                    'Pick a date',
                    style: V3Text.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final nowShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoveReflowRow(
          allowStack: textScale > 1.35,
          stackGap: V3Space.xs,
          trailingGap: V3Space.sm,
          body: Semantics(
            header: true,
            child: Text(
              'When was it?',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          trailing: pickDateAction,
        ),
        const SizedBox(height: V3Space.md),
        _buildWeekStrip(context),
        const SizedBox(height: V3Space.pickerGap),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                'TIME',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: 'Now',
              onTap: _handleNowTap,
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                shape: nowShape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: V3SpendWhenPickerSheet.nowButtonKey,
                  customBorder: nowShape,
                  onTap: _handleNowTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: V3Size.minTapTarget,
                      minHeight: V3Size.minTapTarget,
                    ),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: V3Space.xs),
                        child: Text(
                          'Now',
                          style: V3Text.pill.copyWith(color: V3Colors.burnt),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        _buildTimeWheels(context),
        const SizedBox(height: V3Space.pickerGap),
        V3Button.primary(
          key: V3SpendWhenPickerSheet.doneButtonKey,
          label: 'Done',
          expand: true,
          onPressed: _handleDone,
        ),
      ],
    );
  }

  Widget _buildCalendarBody(BuildContext context) {
    final currentMonthStart = DateTime(_today.year, _today.month, 1);
    final canGoNextMonth = _calendarMonth.isBefore(currentMonthStart);
    final daysInMonth = DateUtils.getDaysInMonth(
      _calendarMonth.year,
      _calendarMonth.month,
    );
    final leadingEmpty = _calendarMonth.weekday - 1; // Mon = 0 .. Sun = 6
    final monthTitle = DateFormat('MMMM y').format(_calendarMonth);

    final roundShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              container: true,
              button: true,
              label: 'Back to time picker',
              onTap: () => setState(() => _showingCalendar = false),
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                shape: roundShape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: V3SpendWhenPickerSheet.calendarBackButtonKey,
                  customBorder: roundShape,
                  onTap: () => setState(() => _showingCalendar = false),
                  child: const SizedBox(
                    width: V3Size.minTapTarget,
                    height: V3Size.minTapTarget,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: V3Icon(
                        icon: V3IconKey.chevronLeft,
                        size: V3Size.addHeaderChevron,
                        color: V3Colors.graphite,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Pick a date',
                  style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.xs,
          children: [
            V3Chip(
              key: V3SpendWhenPickerSheet.calendarTodayChipKey,
              label: 'Today',
              selected: _selectedDay == _today,
              onSelected: (_) => _selectDay(_today),
            ),
            V3Chip(
              key: V3SpendWhenPickerSheet.calendarYesterdayChipKey,
              label: 'Yesterday',
              selected: _selectedDay == _yesterday,
              onSelected: (_) => _selectDay(_yesterday),
            ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
        Row(
          children: [
            Expanded(
              child: V3InlineMonoText(
                text: monthTitle,
                proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                monoStyle: V3Text.cardTitle.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: V3Colors.ink,
                ),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: 'Previous month',
              onTap: () => setState(() {
                _calendarMonth = DateTime(
                  _calendarMonth.year,
                  _calendarMonth.month - 1,
                  1,
                );
              }),
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                shape: roundShape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: V3SpendWhenPickerSheet.calendarPrevMonthKey,
                  customBorder: roundShape,
                  onTap: () => setState(() {
                    _calendarMonth = DateTime(
                      _calendarMonth.year,
                      _calendarMonth.month - 1,
                      1,
                    );
                  }),
                  child: const SizedBox(
                    width: V3Size.minTapTarget,
                    height: V3Size.minTapTarget,
                    child: Center(
                      child: V3Icon(
                        icon: V3IconKey.chevronLeft,
                        size: V3Size.chevron,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              enabled: canGoNextMonth,
              label: 'Next month',
              onTap: canGoNextMonth
                  ? () => setState(() {
                        _calendarMonth = DateTime(
                          _calendarMonth.year,
                          _calendarMonth.month + 1,
                          1,
                        );
                      })
                  : null,
              excludeSemantics: true,
              child: Opacity(
                opacity: canGoNextMonth ? 1.0 : 0.3,
                child: Material(
                  color: Colors.transparent,
                  shape: roundShape,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: V3SpendWhenPickerSheet.calendarNextMonthKey,
                    customBorder: roundShape,
                    onTap: canGoNextMonth
                        ? () => setState(() {
                              _calendarMonth = DateTime(
                                _calendarMonth.year,
                                _calendarMonth.month + 1,
                                1,
                              );
                            })
                        : null,
                    child: const SizedBox(
                      width: V3Size.minTapTarget,
                      height: V3Size.minTapTarget,
                      child: Center(
                        child: V3Icon(
                          icon: V3IconKey.chevronRight,
                          size: V3Size.chevron,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.xs),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1.0);
            final useCompactGrid =
                constraints.maxWidth < V3Size.minTapTarget * 7 ||
                    textScale > 1.35;
            final cols = useCompactGrid ? 4 : 7;
            final effLeading = useCompactGrid ? 0 : leadingEmpty;
            final effRows = ((effLeading + daysInMonth) / cols).ceil();

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!useCompactGrid) ...[
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (final wd in _kSingleLetterWeekdays)
                          Expanded(
                            child: Center(
                              child: Text(
                                wd,
                                style: V3Text.monoCaps.copyWith(
                                  fontWeight: FontWeight.w400,
                                  letterSpacing: 0.0,
                                  color: V3Colors.midText,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                ],
                for (var r = 0; r < effRows; r++)
                  Row(
                    children: [
                      for (var c = 0; c < cols; c++)
                        Expanded(
                          child: _buildCalendarCell(
                            cellIndex: r * cols + c,
                            leadingEmpty: effLeading,
                            daysInMonth: daysInMonth,
                          ),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCalendarCell({
    required int cellIndex,
    required int leadingEmpty,
    required int daysInMonth,
  }) {
    final dayNum = cellIndex - leadingEmpty + 1;
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: V3Size.minTapTarget);
    }

    final cellDate = DateTime(
      _calendarMonth.year,
      _calendarMonth.month,
      dayNum,
    );
    final isFuture = cellDate.isAfter(_today);
    final isSelected = cellDate == _selectedDay;
    final isToday = cellDate == _today;

    final cellShape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    final Color textColor;
    if (isSelected) {
      textColor = V3Colors.paper;
    } else if (isFuture) {
      textColor = V3Colors.midMark;
    } else if (isToday) {
      textColor = V3Colors.burnt;
    } else {
      textColor = V3Colors.ink;
    }

    final cellVisual = Opacity(
      opacity: isFuture ? 0.35 : 1.0,
      child: Material(
        color: isSelected ? V3Colors.ink : Colors.transparent,
        shape: cellShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3SpendWhenPickerSheet.calendarDayKey(cellDate),
          customBorder: cellShape,
          onTap: isFuture ? null : () => _selectDay(cellDate),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              child: Text(
                '$dayNum',
                style: V3Text.monoRow.copyWith(
                  fontWeight: isSelected || isToday
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: textColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (isFuture) {
      return ExcludeSemantics(child: cellVisual);
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      selected: isSelected,
      label: DateFormat('EEE d MMM y').format(cellDate),
      onTap: () => _selectDay(cellDate),
      excludeSemantics: true,
      child: cellVisual,
    );
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3SpendWhenPickerSheet.sheetKey,
      onDismiss: widget.onCancel,
      child: _showingCalendar
          ? _buildCalendarBody(context)
          : _buildMainWhenBody(context),
    );
  }
}
