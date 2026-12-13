import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_add.dart';
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import '../sheets/v3_plan_sheet.dart';
import 'calendar_agenda.dart';
import 'calendar_day_data.dart';
import 'calendar_header.dart';
import 'calendar_providers.dart';
import 'calendar_range_data.dart';
import 'v3_calendar_week_page.dart' show kCalendarSwipeVelocity;
import '../../view/v3_view.dart' show V3View;
import '../time_empty.dart';
import '../../view/partner_words.dart';

/// The Calendar Month page (`V3.7e`; Figma 486:27237, 486:29576): the grid
/// with its dots and, under it, the selected day.
class V3CalendarMonthPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_calendar_month');
  static const ValueKey<String> gridKey = ValueKey<String>(
    'v3_calendar_month_grid',
  );
  static const ValueKey<String> legendKey = ValueKey<String>(
    'v3_calendar_month_legend',
  );
  static const ValueKey<String> emptyAddKey = ValueKey<String>(
    'v3_calendar_month_empty_add',
  );
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_calendar_month_empty',
  );
  static const ValueKey<String> prevKey = ValueKey<String>(
    'v3_calendar_month_prev',
  );
  static const ValueKey<String> nextKey = ValueKey<String>(
    'v3_calendar_month_next',
  );
  static const ValueKey<String> selectedKey = ValueKey<String>(
    'v3_calendar_month_selected',
  );
  static const ValueKey<String> openDayKey = ValueKey<String>(
    'v3_calendar_month_open_day',
  );
  static const ValueKey<String> noPlansKey = ValueKey<String>(
    'v3_calendar_month_no_plans',
  );
  static ValueKey<String> cellKey(DateTime d) =>
      ValueKey<String>('v3_calendar_month_cell_${isoDate(d)}');

  /// The selected day (civil date); null is today.
  final DateTime? initialDay;
  final ValueChanged<DateTime>? onDayChanged;
  final bool hasBottomNav;

  /// The Time tab's controller (tap Time again to go to the top).
  final ScrollController? scrollController;

  /// Test hooks; null opens the real destinations.
  final void Function(V3CalendarView view, DateTime day)? onOpenView;
  final ValueChanged<V3AgendaPlan>? onOpenPlan;

  const V3CalendarMonthPage({
    super.key,
    this.initialDay,
    this.onDayChanged,
    this.hasBottomNav = true,
    this.scrollController,
    this.onOpenView,
    this.onOpenPlan,
  });

  @override
  ConsumerState<V3CalendarMonthPage> createState() =>
      _V3CalendarMonthPageState();
}

class _V3CalendarMonthPageState extends ConsumerState<V3CalendarMonthPage> {
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDay;
    _day = d == null ? null : civilDate(d);
  }

  void _select(DateTime d) {
    setState(() => _day = civilDate(d));
    widget.onDayChanged?.call(civilDate(d));
  }

  void _openView(V3CalendarView view, DateTime day) {
    if (widget.onOpenView != null) return widget.onOpenView!(view, day);
    openCalendarView(context, view, day, onDayChanged: widget.onDayChanged);
  }

  void _openPlan(V3AgendaPlan plan, DateTime day) {
    if (widget.onOpenPlan != null) return widget.onOpenPlan!(plan);
    unawaited(V3PlanSheet.show(context, planId: plan.planId));
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(v3CalendarTodayProvider);
    final day = _day ?? today;
    final first = DateTime.utc(day.year, day.month);
    final people = ref.watch(v3TimePeopleProvider);
    final hasPartner = people.partnerId != null;
    final partnerName = people.partnerName ?? kYourPartner;
    final month = ref.watch(v3CalendarMonthDataProvider(first));
    final selected = ref.watch(v3CalendarAgendaDayProvider(day));
    final plansFailed = ref.watch(v3PartnerPlansFailedProvider);
    final retry = ref.watch(v3PartnerPlansRetryProvider);
    final monthEmpty = month.value?.isEmpty ?? false;
    // 692:41989: "Ancy's month · 8 plans" in the partner's view.
    final lead =
        hasPartner && ref.watch(v3CalendarWhoProvider) == V3View.partner
        ? partnerViewSub(partnerName, 'month')
        : null;

    final header = _sorted(
      1,
      V3PageHeader(
        title: monthLong(day.month),
        fitTitle: true,
        subtitle: lead == null
            ? (month.value?.subtitle ?? '${day.year}')
            : (month.value?.subtitleLed(lead) ?? lead),
        trailing: hasPartner ? const V3CalendarWhoPill() : null,
      ),
    );

    return V3Scaffold(
      key: V3CalendarMonthPage.pageKey,
      controller: widget.scrollController,
      onRefresh: plansFailed ? retry : null,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerGap,
      header: header,
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: day,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sorted(
            1.5,
            V3CalendarViewTabs(
              selected: V3CalendarView.month,
              onTap: (v) => _openView(v, day),
            ),
          ),
          if (plansFailed)
            _sorted(
              1.8,
              V3PartnerPlansErrorCard(partnerName: partnerName, onRetry: retry),
            ),
          if (month.value case final V3CalendarMonthData m) ...[
            _sorted(
              2,
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() < kCalendarSwipeVelocity) return;
                  _select(addMonthsKeepingDay(day, v < 0 ? 1 : -1));
                },
                child: _MonthGrid(
                  key: V3CalendarMonthPage.gridKey,
                  data: m,
                  selected: day,
                  onSelect: _select,
                ),
              ),
            ),
            _sorted(
              2.5,
              _Legend(
                empty: m.isEmpty,
                onPrev: () => _select(addMonthsKeepingDay(day, -1)),
                onNext: () => _select(addMonthsKeepingDay(day, 1)),
              ),
            ),
            // An empty month (692:42682; `V3.17i`).
            // NO-FRAME: placed under the grid (the frame has no grid).
            if (m.isEmpty)
              _sorted(
                2.6,
                Padding(
                  padding: const EdgeInsets.only(top: V3Space.md),
                  child: V3TimeEmpty(
                    key: V3CalendarMonthPage.emptyKey,
                    title: emptyMonthTitle(m.title),
                    line: kEmptyMonthLine,
                    actionLabel: 'Add a plan',
                    actionKey: V3CalendarMonthPage.emptyAddKey,
                    onAction: () => unawaited(
                      V3AddFlow.show(
                        context,
                        anchor: day,
                        initialType: V3AddType.plan,
                      ),
                    ),
                  ),
                ),
              ),
          ] else
            const SizedBox(height: V3Size.rowHeight),
          if (selected.value case final V3AgendaDay a)
            _sorted(
              3,
              _SelectedDay(
                key: V3CalendarMonthPage.selectedKey,
                day: a,
                monthEmpty: monthEmpty,
                body: V3AgendaBody(
                  day: a,
                  who: ref.watch(v3CalendarWhoProvider),
                  viewer: ref.watch(v3HomeHeaderProvider).viewer,
                  partner: ref.watch(v3HomeHeaderProvider).partner,
                  partnerName: ref.watch(v3TimePeopleProvider).partnerName,
                  onPlan: (p) => _openPlan(p, a.day),
                ),
                onOpenDay: () => _openView(V3CalendarView.day, a.day),
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Grid
// =============================================================================

class _MonthGrid extends StatelessWidget {
  final V3CalendarMonthData data;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  const _MonthGrid({
    super.key,
    required this.data,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (var i = 0; i < data.leading; i++) const SizedBox.shrink(),
      for (final c in data.cells)
        _MonthCell(
          key: V3CalendarMonthPage.cellKey(c.day),
          info: c,
          selected: c.day == selected,
          onTap: () => onSelect(c.day),
        ),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (final l in 'MTWTFSS'.split(''))
                  Expanded(
                    child: Center(
                      child: Text(
                        l,
                        style: V3Text.tinyCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.xs),
          for (var r = 0; r < cells.length; r += 7)
            Padding(
              padding: const EdgeInsets.only(top: V3Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = r; c < r + 7; c++) Expanded(child: cells[c]),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthCell extends StatelessWidget {
  final V3WeekStripDay info;
  final bool selected;
  final VoidCallback onTap;

  const _MonthCell({
    super.key,
    required this.info,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c) => Container(
      width: V3Space.xs,
      height: V3Space.xs,
      margin: const EdgeInsets.symmetric(horizontal: V3Size.avatarRing / 2),
      decoration: ShapeDecoration(shape: const CircleBorder(), color: c),
    );
    final past = info.isPast;
    final dots = <Widget>[
      if (past && (info.hasPlan || info.hasBigDay)) dot(V3Colors.mid),
      if (!past && info.hasBigDay) dot(V3Colors.burnt),
      if (!past && info.hasPlan) dot(V3Colors.ink),
      if (!past && info.hasPaymentDue)
        Text('₹', style: V3Text.monoCaps.copyWith(color: V3Colors.midText)),
    ];
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: info.semanticsFor(selected: selected),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          padding: const EdgeInsets.symmetric(vertical: V3Space.navPadding),
          decoration: selected
              ? CoveShape.decoration(
                  V3Radius.iconPlate,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                )
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${info.day.day}',
                  style: V3Text.monoMonthDate.copyWith(
                    color: info.isToday
                        ? V3Colors.burnt
                        : past
                        ? V3Colors.midText
                        : V3Colors.ink,
                  ),
                ),
                const SizedBox(height: V3Space.xs),
                SizedBox(
                  height: scaler.scale(
                    V3Text.monoCaps.fontSize! * V3Text.monoCaps.height!,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: dots,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Plans, Over, Big day, Due" with the month arrows on the right; a month
/// with nothing in it keeps only the arrows (its words sit under them).
class _Legend extends StatelessWidget {
  final bool empty;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const _Legend({
    required this.empty,
    required this.onPrev,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final small = V3Text.small.copyWith(color: V3Colors.graphite);
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: V3Space.xs),
        Text(label, style: small),
      ],
    );
    Widget dot(Color c) => Container(
      width: V3Space.navPadding,
      height: V3Space.navPadding,
      decoration: ShapeDecoration(shape: const CircleBorder(), color: c),
    );
    // NO-FRAME: the month arrows (the frame has none; the prompt asks for
    // them). Plain chevrons beside the legend.
    Widget arrow(Key key, V3IconKey icon, String label, VoidCallback onTap) =>
        Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox.square(
              dimension: V3Size.minTapTarget,
              child: Center(
                child: V3Icons.of(
                  icon,
                  size: V3Size.chevron,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        );
    final Widget left = empty
        ? const SizedBox.shrink()
        : ExcludeSemantics(
            key: V3CalendarMonthPage.legendKey,
            child: Wrap(
              spacing: V3Space.md,
              runSpacing: V3Space.xs,
              children: [
                item(dot(V3Colors.ink), 'Plans'),
                item(dot(V3Colors.mid), 'Over'),
                item(dot(V3Colors.burnt), 'Big day'),
                item(
                  Text(
                    '₹',
                    style: V3Text.monoCaps.copyWith(color: V3Colors.midText),
                  ),
                  'Due',
                ),
              ],
            ),
          );
    final arrows = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        arrow(
          V3CalendarMonthPage.prevKey,
          V3IconKey.chevronLeft,
          'Last month',
          onPrev,
        ),
        arrow(
          V3CalendarMonthPage.nextKey,
          V3IconKey.chevronRight,
          'Next month',
          onNext,
        ),
      ],
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: V3Space.sm),
            child: left,
          ),
          Align(alignment: Alignment.centerRight, child: arrows),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: left),
        arrows,
      ],
    );
  }
}

// =============================================================================
// The selected day
// =============================================================================

class _SelectedDay extends StatelessWidget {
  final V3AgendaDay day;

  /// The month says it has no plans; the day does not say it again.
  final bool monthEmpty;
  final Widget body;
  final VoidCallback onOpenDay;

  const _SelectedDay({
    super.key,
    required this.day,
    required this.body,
    required this.onOpenDay,
    this.monthEmpty = false,
  });

  @override
  Widget build(BuildContext context) {
    final n = day.plans.length;
    final readout = [
      if (day.isToday) 'Today',
      if (n > 0) plansCount(n),
    ].join(' · ');
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(
            label: dayMonthShort(day.day),
            trailing: readout.isEmpty
                ? null
                : V3InlineMonoText(
                    text: readout,
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
          ),
          const SizedBox(height: V3Space.cardPadding),
          if (n == 0 && day.gifts.isEmpty && !monthEmpty) ...[
            // Prototype calMonth: a day with no plans.
            Text(
              'No plans. A good day to keep free.',
              key: V3CalendarMonthPage.noPlansKey,
              style: secondary,
            ),
            if (day.lines.isNotEmpty)
              const SizedBox(height: V3Space.sheetTopPadding),
          ],
          body,
          Align(
            alignment: Alignment.centerRight,
            child: Semantics(
              button: true,
              label: 'Open the day',
              excludeSemantics: true,
              onTap: onOpenDay,
              child: GestureDetector(
                key: V3CalendarMonthPage.openDayKey,
                behavior: HitTestBehavior.opaque,
                onTap: onOpenDay,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.minTapTarget,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: Text('Open the day', style: secondary)),
                      const SizedBox(width: V3Space.xs),
                      V3Icons.of(
                        V3IconKey.arrowRight,
                        size: V3Size.linkArrow,
                        color: V3Colors.graphite,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
