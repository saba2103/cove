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
import '../v3_home_data.dart';

/// Day-one body on [V3Home] (Figma 692:48018, prototype `wave4.js` `D1.home`
/// and `wave7.js` §3): "Three steps, in any order.", then [V3DayOneSteps]
/// with Add your income, Set a monthly budget and Add your first plan. The
/// invite step is gone (change 06, V3.20d): it lives in sign-up and in
/// Profile › Cove. A done step shows as done until Home leaves day one; the
/// exit rule is [V3HomeDayOneState.showDayOneBody].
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
  static const ValueKey<String> stepPlanKey =
      ValueKey<String>('v3_home_day_one_step_plan');
  static const ValueKey<String> footnoteKey =
      ValueKey<String>('v3_home_day_one_footnote');

  final V3HomeDayOneState state;
  final VoidCallback? onAddIncome;
  final VoidCallback? onSetBudget;
  final VoidCallback? onAddFirstPlan;

  const V3HomeDayOneBody({
    super.key,
    required this.state,
    this.onAddIncome,
    this.onSetBudget,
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
            subtitle,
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

  /// Under the headline (Figma 692:48018).
  static const String subtitle = 'Three steps, in any order.';
}
