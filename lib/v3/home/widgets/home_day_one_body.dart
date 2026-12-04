import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_add_picker_sheet.dart';
import '../../income/income_data.dart';
import '../../income/v3_income_sheets.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../home_headline.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Day-one onboarding body rendered on [V3Home] until the three setup steps
/// (`Add your income`, `Invite <Partner>`, `Add your first plan`) are complete
/// or other household records exist (`V3.3h` Part 2d; Figma `486:35617`
/// `Cove · Home · Day one (Mon 1 Jun)` & `03-prototype/src/wave4.js:35-45`).
///
/// The home illustration (`486:35638`) and the headline ("Welcome home, the member's
/// first name." over "Let’s set up money first.") sit above this body in
/// [V3Home]. The frame's isometric step icons (`486:35652`, `486:35666`) are
/// not on the artwork sheet: the rows keep v3 line icons on mist plates, as
/// step `02` (`486:35659`) does.
class V3HomeDayOneBody extends ConsumerWidget {
  static const ValueKey<String> bodyKey =
      ValueKey<String>('v3_home_day_one_body');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_home_day_one_subtitle');
  static const ValueKey<String> startHereKey =
      ValueKey<String>('v3_home_day_one_start_here');
  static const ValueKey<String> stepIncomeKey =
      ValueKey<String>('v3_home_day_one_step_income');
  static const ValueKey<String> stepInviteKey =
      ValueKey<String>('v3_home_day_one_step_invite');
  static const ValueKey<String> stepPlanKey =
      ValueKey<String>('v3_home_day_one_step_plan');
  static const ValueKey<String> footnoteKey =
      ValueKey<String>('v3_home_day_one_footnote');

  final V3HomeDayOneState state;
  final VoidCallback? onAddIncome;
  final VoidCallback? onInvitePartner;
  final VoidCallback? onAddFirstPlan;

  const V3HomeDayOneBody({
    super.key,
    required this.state,
    this.onAddIncome,
    this.onInvitePartner,
    this.onAddFirstPlan,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = <({
      Key key,
      V3IconKey icon,
      String title,
      String subtitle,
      VoidCallback onTap,
    })>[
      if (!state.hasIncome)
        (
          key: stepIncomeKey,
          icon: V3IconKey.money,
          title: 'Add your income',
          subtitle: 'Salary or freelance. Cove plans around it.',
          onTap: () {
            if (onAddIncome != null) {
              onAddIncome!();
              return;
            }
            unawaited(
              openAddIncome(
                context,
                kind: IncomeKind.monthly,
                toastHost: V3ToastHost.maybeOf(context),
              ),
            );
          },
        ),
      if (!state.hasPartner)
        (
          key: stepInviteKey,
          icon: V3IconKey.user,
          title: state.inviteTitle,
          // d27 (V3.9f): Cove has no join link; the frame's "A link" is "A code".
          subtitle: 'A code or a QR. It’s her home too.',
          onTap: () {
            if (onInvitePartner != null) {
              onInvitePartner!();
              return;
            }
            unawaited(openV3PairingInvite(context, ref));
          },
        ),
      if (!state.hasPlan)
        (
          key: stepPlanKey,
          icon: V3IconKey.calendar,
          title: 'Add your first plan',
          subtitle: 'Dinner, a call, a trip.',
          onTap: () {
            if (onAddFirstPlan != null) {
              onAddFirstPlan!();
              return;
            }
            final now = ref.read(homeClockNowProvider);
            unawaited(
              V3AddFlow.show(
                context,
                anchor: now,
                initialType: V3AddType.plan,
              ),
            );
          },
        ),
    ];

    return Column(
      key: bodyKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: V3Space.navPadding),
        Semantics(
          sortKey: const OrdinalSortKey(1.5),
          child: Text(
            'Three steps, in any order.',
            key: subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Semantics(
          sortKey: const OrdinalSortKey(2.0),
          header: true,
          child: Text(
            'START HERE',
            key: startHereKey,
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.sheetTopPadding),
          Semantics(
            sortKey: OrdinalSortKey(3.0 + i),
            child: _V3HomeDayOneStepCard(
              key: steps[i].key,
              icon: steps[i].icon,
              title: steps[i].title,
              subtitle: steps[i].subtitle,
              stepNumber: (i + 1).toString().padLeft(2, '0'),
              onTap: steps[i].onTap,
            ),
          ),
        ],
        const SizedBox(height: V3Space.pageMargin),
        Semantics(
          sortKey: const OrdinalSortKey(9.0),
          child: Text(
            'You add everything yourself. Cove never reads your bank, SMS or email.',
            key: footnoteKey,
            style: V3Text.small.copyWith(color: V3Colors.midText),
          ),
        ),
      ],
    );
  }
}

class _V3HomeDayOneStepCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final String stepNumber;
  final VoidCallback onTap;

  const _V3HomeDayOneStepCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.stepNumber,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final iconBox = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      child: Center(
        child: V3Icons.of(
          icon,
          size: V3Size.fabIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );

    final stepBadge = Text(
      stepNumber,
      style: V3Text.monoSmall.copyWith(
        color: V3Colors.midText,
        fontWeight: FontWeight.w400,
      ),
    );

    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xs),
        Text(
          subtitle,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );

    final innerContent = textScale > 1.65
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  iconBox,
                  stepBadge,
                ],
              ),
              const SizedBox(height: V3Space.sm),
              textColumn,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              iconBox,
              const SizedBox(width: V3Space.cardPadding),
              Expanded(child: textColumn),
              const SizedBox(width: V3Space.sm),
              stepBadge,
            ],
          );

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: 'Step $stepNumber: $title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(child: innerContent),
    );
  }
}
