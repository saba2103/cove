import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_add_picker_sheet.dart';
import '../../income/v3_income_sheets.dart';
import '../../spends/v3_budget_setup_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_day_one.dart';
import '../../widgets/v3_widgets.dart';
import '../home_headline.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Day-one body on [V3Home] (Figma 692:48018, prototype `wave4.js` `D1.home`
/// and `wave7.js` §3): "Three steps, in any order.", then [V3DayOneSteps]
/// with Add your income, Set a monthly budget and Add your first plan, plus
/// `Invite <partner>` while no partner has joined (PROPOSED 1, Phase 20 moves
/// the invite to sign-up). A done step shows as done until Home leaves day
/// one; the exit rule is [V3HomeDayOneState.showDayOneBody].
///
/// The home illustration and the headline (`Welcome home, <name>.` over
/// "Let’s set up money first.") sit above this body in [V3Home].
class V3HomeDayOneBody extends ConsumerWidget {
  static const ValueKey<String> bodyKey =
      ValueKey<String>('v3_home_day_one_body');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_home_day_one_subtitle');
  static const ValueKey<String> startHereKey = V3DayOneSteps.startHereKey;
  static const ValueKey<String> stepIncomeKey =
      ValueKey<String>('v3_home_day_one_step_income');
  static const ValueKey<String> stepBudgetKey =
      ValueKey<String>('v3_home_day_one_step_budget');
  static const ValueKey<String> stepInviteKey =
      ValueKey<String>('v3_home_day_one_step_invite');
  static const ValueKey<String> stepPlanKey =
      ValueKey<String>('v3_home_day_one_step_plan');
  static const ValueKey<String> footnoteKey =
      ValueKey<String>('v3_home_day_one_footnote');

  final V3HomeDayOneState state;
  final VoidCallback? onAddIncome;
  final VoidCallback? onSetBudget;
  final VoidCallback? onInvitePartner;
  final VoidCallback? onAddFirstPlan;

  const V3HomeDayOneBody({
    super.key,
    required this.state,
    this.onAddIncome,
    this.onSetBudget,
    this.onInvitePartner,
    this.onAddFirstPlan,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = <V3DayOneStep>[
      V3DayOneStep(
        key: stepIncomeKey,
        title: 'Add your income',
        subtitle: 'Salary or freelance. Cove plans around it.',
        done: state.hasIncome,
        onTap: () {
          if (onAddIncome != null) {
            onAddIncome!();
            return;
          }
          unawaited(
            // V3.16f: the first question is How do you get paid?
            openHowDoYouGetPaid(
              context,
              toastHost: V3ToastHost.maybeOf(context),
            ),
          );
        },
      ),
      V3DayOneStep(
        key: stepBudgetKey,
        title: 'Set a monthly budget',
        subtitle: 'Cove turns it into a daily amount.',
        done: state.hasBudget,
        onTap: () {
          if (onSetBudget != null) {
            onSetBudget!();
            return;
          }
          unawaited(V3BudgetSetupSheet.show(context: context));
        },
      ),
      V3DayOneStep(
        key: stepPlanKey,
        title: 'Add your first plan',
        subtitle: 'Dinner, a call, a trip.',
        done: state.hasPlan,
        onTap: () {
          if (onAddFirstPlan != null) {
            onAddFirstPlan!();
            return;
          }
          final now = ref.homeNow();
          unawaited(
            V3AddFlow.show(context, anchor: now, initialType: V3AddType.plan),
          );
        },
      ),
      // PROPOSED 1 (Phase 12): the invite stays as a line while no partner
      // has joined; Phase 20 moves it to sign-up.
      // NO-FRAME: Home day one with four steps (the frame has three).
      if (!state.hasPartner)
        V3DayOneStep(
          key: stepInviteKey,
          title: state.inviteTitle,
          // d27 (V3.10h): the link is built, so the frame's words are true.
          subtitle: 'A link or a QR. It’s your partner’s home too.',
          onTap: () {
            if (onInvitePartner != null) {
              onInvitePartner!();
              return;
            }
            unawaited(openV3PairingInvite(context, ref));
          },
        ),
    ];

    return Column(
      key: bodyKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: V3Space.navPadding),
        Semantics(
          sortKey: const OrdinalSortKey(1.5),
          child: Text(
            stepsLine(steps.length),
            key: subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: V3DayOneSteps(
            steps: steps,
            note:
                'You add everything yourself. Cove never reads your bank, SMS or email.',
            noteKey: footnoteKey,
          ),
        ),
      ],
    );
  }

  /// "Three steps, in any order." follows the real number of steps. Only
  /// three has a frame; four (with the invite) is PROPOSED.
  static String stepsLine(int count) => switch (count) {
    4 => 'Four steps, in any order.',
    _ => 'Three steps, in any order.',
  };
}
