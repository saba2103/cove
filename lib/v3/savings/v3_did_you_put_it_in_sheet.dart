import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_add_sheet_frame.dart' show V3DiscardConfirmSheet;
import '../add/v3_inline_mono_text.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../income/v3_income_pickers.dart' show V3IncomeAmountField;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_celebrations.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_put_in.dart';
import 'saving_reminders.dart';
import 'v3_saving_celebration_page.dart' show V3SavingCelebrations;
import 'v3_saving_pickers.dart' show V3SavingQuietLink, showV3SavingToast;
import 'v3_savings_page_sections.dart' show V3SavingTickCircle;

/// How the Did you put it in sheet closed.
enum V3PutInOutcome { putIn, notYet, skipped, dismissed }

/// Writes the instalment as put in by the person who tapped, with Undo
/// (`V3.6f` item 1). When it takes the goal to its amount, the goal is marked
/// reached, which sends the partner the goal-reached notice through the relay.
Future<void> putInSavingInstalment({
  required WidgetRef ref,
  required BuildContext context,
  required V3ComingUpSipItem item,
  double? amount,
  V3ToastHostState? toastHost,
}) async {
  final repo = ref.read(savingsRepositoryProvider);
  final now = ref.read(homeClockNowProvider);
  final role = ref.read(v3ViewerCommitmentRoleProvider);
  final paid = amount ?? item.amount;
  final goal = item.goalId == null
      ? null
      : ref.read(v3GoalMathsByIdProvider(item.goalId!));

  final result = await repo.recordSipInstalmentPutIn(
    subscriptionId: item.sip.subscriptionId,
    dueOn: item.dueOn,
    amount: paid,
    putInBy: savingPutInByForViewer(role),
    nowOverride: now,
  );
  try {
    await ref.read(notificationServiceProvider).cancelSavingRemindersForCycle(
          subscriptionId: item.sip.subscriptionId,
          dueOn: item.dueOn,
        );
  } catch (_) {}

  final reached = goal == null
      ? null
      : await recordSavingGoalCrossing(
          ref: ref,
          goalId: goal.id,
          beforePaise: goal.putInPaise,
          afterPaise: goal.putInPaise + savingAmountInPaise(paid),
        );

  if (!context.mounted && toastHost == null) return;
  showV3SavingToast(
    context: context.mounted ? context : null,
    toastHost: toastHost,
    message: formatPutInToastMessage(
      amount: paid,
      targetName: savingItemTargetName(item),
    ),
    onUndo: () => unawaited(() async {
      await reached?.undo();
      await result.undo();
    }()),
  );
}

/// Writes the skipped record, which moves the goal's finish one month later,
/// with Undo (`V3.6f` items 1 and 2). Never invents a put in.
Future<void> skipSavingInstalment({
  required WidgetRef ref,
  required BuildContext context,
  required V3ComingUpSipItem item,
  V3ToastHostState? toastHost,
}) async {
  final now = ref.read(homeClockNowProvider);
  final goal = item.goalId == null
      ? null
      : ref.read(v3GoalMathsByIdProvider(item.goalId!));
  final data = computeDidYouPutItInData(item: item, now: now, goal: goal);
  final result = await ref.read(savingsRepositoryProvider).recordSipInstalmentSkipped(
        subscriptionId: item.sip.subscriptionId,
        dueOn: item.dueOn,
        nowOverride: now,
      );
  try {
    await ref.read(notificationServiceProvider).cancelSavingRemindersForCycle(
          subscriptionId: item.sip.subscriptionId,
          dueOn: item.dueOn,
        );
  } catch (_) {}
  if (!context.mounted && toastHost == null) return;
  showV3SavingToast(
    context: context.mounted ? context : null,
    toastHost: toastHost,
    message: formatSkipToastMessage(
      monthKey: item.monthKey,
      skipFinishMonthKey: data.skipFinishMonthKey,
    ),
    onUndo: () => unawaited(result.undo()),
  );
}

/// Opens "Did you put in ₹4,000?" (`V3.6f` item 1; Figma `486:25433`). Used
/// by Coming up ticks, the goal page's "Put it in already? Tick it", the
/// reminder and the missed-saving card's "Put it in".
Future<V3PutInOutcome> openDidYouPutItInSheet(
  BuildContext context, {
  required V3ComingUpSipItem item,
  V3ToastHostState? toastHost,
}) async {
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final result = await V3Sheet.show<V3PutInOutcome>(
    context: context,
    barrierLabel: 'Close Did you put it in',
    builder: (dialogContext) => V3DidYouPutItInSheet(
      item: item,
      toastHost: host,
      onCompleted: (o) => Navigator.of(dialogContext).pop(o),
    ),
  );
  if (context.mounted) {
    V3SavingCelebrations.presentPending(context, toastHost: host);
  }
  return result ?? V3PutInOutcome.dismissed;
}

/// The "Did you put it in" sheet (`486:25433`).
class V3DidYouPutItInSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_did_you_put_it_in_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_did_you_put_it_in_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_did_you_put_it_in_subtitle');
  static const ValueKey<String> monthsKey =
      ValueKey<String>('v3_did_you_put_it_in_months');
  static const ValueKey<String> soFarKey =
      ValueKey<String>('v3_did_you_put_it_in_so_far');
  static const ValueKey<String> yesKey =
      ValueKey<String>('v3_did_you_put_it_in_yes');
  static const ValueKey<String> notYetKey =
      ValueKey<String>('v3_did_you_put_it_in_not_yet');
  static const ValueKey<String> skipKey =
      ValueKey<String>('v3_did_you_put_it_in_skip');
  static const ValueKey<String> helperKey =
      ValueKey<String>('v3_did_you_put_it_in_helper');
  static const ValueKey<String> differentAmountKey =
      ValueKey<String>('v3_did_you_put_it_in_different_amount');
  static const ValueKey<String> amountFieldKey =
      ValueKey<String>('v3_did_you_put_it_in_amount_field');

  static ValueKey<String> monthKey(String monthKey) =>
      ValueKey<String>('v3_did_you_put_it_in_month_$monthKey');

  final V3ComingUpSipItem item;
  final V3ToastHostState? toastHost;
  final ValueChanged<V3PutInOutcome>? onCompleted;
  final bool initialDifferentAmount;

  const V3DidYouPutItInSheet({
    super.key,
    required this.item,
    this.toastHost,
    this.onCompleted,
    this.initialDifferentAmount = false,
  });

  @override
  ConsumerState<V3DidYouPutItInSheet> createState() =>
      _V3DidYouPutItInSheetState();
}

class _V3DidYouPutItInSheetState extends ConsumerState<V3DidYouPutItInSheet> {
  late bool _differentAmount = widget.initialDifferentAmount;
  late final String _initialText = formatCoveAmount(widget.item.amount);
  late final TextEditingController _amount =
      TextEditingController(text: _initialText);
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  bool _promptOpen = false;

  @override
  void dispose() {
    _amount.dispose();
    _focus.dispose();
    super.dispose();
  }

  double? get _typedAmount {
    final clean = _amount.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final v = double.tryParse(clean);
    if (v == null || !v.isFinite || v <= 0) return null;
    return v;
  }

  bool get _dirty => _differentAmount && _amount.text.trim() != _initialText;

  void _finish(V3PutInOutcome o) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(o);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(o);
    }
  }

  Future<void> _requestDismiss() async {
    if (_busy || _promptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_dirty) {
      _promptOpen = true;
      final discard = await V3DiscardConfirmSheet.show(context);
      _promptOpen = false;
      if (!discard || !mounted) return;
    }
    _finish(V3PutInOutcome.dismissed);
  }

  Future<void> _run(
    V3PutInOutcome outcome,
    Future<void> Function() action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await action();
      if (mounted) _finish(outcome);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _yes() => _run(V3PutInOutcome.putIn, () async {
        final amount = _differentAmount ? _typedAmount : widget.item.amount;
        if (amount == null) return;
        await putInSavingInstalment(
          ref: ref,
          context: context,
          item: widget.item,
          amount: amount,
          toastHost: widget.toastHost,
        );
      });

  Future<void> _notYet() => _run(V3PutInOutcome.notYet, () async {
        await ref.read(notificationServiceProvider).scheduleSavingNotYetReminder(
              item: widget.item,
              homeId: ref.read(activeHomeIdProvider),
              homeName: ref.read(activeHomeProvider).value?.name ?? 'Home',
              currencySymbol: ref.read(currencyPreferenceProvider).symbol,
              now: ref.read(homeClockNowProvider),
            );
      });

  Future<void> _skip() => _run(V3PutInOutcome.skipped, () async {
        await skipSavingInstalment(
          ref: ref,
          context: context,
          item: widget.item,
          toastHost: widget.toastHost,
        );
      });

  void _openDifferentAmount() {
    if (_busy) return;
    setState(() => _differentAmount = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final goal = widget.item.goalId == null
        ? null
        : ref.watch(v3GoalMathsByIdProvider(widget.item.goalId!));
    final data =
        computeDidYouPutItInData(item: widget.item, now: now, goal: goal);
    final bold = MediaQuery.boldTextOf(context);
    final monoSecondary = V3Text.secondary.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    final canYes = !_busy && (!_differentAmount || _typedAmount != null);
    final notYet = V3Button.secondary(
      key: V3DidYouPutItInSheet.notYetKey,
      label: 'Not yet',
      expand: true,
      onPressed: _busy ? null : _notYet,
    );
    final skip = V3Button.secondary(
      key: V3DidYouPutItInSheet.skipKey,
      label: 'Skip this month',
      expand: true,
      onPressed: _busy ? null : _skip,
    );

    final sheet = V3Sheet(
      key: V3DidYouPutItInSheet.sheetKey,
      onDismiss: _requestDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            key: V3DidYouPutItInSheet.titleKey,
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Did you put in ',
                    style: V3Text.sheetTitle
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(bold),
                  ),
                  TextSpan(
                    text: data.formattedAmount,
                    style: V3Text.monoCard
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(bold),
                  ),
                  TextSpan(
                    text: '?',
                    style: V3Text.sheetTitle
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            key: V3DidYouPutItInSheet.subtitleKey,
            text: data.subtitle,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: monoSecondary,
          ),
          if (data.slots.isNotEmpty) ...[
            const SizedBox(height: V3Space.xl + V3Space.xs),
            Text(
              'THIS GOAL SO FAR',
              style: V3Text.widgetCaps
                  .copyWith(color: V3Colors.graphite)
                  .withBoldText(bold),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
            _MonthsRow(key: V3DidYouPutItInSheet.monthsKey, slots: data.slots),
            if (data.soFarLine != null) ...[
              const SizedBox(height: V3Space.sheetTopPadding),
              V3InlineMonoText(
                key: V3DidYouPutItInSheet.soFarKey,
                text: data.soFarLine!,
                proseStyle: V3Text.small.copyWith(
                  color: data.soFarAllIn
                      ? V3Colors.goodTextOnBg
                      : V3Colors.graphite,
                ),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: data.soFarAllIn
                      ? V3Colors.goodTextOnBg
                      : V3Colors.graphite,
                ),
              ),
            ],
            const SizedBox(height: V3Space.pageMargin),
          ] else
            const SizedBox(height: V3Space.lg),
          if (_differentAmount) ...[
            V3IncomeAmountField(
              fieldKey: V3DidYouPutItInSheet.amountFieldKey,
              capsLabel: 'AMOUNT',
              semanticLabel: 'Amount put in, in rupees',
              controller: _amount,
              focusNode: _focus,
              largeFigure: false,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: V3Space.pageMargin),
          ],
          V3Button.primary(
            key: V3DidYouPutItInSheet.yesKey,
            label: 'Yes, I put it in',
            expand: true,
            onPressed: canYes ? _yes : null,
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          // Side by side, or one under the other at large text so "Skip
          // this month" never breaks mid-word (V3.6j).
          if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                notYet,
                const SizedBox(height: V3Space.sheetTopPadding),
                skip,
              ],
            )
          else
            Row(
              children: [
                Expanded(child: notYet),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(child: skip),
              ],
            ),
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            key: V3DidYouPutItInSheet.helperKey,
            text: data.helperLine,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          if (!_differentAmount)
            V3SavingQuietLink(
              linkKey: V3DidYouPutItInSheet.differentAmountKey,
              label: 'Put in a different amount',
              alignment: Alignment.center,
              onTap: _busy ? null : _openDifferentAmount,
            ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestDismiss();
      },
      child: sheet,
    );
  }
}

class _MonthsRow extends StatelessWidget {
  final List<V3PutInMonthSlot> slots;
  const _MonthsRow({super.key, required this.slots});

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final narrow = MediaQuery.sizeOf(context).width < 340.0;
    final cells = [for (final s in slots) _MonthCell(slot: s)];
    if (scale > 1.35 || narrow) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: V3Space.sm,
        runSpacing: V3Space.sm,
        children: cells,
      );
    }
    return Row(
      mainAxisAlignment: slots.length < 4
          ? MainAxisAlignment.start
          : MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0 && slots.length < 4) const SizedBox(width: V3Space.lg),
          cells[i],
        ],
      ],
    );
  }
}

class _MonthCell extends StatelessWidget {
  final V3PutInMonthSlot slot;
  const _MonthCell({required this.slot});

  @override
  Widget build(BuildContext context) {
    const size = V3Size.avatarMedium;
    final Widget dot = switch (slot.state) {
      V3PutInMonthState.putIn => DecoratedBox(
          decoration: const BoxDecoration(
            color: V3Colors.good,
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: V3Icons.of(
                V3IconKey.tick,
                size: V3Size.chevron,
                color: V3Colors.paper,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      _ => const V3SavingTickCircle(missed: true, size: size),
    };
    return Semantics(
      key: V3DidYouPutItInSheet.monthKey(slot.monthKey),
      container: true,
      label: slot.semanticLabel,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot,
          const SizedBox(height: V3Space.navPadding),
          Text(
            slot.monthCaps,
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              color: slot.state == V3PutInMonthState.target
                  ? V3Colors.burnt
                  : V3Colors.graphite,
            ),
          ),
        ],
      ),
    );
  }
}
