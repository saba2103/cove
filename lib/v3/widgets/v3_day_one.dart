import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_icons.dart';
import 'v3_widget_card.dart';

/// One numbered row under "START HERE" on a Day one page.
class V3DayOneStep {
  final Key? key;
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const V3DayOneStep({
    this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
}

/// The Day one body shared by the tab pages (Bills 486:35777, Loans
/// 486:35826, Time 486:35924, Routines 486:35973, Habits 486:36024; the same
/// pattern as To-do 486:36075 and Documents 486:36175): the picture place, a
/// headline, one line, "START HERE", the numbered rows and an optional note.
///
/// The picture place holds a v3 line icon at the illustration's height:
/// `V3Illustration` throws in release builds until Phase 9 ships the art.
class V3DayOneBody extends StatelessWidget {
  /// PHASE 9: the tab's illustration replaces this line icon.
  final V3IconKey picture;
  final String headline;
  final String line;
  final List<V3DayOneStep> steps;
  final String? note;

  const V3DayOneBody({
    super.key,
    required this.picture,
    required this.headline,
    required this.line,
    required this.steps,
    this.note,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: V3Size.illustrationMedium,
        child: Align(
          alignment: Alignment.centerLeft,
          child: V3Icons.of(
            picture,
            size: V3Size.illustrationSmall,
            color: V3Colors.ink,
            excludeFromSemantics: true,
          ),
        ),
      ),
      const SizedBox(height: V3Space.pageMargin),
      Semantics(
        header: true,
        child: Text(
          headline,
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
      ),
      const SizedBox(height: V3Space.navPadding),
      Text(line, style: V3Text.secondary.copyWith(color: V3Colors.graphite)),
      const SizedBox(height: V3Space.pickerSectionTop),
      Semantics(
        header: true,
        child: Text(
          'START HERE',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
      ),
      const SizedBox(height: V3Space.gridGap),
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(height: V3Space.sheetTopPadding),
        V3StepCard(
          key: steps[i].key,
          icon: steps[i].icon,
          title: steps[i].title,
          subtitle: steps[i].subtitle,
          step: (i + 1).toString().padLeft(2, '0'),
          onTap: steps[i].onTap,
        ),
      ],
      if (note != null) ...[
        const SizedBox(height: V3Space.lg),
        Text(note!, style: V3Text.small.copyWith(color: V3Colors.midText)),
      ],
    ],
  );
}

/// A day-one start row (the Accounts and cards step card, V3.5e).
/// A numbered "START HERE" card of a Day one page (To-do 486:36075, Mood
/// 486:36124).
class V3StepCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String step;
  final VoidCallback onTap;

  /// The line icon in the illustration's place (Phase 9 ships the art).
  final V3IconKey icon;

  const V3StepCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.step,
    required this.onTap,
    this.icon = V3IconKey.tasks,
  });

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    // PHASE 9: small to-do illustration in place of this line icon.
    final plate = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      alignment: Alignment.center,
      child: V3Icons.of(
        icon,
        size: V3Size.fabIcon,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
    );
    final badge = Text(
      step,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.midText,
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: subtitle,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $step: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [plate, const Spacer(), badge]),
                  const SizedBox(height: V3Space.sm),
                  words,
                ],
              )
            : Row(
                children: [
                  plate,
                  const SizedBox(width: V3Space.cardPadding),
                  Expanded(child: words),
                  const SizedBox(width: V3Space.sm),
                  badge,
                ],
              ),
      ),
    );
  }
}
