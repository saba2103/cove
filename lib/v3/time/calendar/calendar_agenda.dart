import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_page_data.dart' show V3TimeOwner;
import 'calendar_day_data.dart';
import 'calendar_range_data.dart';
import 'calendar_timeline.dart' show V3HabitMarkCircle;

// The parts of a day as a list (`V3.7e`, 486:27037 to 486:27215 and
// 486:27407): plan cards with their time on the left, the gift row and the
// small lines. The Week page shows them per day; the Month page under the
// grid.

/// The time column on the left of a plan (486:27043, 58dp) and its gap.
const double kAgendaTimeWidth = 58;

/// Keys for the agenda parts.
abstract final class V3AgendaKeys {
  static ValueKey<String> plan(String id, DateTime day) =>
      ValueKey<String>('v3_agenda_plan_${id}_${day.toIso8601String()}');
  static ValueKey<String> line(V3AgendaLineKind kind, DateTime day) =>
      ValueKey<String>('v3_agenda_line_${kind.name}_${day.toIso8601String()}');
  static ValueKey<String> gift(String id) =>
      ValueKey<String>('v3_agenda_gift_$id');
}

/// Gifts, plans and lines of one day, top to bottom.
class V3AgendaBody extends StatelessWidget {
  final V3AgendaDay day;
  final V3CalendarWho who;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String? partnerName;
  final ValueChanged<V3AgendaPlan> onPlan;

  /// A week ahead or gone (692:41660): the time sits inside the card, before
  /// the faces, with no time column.
  final bool timeInCard;

  const V3AgendaBody({
    super.key,
    required this.day,
    required this.who,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    required this.onPlan,
    this.timeInCard = false,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      for (final g in day.gifts)
        _AgendaMarkRow(
          key: V3AgendaKeys.gift(g.planId),
          mark: V3Icons.of(
            V3IconKey.gift,
            size: V3Size.chevron + V3Space.xxs,
            color: V3Colors.burnt,
            excludeFromSemantics: true,
          ),
          child: Text(
            g.title,
            style: V3Text.calEvent.copyWith(color: V3Colors.ink),
          ),
        ),
      for (final p in day.plans)
        _AgendaPlanRow(
          key: V3AgendaKeys.plan(p.planId, day.day),
          plan: p,
          people: _people(p.owner),
          semantics: _planSemantics(p),
          onTap: () => onPlan(p),
          timeInCard: timeInCard,
        ),
      for (final l in day.lines)
        _AgendaMarkRow(
          key: V3AgendaKeys.line(l.kind, day.day),
          mark: _mark(l),
          trailing: l.kind == V3AgendaLineKind.due
              ? V3InlineMonoText(
                  text: l.amountText ?? '',
                  proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
                )
              : null,
          child: V3InlineMonoText(
            text: l.text,
            proseStyle: l.kind == V3AgendaLineKind.due
                ? V3Text.secondary.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.ink,
                  )
                : V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.sheetTopPadding),
          rows[i],
        ],
      ],
    );
  }

  /// Avatars on a card: the pair for a plan for both; one person's avatar
  /// only when both of you are shown (frame 9 drops it).
  List<V3AvatarPerson>? _people(V3TimeOwner o) => switch (o) {
    V3TimeOwner.both => [viewer, ?partner],
    _ when who != V3CalendarWho.together => null,
    V3TimeOwner.viewer => [viewer],
    V3TimeOwner.partner => partner == null ? null : [partner!],
    V3TimeOwner.other => null,
  };

  String _planSemantics(V3AgendaPlan p) {
    final whose = switch (p.owner) {
      V3TimeOwner.both => 'Both of you',
      V3TimeOwner.partner => partnerName ?? 'Your partner',
      _ => 'You',
    };
    return [
      'Plan',
      if (p.isBigDay) 'Big day',
      p.title,
      if (p.startMinute != null) 'at ${p.timeLabel}' else 'all day',
      whose,
      if (p.isOver) 'over',
    ].join(', ');
  }

  Widget _mark(V3AgendaLine l) => switch (l.kind) {
    V3AgendaLineKind.habits => V3HabitMarkCircle(
      mark: l.habitMark,
      done: l.done,
      target: l.target,
      size: V3Size.avatarTiny - V3Space.xxs,
    ),
    V3AgendaLineKind.spent => V3Icons.of(
      V3IconKey.wallet,
      size: V3Size.chevron,
      color: V3Colors.graphite,
      excludeFromSemantics: true,
    ),
    V3AgendaLineKind.free => V3Icons.of(
      V3IconKey.free,
      size: V3Size.chevron,
      color: V3Colors.good,
      excludeFromSemantics: true,
    ),
    V3AgendaLineKind.due => Text(
      '₹',
      style: V3Text.monoSmall.copyWith(color: V3Colors.graphite),
    ),
  };
}

bool _stacked(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// A line with a mark in the card column: the time column stays empty.
class _AgendaMarkRow extends StatelessWidget {
  final Widget mark;
  final Widget child;
  final Widget? trailing;

  const _AgendaMarkRow({
    super.key,
    required this.mark,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (!_stacked(context))
            const SizedBox(width: kAgendaTimeWidth + V3Space.sheetTopPadding),
          // 20dp square; grows taller for the ₹ mark at large text.
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.avatarTiny,
              maxWidth: V3Size.avatarTiny,
              minHeight: V3Size.avatarTiny,
            ),
            child: Center(child: mark),
          ),
          const SizedBox(width: V3Space.sheetTopPadding),
          Expanded(child: child),
          if (trailing != null) ...[
            const SizedBox(width: V3Space.sheetTopPadding),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// A plan: its start time on the left, the card on the right (486:27042).
class _AgendaPlanRow extends StatelessWidget {
  final V3AgendaPlan plan;
  final List<V3AvatarPerson>? people;
  final String semantics;
  final VoidCallback onTap;
  final bool timeInCard;

  const _AgendaPlanRow({
    super.key,
    required this.plan,
    required this.people,
    required this.semantics,
    required this.onTap,
    this.timeInCard = false,
  });

  @override
  Widget build(BuildContext context) {
    final time = Text(
      plan.timeLabel,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
    final tinted = plan.isTinted;
    final card = Container(
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      padding: const EdgeInsets.symmetric(
        horizontal: V3Space.gridGap,
        vertical: V3Space.sheetTopPadding,
      ),
      decoration: CoveShape.decoration(
        V3Radius.event,
        color: tinted ? V3Colors.planTint : V3Colors.planSolo,
        smoothing: V3Radius.smoothing,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (plan.isBigDay)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      V3Icons.of(
                        V3IconKey.flag,
                        size: V3Size.chevron - V3Space.xs,
                        color: V3Colors.burnt,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: V3Space.xs),
                      Text(
                        'BIG DAY',
                        style: V3Text.tinyCaps.copyWith(color: V3Colors.burnt),
                      ),
                    ],
                  ),
                Text(
                  plan.title,
                  style: V3Text.calEvent.copyWith(
                    color: tinted ? V3Colors.ink : V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
          if (timeInCard && plan.startMinute != null) ...[
            const SizedBox(width: V3Space.sm),
            time,
          ],
          if (people != null) ...[
            const SizedBox(width: V3Space.sm),
            V3AvatarStack(people: people!, size: V3AvatarSize.s20),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: timeInCard
            ? card
            : _stacked(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (plan.startMinute != null) ...[
                    time,
                    const SizedBox(height: V3Space.xs),
                  ],
                  card,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: kAgendaTimeWidth,
                    child: Padding(
                      padding: const EdgeInsets.only(top: V3Space.xs),
                      child: time,
                    ),
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: card),
                ],
              ),
      ),
    );
  }
}

/// The white card of a day or a week that is not now: FREE TOGETHER, HOW
/// IT WENT (entry 54; the Day page and the Week page).
class V3AgendaCard extends StatelessWidget {
  final String label;
  final Color labelColor;
  final String sentence;
  final List<Widget> children;

  const V3AgendaCard({
    super.key,
    required this.label,
    required this.labelColor,
    required this.sentence,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: V3Space.md),
    child: Semantics(
      container: true,
      label: sentence,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(V3Space.md),
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label.toUpperCase(),
              style: V3Text.widgetCaps.copyWith(color: labelColor),
            ),
            const SizedBox(height: V3Space.xs),
            ...children,
          ],
        ),
      ),
    ),
  );
}
