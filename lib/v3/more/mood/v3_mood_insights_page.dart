import 'package:flutter/material.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../charts/v3_tick_bar.dart';
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../view/v3_view.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';
import 'mood_insights.dart';
import 'mood_providers.dart';
import 'v3_mood_page.dart';
import 'v3_mood_widgets.dart';

/// The old **Mood insights** page (`V3.8f`). Since `V3.19f` (entry 33) Mood
/// opens on the insights, so this is the Mood page itself.
class V3MoodInsightsPage extends StatelessWidget {
  static const String routeName = V3MoodPage.routeName;
  static const ValueKey<String> pageKey = V3MoodPage.pageKey;
  static const ValueKey<String> backKey = V3MoodPage.backKey;
  static const ValueKey<String> mostlyKey = V3MoodWeekInsights.mostlyKey;
  static const ValueKey<String> checkInsKey = V3MoodWeekInsights.checkInsKey;
  static const ValueKey<String> goodOrGreatKey =
      V3MoodWeekInsights.goodOrGreatKey;
  static const ValueKey<String> legendKey = V3MoodWeekInsights.legendKey;
  static const ValueKey<String> feltMostKey = V3MoodWeekInsights.feltMostKey;
  static const ValueKey<String> standsOutKey = V3MoodWeekInsights.standsOutKey;
  static const ValueKey<String> goodThingsKey =
      V3MoodWeekInsights.goodThingsKey;
  static const ValueKey<String> footKey = V3MoodWeekInsights.footKey;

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
  }) => V3MoodPage.push(
    context,
    hasBottomNav: hasBottomNav,
    onSelectNavPlace: onSelectNavPlace,
  );

  @override
  Widget build(BuildContext context) => V3MoodPage(
    hasBottomNav: hasBottomNav,
    onSelectNavPlace: onSelectNavPlace,
  );
}

/// The week under Today on the Mood page (`V3.8f`, Figma 692:43034):
/// This week, mostly; Day by day (tap a day); Felt most; Stands out; Three
/// good things; the foot line. Shown from 3 check-ins
/// ([MoodInsights.enough]); under that the page shows "Not enough yet".
class V3MoodWeekInsights extends StatelessWidget {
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

  final MoodInsights insights;
  final V3MoodPeople people;
  final V3View view;

  /// Opens a day: yours ([mine] true) or your partner's.
  final void Function(DateTime day, {required bool mine})? onOpenDay;

  const V3MoodWeekInsights({
    super.key,
    required this.insights,
    required this.people,
    this.view = V3View.together,
    this.onOpenDay,
  });

  @override
  Widget build(BuildContext context) {
    final m = insights;
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final open = onOpenDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: V3Space.sm,
          children: [
            Semantics(
              header: true,
              child: Text('THIS WEEK, MOSTLY', style: caps),
            ),
            V3InlineMonoText(
              key: checkInsKey,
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
            key: goodOrGreatKey,
            text: 'Good or Great on ${m.goodOrGreat} of them.',
            proseStyle: graphite,
          ),
        ],
        const SizedBox(height: V3Space.xl),
        V3Section(
          label: 'Day by day',
          trailing: open == null
              ? null
              : Text(
                  'Tap a day',
                  style: V3Text.small.copyWith(color: V3Colors.graphite),
                ),
        ),
        const SizedBox(height: V3Space.md),
        V3MoodWeekView(
          week: m.week,
          viewer: people.viewer,
          partner: people.hasPartner && view != V3View.viewer
              ? people.partner
              : null,
          showViewer: view != V3View.partner,
          dotSize: V3Size.dayCircle,
          rowHeight: rowHeight,
          onOpenDay: open == null ? null : (d) => open(d, mine: true),
          onOpenPartnerDay: open == null ? null : (d) => open(d, mine: false),
        ),
        const SizedBox(height: V3Space.sm),
        _legend(context),
        if (m.feltMost.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          const V3Section(label: 'Felt most'),
          Column(
            key: feltMostKey,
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
            key: goodThingsKey,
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
          people.hasPartner && (m.allMineShared || view == V3View.partner)
              ? moodFootLine(todayShared: true)
              : moodFootLine(todayShared: false),
          key: footKey,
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
        key: mostlyKey,
        style: V3Text.headline.copyWith(color: V3Colors.ink),
      );
    }
    final words = moodMostlyWords(m.mostly);
    return Semantics(
      key: mostlyKey,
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
                  width: heroFace,
                  height: heroFace,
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
        key: legendKey,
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
          constraints: const BoxConstraints(minHeight: rowHeight),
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
    key: standsOutKey,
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
