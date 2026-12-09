import 'package:flutter/material.dart';

import 'calendar/calendar_header.dart';
import 'calendar/v3_calendar_day_page.dart';
import 'calendar/v3_calendar_month_page.dart';
import 'calendar/v3_calendar_week_page.dart';
import 'time_occurrences.dart' show civilDate;

/// The Time tab (`V3.17a`, change 39): the calendar's Day view, today. Day,
/// Week and Month swap in place, so the tab root never gets a back arrow;
/// leaving the tab drops this state, so Time opens on today's Day view again.
class V3TimeTab extends StatefulWidget {
  final ScrollController? scrollController;
  final ValueChanged<DateTime>? onSelectedCalendarDateChanged;

  const V3TimeTab({
    super.key,
    this.scrollController,
    this.onSelectedCalendarDateChanged,
  });

  @override
  State<V3TimeTab> createState() => _V3TimeTabState();
}

class _V3TimeTabState extends State<V3TimeTab> {
  V3CalendarView _view = V3CalendarView.day;
  DateTime? _day;

  /// Bumped on every switch, so the page opens fresh on the day it is given.
  int _turn = 0;

  void _show(V3CalendarView view, DateTime day) => setState(() {
    _view = view;
    _day = civilDate(day);
    _turn++;
  });

  void _dayChanged(DateTime d) {
    _day = d;
    widget.onSelectedCalendarDateChanged?.call(d);
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey<(V3CalendarView, int)>((_view, _turn));
    final Widget page = switch (_view) {
      V3CalendarView.day => V3CalendarDayPage(
        key: key,
        initialDay: _day,
        onDayChanged: _dayChanged,
        scrollController: widget.scrollController,
      ),
      V3CalendarView.week => V3CalendarWeekPage(
        key: key,
        initialDay: _day,
        onDayChanged: _dayChanged,
        scrollController: widget.scrollController,
      ),
      V3CalendarView.month => V3CalendarMonthPage(
        key: key,
        initialDay: _day,
        onDayChanged: _dayChanged,
        scrollController: widget.scrollController,
      ),
    };
    return V3TimeTabScope(show: _show, view: _view, child: page);
  }
}

/// Lets [openCalendarView] swap the view inside the Time tab.
class V3TimeTabScope extends InheritedWidget {
  final void Function(V3CalendarView view, DateTime day) show;
  final V3CalendarView view;

  const V3TimeTabScope({
    super.key,
    required this.show,
    required this.view,
    required super.child,
  });

  static V3TimeTabScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<V3TimeTabScope>();

  @override
  bool updateShouldNotify(V3TimeTabScope oldWidget) => view != oldWidget.view;
}
