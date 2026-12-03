import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/app_shell.dart';
import '../../add/v3_add.dart';
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../shell/v3_shell.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'calendar_day_data.dart';
import 'calendar_providers.dart';
import 'v3_calendar_day_page.dart';
import 'v3_calendar_month_page.dart';
import 'v3_calendar_week_page.dart';

// The parts the Calendar Day, Week and Month pages share (`V3.7d`, `V3.7e`):
// the who pill and its menu, the Day / Week / Month control and the nav bar.

/// The three calendar views.
enum V3CalendarView { day, week, month }

/// Keys shared by the three views.
abstract final class V3CalendarKeys {
  static const ValueKey<String> whoPill = ValueKey<String>(
    'v3_calendar_who_pill',
  );
  static const ValueKey<String> whoMenu = ValueKey<String>(
    'v3_calendar_who_menu',
  );
  static ValueKey<String> whoOption(V3CalendarWho who) =>
      ValueKey<String>('v3_calendar_who_${who.name}');
  static ValueKey<String> view(String view) =>
      ValueKey<String>('v3_calendar_view_$view');
}

/// Swaps the calendar page for [view] on [day], with no slide, so the views
/// read as one page. The selected day carries over.
void openCalendarView(
  BuildContext context,
  V3CalendarView view,
  DateTime day, {
  ValueChanged<DateTime>? onDayChanged,
}) {
  final d = civilDate(day);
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

/// The who pill ("Both" with two avatars, "You", "Ancy") and its menu.
class V3CalendarWhoPill extends ConsumerStatefulWidget {
  const V3CalendarWhoPill({super.key});

  @override
  ConsumerState<V3CalendarWhoPill> createState() => _V3CalendarWhoPillState();
}

class _V3CalendarWhoPillState extends ConsumerState<V3CalendarWhoPill> {
  final GlobalKey _anchorKey = GlobalKey();

  Future<void> _open(BuildContext context) async {
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final rect = box == null
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final header = ref.read(v3HomeHeaderProvider);
    final people = ref.read(v3TimePeopleProvider);
    final current = ref.read(v3CalendarWhoProvider);
    final picked = await showV3WhoMenu(
      context,
      anchor: rect,
      current: current,
      viewer: header.viewer,
      partner: header.partner,
      partnerName: people.partnerName ?? 'Your partner',
    );
    if (picked != null && picked != current) {
      await ref.read(v3CalendarWhoProvider.notifier).set(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final who = ref.watch(v3CalendarWhoProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final label = switch (who) {
      V3CalendarWho.both => 'Both',
      V3CalendarWho.viewer => 'You',
      V3CalendarWho.partner => people.partnerName ?? 'Your partner',
    };
    final avatars = switch (who) {
      V3CalendarWho.both => [header.viewer, ?header.partner],
      V3CalendarWho.viewer => [header.viewer],
      V3CalendarWho.partner => [header.partner ?? header.viewer],
    };
    return Semantics(
      button: true,
      label: 'Showing $label. Change who is shown',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: GestureDetector(
        key: V3CalendarKeys.whoPill,
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Center(
            child: Container(
              key: _anchorKey,
              padding: const EdgeInsets.fromLTRB(
                V3Space.xs,
                V3Space.xs,
                V3Space.gridGap,
                V3Space.xs,
              ),
              decoration: CoveShape.decoration(
                V3Radius.pill,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3AvatarStack(people: avatars, size: V3AvatarSize.s24),
                  // Narrow phones keep the weekday on one line: the pill
                  // drops its word (the screen reader still says it).
                  if (MediaQuery.sizeOf(context).width >=
                      V3Size.whoPillLabelMinWidth) ...[
                    const SizedBox(width: V3Space.navPadding),
                    Text(
                      label,
                      style: V3Text.pill.copyWith(color: V3Colors.ink),
                    ),
                  ],
                  const SizedBox(width: V3Space.navPadding),
                  V3Icons.of(
                    V3IconKey.chevronDown,
                    size: V3Size.chevron,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The who menu under [anchor]. Without [includeBoth] it offers one person
/// at a time (the Habits page, `V3.7k`).
Future<V3CalendarWho?> showV3WhoMenu(
  BuildContext context, {
  required Rect anchor,
  required V3CalendarWho current,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
  required String partnerName,
  bool includeBoth = true,
}) => showGeneralDialog<V3CalendarWho>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close',
  barrierColor: V3Colors.scrim,
  transitionDuration: const Duration(milliseconds: 160),
  pageBuilder: (dialogContext, _, _) => _WhoMenu(
    anchor: anchor,
    current: current,
    viewer: viewer,
    partner: partner,
    partnerName: partnerName,
    includeBoth: includeBoth,
    onPick: (w) => Navigator.of(dialogContext).pop(w),
  ),
);

class _WhoMenu extends StatelessWidget {
  final bool includeBoth;
  final Rect anchor;
  final V3CalendarWho current;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String partnerName;
  final ValueChanged<V3CalendarWho> onPick;

  const _WhoMenu({
    required this.anchor,
    required this.current,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    required this.onPick,
    this.includeBoth = true,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    Widget option(V3CalendarWho who, String label, List<V3AvatarPerson> p) {
      final on = who == current;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: () => onPick(who),
        child: GestureDetector(
          key: V3CalendarKeys.whoOption(who),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(who),
          child: Container(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            padding: const EdgeInsets.symmetric(horizontal: V3Space.gridGap),
            decoration: on
                ? CoveShape.decoration(
                    V3Radius.menuItem,
                    color: V3Colors.mist,
                    smoothing: V3Radius.smoothing,
                  )
                : null,
            child: Row(
              children: [
                V3AvatarStack(people: p, size: V3AvatarSize.s24),
                const SizedBox(width: V3Space.sheetTopPadding),
                Flexible(
                  child: Text(
                    label,
                    style: V3Text.rowTitle.copyWith(
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final menuWidth = V3Size.whoMenuWidth.clamp(0.0, size.width - V3Space.lg);
    return Stack(
      children: [
        Positioned(
          top: anchor.bottom + V3Space.sm,
          right: (size.width - anchor.right).clamp(
            V3Space.sm,
            size.width - menuWidth,
          ),
          width: menuWidth,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              key: V3CalendarKeys.whoMenu,
              padding: const EdgeInsets.all(V3Space.navPadding),
              decoration: CoveShape.decoration(
                V3Radius.sheet,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      V3Space.gridGap,
                      V3Space.sheetTopPadding,
                      V3Space.gridGap,
                      V3Space.navPadding,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'SHOW',
                        style: V3Text.tinyCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ),
                  ),
                  if (includeBoth)
                    option(V3CalendarWho.both, 'Both of you', [
                      viewer,
                      ?partner,
                    ]),
                  option(V3CalendarWho.viewer, 'You', [viewer]),
                  option(V3CalendarWho.partner, partnerName, [
                    partner ?? viewer,
                  ]),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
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
