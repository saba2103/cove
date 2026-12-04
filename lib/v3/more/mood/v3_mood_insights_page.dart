import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/app_shell.dart' show AppShell;
import '../../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../../add/v3_inline_mono_text.dart';
import '../../charts/v3_tick_bar.dart';
import '../../home/home_headline.dart' show homeClockNowProvider;
import '../../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../../shell/v3_nav.dart';
import '../../shell/v3_shell.dart' show V3Shell;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';
import 'mood_insights.dart';
import 'mood_providers.dart';
import 'v3_mood_widgets.dart';

/// Cove v3 **Mood insights** (`V3.8f`, Figma 486:33348): the last 7 days,
/// your check-ins and your partner's shared ones. Read-only. There is no
/// range choice (the frame has none).
class V3MoodInsightsPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/mood/insights';
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_mood_insights_page',
  );
  static const ValueKey<String> backKey = ValueKey<String>(
    'v3_mood_insights_back',
  );
  static const ValueKey<String> mostlyKey = ValueKey<String>(
    'v3_mood_insights_mostly',
  );
  static const ValueKey<String> checkInsKey = ValueKey<String>(
    'v3_mood_insights_check_ins',
  );
  static const ValueKey<String> goodOrGreatKey = ValueKey<String>(
    'v3_mood_insights_good_or_great',
  );
  static const ValueKey<String> legendKey = ValueKey<String>(
    'v3_mood_insights_legend',
  );
  static const ValueKey<String> feltMostKey = ValueKey<String>(
    'v3_mood_insights_felt_most',
  );
  static const ValueKey<String> standsOutKey = ValueKey<String>(
    'v3_mood_insights_stands_out',
  );
  static const ValueKey<String> goodThingsKey = ValueKey<String>(
    'v3_mood_insights_good_things',
  );
  static const ValueKey<String> footKey = ValueKey<String>(
    'v3_mood_insights_foot',
  );

  /// The hero face (frame 56; the check-in's 52 face size).
  static const double heroFace = V3MoodControl.faceSize;

  /// "Day by day" rows and "Felt most" rows (frame 43 and 45 apart).
  static const double rowHeight = V3Size.rowMinHeight - V3Space.gridGap;

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3MoodInsightsPage({
    super.key,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3MoodInsightsPage(
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
      ),
    ),
  );

  @override
  ConsumerState<V3MoodInsightsPage> createState() => _V3MoodInsightsPageState();
}

class _V3MoodInsightsPageState extends ConsumerState<V3MoodInsightsPage> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.more) {
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.jumpTo(0);
        return;
      }
      if (nav.canPop()) {
        nav.maybePop();
      } else {
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    if (widget.onSelectNavPlace != null) return widget.onSelectNavPlace!(place);
    AppShell.maybeNavigateTo(context, switch (place) {
      V3NavPlace.home => 'home',
      V3NavPlace.money => 'money',
      V3NavPlace.time => 'day',
      V3NavPlace.more => 'more',
    });
  }

  Widget? _bottomBar(BuildContext context) {
    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return Builder(
      builder: (navContext) => V3Nav(
        selected: V3NavPlace.more,
        onSelect: (p) => _handleNavSelect(navContext, p),
        onAdd: () =>
            V3AddFlow.show(navContext, anchor: ref.read(homeClockNowProvider)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3MoodPeopleProvider);
    final insights = ref.watch(v3MoodInsightsProvider).value;
    final back = V3SavingBackButton(
      key: V3MoodInsightsPage.backKey,
      onTap: () => Navigator.of(context).maybePop(),
    );

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(alignment: Alignment.centerLeft, child: back),
        const SizedBox(height: V3Space.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Mood insights',
                      style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: people.hasPartner
                        ? 'Last 7 days · with ${people.partnerName}'
                        : 'Last 7 days',
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
            V3AvatarStack(
              people: [people.viewer, ?people.partner],
              size: V3AvatarSize.s32,
            ),
          ],
        ),
      ],
    );

    return V3Scaffold(
      key: V3MoodInsightsPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      headerGap: V3Space.lg,
      bottomBar: _bottomBar(context),
      header: header,
      body: insights == null
          ? const SizedBox.shrink()
          : _body(context, insights, people),
    );
  }

  Widget _body(BuildContext context, MoodInsights m, V3MoodPeople people) {
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: V3Space.sm,
          children: [
            Text('MOSTLY', style: caps),
            V3InlineMonoText(
              key: V3MoodInsightsPage.checkInsKey,
              text: moodCheckInsLabel(m.checkIns),
              proseStyle: caps,
              monoStyle: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.xs),
        _hero(m),
        if (m.enough) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3MoodInsightsPage.goodOrGreatKey,
            text: 'Good or Great on ${m.goodOrGreat} of them.',
            proseStyle: graphite,
          ),
        ],
        const SizedBox(height: V3Space.xl),
        const V3Section(label: 'Day by day'),
        const SizedBox(height: V3Space.md),
        V3MoodWeekView(
          week: m.week,
          viewer: people.viewer,
          partner: people.hasPartner ? people.partner : null,
          dotSize: V3Size.dayCircle,
          rowHeight: V3MoodInsightsPage.rowHeight,
        ),
        const SizedBox(height: V3Space.sm),
        _legend(context),
        if (m.feltMost.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          const V3Section(label: 'Felt most'),
          Column(
            key: V3MoodInsightsPage.feltMostKey,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < m.feltMost.length; i++)
                _feltRow(
                  context,
                  m.feltMost[i],
                  last: i == m.feltMost.length - 1,
                ),
            ],
          ),
        ],
        if (m.standsOut != null) ...[
          const SizedBox(height: V3Space.lg),
          _standsOut(m.standsOut!),
        ],
        if (m.goodThings.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          V3Section(
            label: 'Three good things',
            trailing: Text(
              'From your week',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
          Column(
            key: V3MoodInsightsPage.goodThingsKey,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < m.goodThings.length; i++)
                _goodRow(
                  m.goodThings[i],
                  people,
                  last: i == m.goodThings.length - 1,
                ),
            ],
          ),
        ],
        const SizedBox(height: V3Space.md),
        Text(
          people.hasPartner && m.allMineShared
              ? moodFootLine(todayShared: true)
              : moodFootLine(todayShared: false),
          key: V3MoodInsightsPage.footKey,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }

  /// "Good" with its face, "Okay and good" with both faces, or
  /// "Not enough yet".
  // NO-FRAME: "Not enough yet" (under 3 check-ins) and the tie ("Okay and
  // good" with both faces); the frame shows only one level.
  Widget _hero(MoodInsights m) {
    if (!m.enough) {
      return Text(
        'Not enough yet',
        key: V3MoodInsightsPage.mostlyKey,
        style: V3Text.headline.copyWith(color: V3Colors.ink),
      );
    }
    final words = moodMostlyWords(m.mostly);
    return Semantics(
      key: V3MoodInsightsPage.mostlyKey,
      label: 'Mostly $words',
      excludeSemantics: true,
      child: Wrap(
        spacing: V3Space.cardPadding,
        runSpacing: V3Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            words,
            style: V3Text.pageTitle.copyWith(
              color: V3Colors.ink,
              fontSize: V3Text.monoHero.fontSize,
              height: V3Text.monoHero.height,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final l in m.mostly) ...[
                if (l != m.mostly.first) const SizedBox(width: V3Space.sm),
                Container(
                  width: V3MoodInsightsPage.heroFace,
                  height: V3MoodInsightsPage.heroFace,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: V3Colors.moodLevels[l - 1],
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: const Size.square(V3Size.fabIcon),
                    painter: V3MoodFacePainter(level: l, color: V3Colors.paper),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// The colours named, so no level is known by its colour alone.
  Widget _legend(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final indent = large
        ? V3MoodWeekView.nameColumn + V3Space.lg
        : V3MoodWeekView.nameColumn;
    return ExcludeSemantics(
      child: Padding(
        key: V3MoodInsightsPage.legendKey,
        padding: EdgeInsetsDirectional.only(start: indent),
        child: Wrap(
          spacing: V3Space.gridGap,
          runSpacing: V3Space.xs,
          children: [
            for (var i = 0; i < 5; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: V3Space.sm,
                    height: V3Space.sm,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: V3Colors.moodLevels[i],
                    ),
                  ),
                  const SizedBox(width: V3Space.xs),
                  Text(
                    kMoodLevelNames[i],
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _divided(Widget child, {required bool last}) => DecoratedBox(
    decoration: BoxDecoration(
      border: last
          ? null
          : const Border(
              bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
            ),
    ),
    child: child,
  );

  /// One feeling: name, tick bar, "N times". Under large text the name
  /// sits above the bar so neither breaks mid-word.
  Widget _feltRow(BuildContext context, MoodFelt f, {required bool last}) {
    final large = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final name = Text(
      f.feeling,
      style: V3Text.rowTitle.copyWith(
        color: V3Colors.ink,
        fontWeight: FontWeight.w500,
      ),
    );
    final bar = V3TickBar(
      count: kMoodFeltTicks,
      filledShare: f.times / kMoodFeltTicks,
      height: V3Size.fabIcon,
      strokeWidth: V3Size.iconStroke,
      animateOnMount: false,
    );
    final times = V3InlineMonoText(
      text: moodTimesLabel(f.times),
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
    );
    return _divided(
      last: last,
      Semantics(
        label: '${f.feeling}, ${moodTimesLabel(f.times)}',
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: V3MoodInsightsPage.rowHeight,
          ),
          child: large
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      name,
                      const SizedBox(height: V3Space.xs),
                      Row(
                        children: [
                          bar,
                          const SizedBox(width: V3Space.gridGap),
                          Flexible(child: times),
                        ],
                      ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    Expanded(child: name),
                    bar,
                    SizedBox(
                      width: V3Size.rowMinHeight + V3Space.md,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: times,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // NO-FRAME: the detail wordings other than "Both Great." ("You Great,
  // Ancy Good.", "Ancy Great.", "Great."), built from the frame's card.
  Widget _standsOut(MoodStandsOut s) => V3WidgetCard(
    key: V3MoodInsightsPage.standsOutKey,
    padding: const EdgeInsets.all(V3Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'STANDS OUT',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          s.title,
          style: V3Text.planTitle.copyWith(
            color: V3Colors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        Text(
          s.detail,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    ),
  );

  Widget _goodRow(MoodGoodRow g, V3MoodPeople people, {required bool last}) {
    final who = g.mine ? 'You' : people.partnerName;
    final person = g.mine ? people.viewer : people.partner;
    return V3Row(
      title: g.body,
      titleWidget: Text(
        g.body,
        style: V3Text.rowTitle.copyWith(
          color: V3Colors.ink,
          fontWeight: FontWeight.w500,
        ),
      ),
      subLineWidget: V3InlineMonoText(
        text: '$who · ${moodDayShort(g.day)} ${g.day.day}',
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
      leading: person == null
          ? null
          : V3AvatarStack(people: [person], size: V3AvatarSize.s28),
      showSeparator: !last,
    );
  }
}
