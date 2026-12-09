import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../../../core/shape/cove_shape.dart';
import '../../../features/app_shell.dart';
import '../../add/v3_add.dart';
import '../../shell/v3_shell.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../view/v3_view_pill.dart';
import '../../widgets/v3_widgets.dart';
import '../time_occurrences.dart';
import '../v3_time_tab.dart';
import 'calendar_day_data.dart';
import 'v3_calendar_day_page.dart';
import 'v3_calendar_month_page.dart';
import 'v3_calendar_week_page.dart';

// The parts the Calendar Day, Week and Month pages share (`V3.7d`, `V3.7e`):
// the view switch, the Day / Week / Month control and the nav bar.

/// The three calendar views.
enum V3CalendarView { day, week, month }

/// Keys shared by the three views.
abstract final class V3CalendarKeys {
  /// The view switch's keys (`V3.15b`: the calendar uses the shared pill).
  static const ValueKey<String> whoPill = V3ViewKeys.pill;
  static const ValueKey<String> whoMenu = V3ViewKeys.menu;
  static ValueKey<String> whoOption(V3CalendarWho who) => V3ViewKeys.row(who);
  static ValueKey<String> view(String view) =>
      ValueKey<String>('v3_calendar_view_$view');
}

/// Swaps the calendar page for [view] on [day], with no slide, so the views
/// read as one page. The selected day carries over. On the Time tab the tab
/// swaps it in place (`V3.17a`); a pushed calendar replaces its route.
void openCalendarView(
  BuildContext context,
  V3CalendarView view,
  DateTime day, {
  ValueChanged<DateTime>? onDayChanged,
}) {
  final d = civilDate(day);
  final tab = V3TimeTabScope.maybeOf(context);
  if (tab != null) {
    tab.show(view, d);
    onDayChanged?.call(d);
    return;
  }
  final Widget page = switch (view) {
    V3CalendarView.day => V3CalendarDayPage(
      initialDay: d,
      onDayChanged: onDayChanged,
    ),
    V3CalendarView.week => V3CalendarWeekPage(
      initialDay: d,
      onDayChanged: onDayChanged,
    ),
    V3CalendarView.month => V3CalendarMonthPage(
      initialDay: d,
      onDayChanged: onDayChanged,
    ),
  };
  unawaited(
    Navigator.of(context).pushReplacement<void, void>(
      PageRouteBuilder<void>(
        settings: RouteSettings(name: '/v3/time/calendar/${view.name}'),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => page,
      ),
    ),
  );
}

/// The nav bar a calendar view shows when pushed outside the shell, or null.
Widget? calendarBottomNav(
  BuildContext context, {
  required bool hasBottomNav,
  required DateTime day,
}) {
  final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
  if (!hasBottomNav || insideShell) return null;
  return Semantics(
    sortKey: const OrdinalSortKey(20),
    container: true,
    explicitChildNodes: true,
    child: Builder(
      builder: (navContext) => V3Nav(
        selected: V3NavPlace.time,
        onSelect: (p) => _navSelect(navContext, p),
        onAdd: () => V3AddFlow.show(navContext, anchor: day),
      ),
    ),
  );
}

void _navSelect(BuildContext context, V3NavPlace place) {
  final nav = Navigator.of(context);
  if (place == V3NavPlace.time) {
    unawaited(nav.maybePop());
    return;
  }
  if (nav.canPop()) nav.popUntil((r) => r.isFirst);
  switch (place) {
    case V3NavPlace.home:
      AppShell.maybeNavigateTo(context, 'home');
    case V3NavPlace.money:
      AppShell.maybeNavigateTo(context, 'money');
    case V3NavPlace.time:
      break;
    case V3NavPlace.more:
      AppShell.maybeNavigateTo(context, 'more');
  }
}

/// The calendar's view switch (`V3.15b`): the shared [V3ViewPill] on the
/// Time tab's view. Together / Saba / Ancy, a menu under the pill.
class V3CalendarWhoPill extends StatelessWidget {
  const V3CalendarWhoPill({super.key});

  @override
  Widget build(BuildContext context) => const V3ViewPill();
}

class V3CalendarViewTabs extends StatelessWidget {
  final ValueChanged<V3CalendarView> onTap;
  final V3CalendarView selected;
  const V3CalendarViewTabs({
    super.key,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // The tabs keep the frame's 36dp; V3MinTapArea grows the target to 48.
    Widget tab(V3CalendarView id, String label, bool on) => Expanded(
      child: V3MinTapArea(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          onTap: on ? null : () => onTap(id),
          child: GestureDetector(
            key: V3CalendarKeys.view(id.name),
            behavior: HitTestBehavior.opaque,
            onTap: on ? null : () => onTap(id),
            child: Container(
              constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
              alignment: Alignment.center,
              decoration: on
                  ? CoveShape.decoration(
                      V3Radius.chip,
                      color: V3Colors.ink,
                      smoothing: V3Radius.smoothing,
                    )
                  : null,
              child: Text(
                label,
                style: V3Text.pill.copyWith(
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                  color: on ? V3Colors.paper : V3Colors.graphite,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(V3Space.xs),
      decoration: CoveShape.decoration(
        V3Radius.sheet,
        // The frames draw the track on the page grey, outlined (486:26393).
        color: V3Colors.bg,
        side: const BorderSide(color: V3Colors.line),
        smoothing: V3Radius.smoothing,
      ),
      child: Row(
        children: [
          tab(V3CalendarView.day, 'Day', selected == V3CalendarView.day),
          tab(V3CalendarView.week, 'Week', selected == V3CalendarView.week),
          tab(V3CalendarView.month, 'Month', selected == V3CalendarView.month),
        ],
      ),
    );
  }
}
