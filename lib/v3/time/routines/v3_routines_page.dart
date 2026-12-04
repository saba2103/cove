import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../bills/v3_bill_sheets.dart' show openEditBill;
import '../../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_day_one.dart';
import '../../widgets/v3_widgets.dart';
import '../asks/ask_providers.dart' show v3AsksNowProvider;
import '../calendar/calendar_header.dart' show calendarBottomNav;
import '../sheets/v3_plan_sheet.dart' show timeSheetNow, timeSheetPeople;
import '../sheets/v3_routine_sheet.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import '../time_bought/time_bought_providers.dart';
import '../time_bought/v3_time_bought_block.dart';
import 'routine_reminder_sync.dart';
import 'routines_data.dart';
import 'v3_routine_form.dart';

/// The Routines page (`V3.7i`, Figma 486:31291): jobs at home, one owner
/// each, grouped by how often they run, with the All / Yours / Ancy's /
/// Together chips. A row opens the routine sheet's list variant (486:31426);
/// the round + opens New routine (486:31760). At the foot, the Time bought
/// block (V3.7j) when a bill buys time.
class V3RoutinesPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/time/routines';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_routines_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_routines_back');
  static const ValueKey<String> addKey = ValueKey<String>('v3_routines_add');
  static const ValueKey<String> chipsKey = ValueKey<String>(
    'v3_routines_chips',
  );
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_routines_empty',
  );
  static const ValueKey<String> emptyAddKey = ValueKey<String>(
    'v3_routines_empty_add',
  );
  static const ValueKey<String> dayOneHandOverKey = ValueKey<String>(
    'v3_routines_day_one_hand_over',
  );
  static const ValueKey<String> loadingKey = ValueKey<String>(
    'v3_routines_loading',
  );
  static const ValueKey<String> errorKey = ValueKey<String>(
    'v3_routines_error',
  );
  static ValueKey<String> chipKey(RoutineFilter f) =>
      ValueKey<String>('v3_routines_chip_${f.name}');
  static ValueKey<String> groupKey(RoutineGroup g) =>
      ValueKey<String>('v3_routines_group_${g.name}');
  static ValueKey<String> rowKey(String id) =>
      ValueKey<String>('v3_routines_row_$id');
  static const ValueKey<String> handOverLineKey = ValueKey<String>(
    'v3_routines_hand_over_line',
  );

  final bool hasBottomNav;
  final RoutineFilter initialFilter;

  const V3RoutinesPage({
    super.key,
    this.hasBottomNav = true,
    this.initialFilter = RoutineFilter.all,
  });

  static Future<void> push(BuildContext context) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => const V3RoutinesPage(),
        ),
      );

  @override
  ConsumerState<V3RoutinesPage> createState() => _V3RoutinesPageState();
}

class _V3RoutinesPageState extends ConsumerState<V3RoutinesPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  late RoutineFilter _filter = widget.initialFilter;

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(syncActiveHomeRoutineReminders(ref));
    });
  }

  void _add(BuildContext context) =>
      unawaited(V3RoutineForm.show(context, toastHost: _toastHost(context)));

  void _open(BuildContext context, String id) => unawaited(
    V3RoutineSheet.show(
      context,
      routineEventId: id,
      fromList: true,
      toastHost: _toastHost(context),
    ),
  );

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    // Reminders follow every change to the rows (item 6).
    ref.listen(v3TimeSourcesProvider, (_, next) {
      if (next.hasValue) unawaited(syncActiveHomeRoutineReminders(ref));
    });
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }

  Widget _buildPage(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final asks = ref.watch(v3AsksNowProvider);
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final RoutinesPageData? data = sources.hasValue && !sources.hasError
        ? computeRoutinesPage(
            sources: sources.value!,
            people: people,
            today: today,
            now: now.instant,
            filter: _filter,
            asks: asks,
          )
        : null;
    // Day one (486:35973) only while there are no routines at all.
    final dayOne = data != null && data.isEmpty;

    final header = _sorted(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              V3SavingBackButton(
                key: V3RoutinesPage.backKey,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              if (!dayOne)
                Transform.translate(
                  offset: const Offset(V3Space.xs, 0),
                  child: V3HeaderIconButton.add(
                    key: V3RoutinesPage.addKey,
                    semanticLabel: 'Add a routine',
                    onTap: () => _add(context),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.sm),
          V3PageHeader(
            title: 'Routines',
            subtitle: dayOne
                ? null
                : 'Jobs at home. One owner each, from noticing to done.',
          ),
        ],
      ),
    );

    Widget content;
    if (sources.hasError) {
      // NO-FRAME: Routines error line (the Time page's one grey line).
      content = Text(
        "Can't show your routines right now.",
        key: V3RoutinesPage.errorKey,
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      );
    } else if (data == null) {
      content = const SizedBox(
        key: V3RoutinesPage.loadingKey,
        height: V3Size.rowHeight,
      );
    } else {
      content = data.isEmpty
          ? _DayOne(
              onAdd: () => _add(context),
              onHandOver: () => _toastHost(context)?.show(
                const CoveToastEntry(
                  message: 'Add a routine first, then hand it over',
                ),
              ),
            )
          : _body(context, data, people);
      final bought = ref.watch(v3TimeBoughtProvider);
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          content,
          if (!bought.isEmpty)
            _sorted(
              20,
              Padding(
                padding: const EdgeInsets.only(top: V3Space.lg),
                child: V3TimeBoughtBlock(
                  data: bought,
                  onOpenBill: (id) => unawaited(
                    openEditBill(context, id, toastHost: _toastHost(context)),
                  ),
                ),
              ),
            ),
          if (!data.isEmpty)
            _sorted(
              21,
              Padding(
                padding: const EdgeInsets.only(top: V3Space.lg),
                child: Text(
                  'Tap one to hand it over. Owners get the reminders.',
                  key: V3RoutinesPage.handOverLineKey,
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
              ),
            ),
        ],
      );
    }

    return V3Scaffold(
      key: V3RoutinesPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.md,
      header: header,
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: today,
      ),
      body: content,
    );
  }

  Widget _body(
    BuildContext context,
    RoutinesPageData data,
    V3TimePeople people,
  ) {
    final filters = [
      RoutineFilter.all,
      RoutineFilter.yours,
      if (people.partnerId != null) RoutineFilter.partner,
      RoutineFilter.together,
    ];
    final chips = SingleChildScrollView(
      key: V3RoutinesPage.chipsKey,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final f in filters) ...[
            V3Chip(
              key: V3RoutinesPage.chipKey(f),
              label: routineFilterLabel(f, people),
              count: data.counts[f],
              variant: V3ChipVariant.filter,
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
            ),
            const SizedBox(width: V3Space.sm),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sorted(2, chips),
        const SizedBox(height: V3Space.md),
        for (var g = 0; g < data.groups.length; g++)
          _sorted(
            3.0 + g,
            Padding(
              padding: EdgeInsets.only(top: g == 0 ? 0 : V3Space.lg),
              child: _Group(
                key: V3RoutinesPage.groupKey(data.groups[g].$1),
                group: data.groups[g].$1,
                rows: data.groups[g].$2,
                peopleOf: (owner) => timeSheetPeople(ref, owner),
                onTap: (id) => _open(context, id),
              ),
            ),
          ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  final RoutineGroup group;
  final List<RoutineListRow> rows;
  final List<V3AvatarPerson> Function(V3TimeOwner) peopleOf;
  final ValueChanged<String> onTap;

  const _Group({
    super.key,
    required this.group,
    required this.rows,
    required this.peopleOf,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      V3Section(label: group.label, readout: '${rows.length}'),
      for (var i = 0; i < rows.length; i++)
        _Row(
          key: V3RoutinesPage.rowKey(rows[i].id),
          row: rows[i],
          people: peopleOf(rows[i].owner),
          showSeparator: i < rows.length - 1,
          onTap: () => onTap(rows[i].id),
        ),
    ],
  );
}

class _Row extends StatelessWidget {
  final RoutineListRow row;
  final List<V3AvatarPerson> people;
  final bool showSeparator;
  final VoidCallback onTap;

  const _Row({
    super.key,
    required this.row,
    required this.people,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final monthly = row.input.frequency == RoutineFrequency.monthly;
    final time = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          row.timeMain,
          style: V3Text.monoAmount.copyWith(color: V3Colors.ink),
        ),
        Text(
          row.timeSmall,
          style: V3Text.monoCaps.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
    final sub = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(row.title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text.rich(
          TextSpan(
            children: [
              ...V3InlineMonoText.buildSpans(
                input: row.frequencyLine,
                prose: sub,
                mono: sub.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (row.status != null) ...[
                const TextSpan(text: ' · '),
                TextSpan(
                  text: row.status,
                  style: row.statusBurnt
                      ? sub.copyWith(color: V3Colors.burnt)
                      : null,
                ),
              ],
            ],
          ),
          style: sub,
        ),
      ],
    );
    final avatars = ExcludeSemantics(
      child: V3AvatarStack(people: people, size: V3AvatarSize.s28),
    );
    final when = monthly
        ? 'On the ${row.timeMain}${row.timeSmall.toLowerCase()}'
        : '${row.timeMain} ${row.timeSmall}';
    final label = [row.title, when, row.frequencyLine, ?row.status].join('. ');
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: V3Space.cardPadding,
                ),
                child: scaled
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: time),
                              avatars,
                            ],
                          ),
                          const SizedBox(height: V3Space.xs),
                          words,
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: _kTimeColumn, child: time),
                          Expanded(child: words),
                          const SizedBox(width: V3Space.gridGap),
                          Padding(
                            padding: const EdgeInsets.only(top: V3Space.sm),
                            child: avatars,
                          ),
                        ],
                      ),
              ),
            ),
            if (showSeparator)
              Container(height: V3Size.hairline, color: V3Colors.line),
          ],
        ),
      ),
    );
  }
}

/// The words start 58dp in (486:31291 rows).
const double _kTimeColumn = V3Space.xl + V3Space.lg + V3Space.xxs;

/// Day one (486:35973): no routines yet.
class _DayOne extends StatelessWidget {
  final VoidCallback onAdd;
  final VoidCallback onHandOver;
  const _DayOne({required this.onAdd, required this.onHandOver});

  @override
  Widget build(BuildContext context) => V3DayOneBody(
    key: V3RoutinesPage.emptyKey,
    // PHASE 9: the routines illustration (486:35973).
    picture: V3IconKey.repeat,
    headline: 'Jobs at home, shared fairly',
    line:
        'One owner each, from noticing to done. Only the owner gets the reminder.',
    steps: [
      V3DayOneStep(
        key: V3RoutinesPage.emptyAddKey,
        icon: V3IconKey.repeat,
        title: 'Add a routine',
        subtitle: 'Dinner, laundry, the plants.',
        onTap: onAdd,
      ),
      // The prototype's step: nothing to hand over yet, so a toast says so.
      V3DayOneStep(
        key: V3RoutinesPage.dayOneHandOverKey,
        icon: V3IconKey.user,
        title: 'Hand one over',
        subtitle: 'Just tonight, or from now on.',
        onTap: onHandOver,
      ),
    ],
  );
}
