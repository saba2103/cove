import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_data.dart';
import 'account_maths.dart';
import 'account_page_helpers.dart';
import 'account_providers.dart';
import 'v3_account_pickers.dart';

/// Outcome returned by [openStatementCheckSheet] (`V3.5f` item 2).
enum StatementCheckSheetAction {
  matched,
  off,
}

/// Completion payload returned when [V3StatementCheckSheet] finishes.
@immutable
class StatementCheckSheetOutcome {
  final StatementCheckSheetAction action;
  final StatementCheckMutationResult mutation;
  final String? addedExpenseId;

  const StatementCheckSheetOutcome({
    required this.action,
    required this.mutation,
    this.addedExpenseId,
  });
}

/// Opens the Cove v3 **Statement check** sheet (`V3.5f` item 2; Figma
/// `486:34128` `Cove · More · Statement check`):
///
/// - **`"It matches"`**: records `result: 'matches'` through
///   [AccountsController.recordStatementCheck] and shows `"Saved. Checked · Undo"`
///   for `3.2 s`.
/// - **`"Something’s off"`**: records `result: 'off'`, closes the sheet, and
///   opens [V3AddFlow] (`Add a spend`) with this card preselected and `When`
///   set to the last day of the statement cycle (`cycle.cycleTo`). Once a spend
///   is saved, [V3CardPage]'s Statement check card returns automatically with
///   the updated total and `"Check it"` again (replacing, never duplicating,
///   the check row for `(accountId, statementOn)`).
Future<StatementCheckSheetOutcome?> openStatementCheckSheet(
  BuildContext context, {
  required V3CardCycleDetails details,
  V3ToastHostState? toastHost,
}) async {
  final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
  final cycleSummary = details.lastPassedCycle;
  final cycle = details.statementInStatus.statementCycle ?? cycleSummary.cycle;

  final sheetChoice = await V3Sheet.show<
      ({
        StatementCheckSheetAction action,
        StatementCheckMutationResult mutation,
      })>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss statement check',
    builder: (dialogContext) => V3StatementCheckSheet(
      card: details.card,
      cycle: cycle,
      summary: cycleSummary,
      onComplete: (result) => Navigator.of(dialogContext).pop(result),
      onDismiss: () => Navigator.of(dialogContext).pop(),
    ),
  );

  if (sheetChoice == null) return null;

  if (sheetChoice.action == StatementCheckSheetAction.matched) {
    showV3AccountToast(
      context: context.mounted ? context : null,
      toastHost: resolvedToastHost,
      message: V3AccountPageHelpers.kStatementCheckedToastMessage,
      onUndo: () => unawaited(sheetChoice.mutation.undo()),
    );
    return StatementCheckSheetOutcome(
      action: StatementCheckSheetAction.matched,
      mutation: sheetChoice.mutation,
    );
  }

  String? addedExpenseId;
  if (context.mounted) {
    final container = ProviderScope.containerOf(context, listen: false);
    final now = container.read(homeClockNowProvider);
    final prefilledWhen = DateTime(
      cycle.cycleTo.year,
      cycle.cycleTo.month,
      cycle.cycleTo.day,
      now.hour,
      now.minute,
    );
    addedExpenseId = await V3AddFlow.show(
      context,
      anchor: cycle.cycleTo,
      initialType: V3AddType.spend,
      initialSpendStep2Draft: V3SpendStep2Draft(
        paymentMethod: V3SpendPaymentMethod.card,
        accountRef: details.card.id,
        when: prefilledWhen,
      ),
      onNavigateToSpends: () {},
    );
  }

  return StatementCheckSheetOutcome(
    action: StatementCheckSheetAction.off,
    mutation: sheetChoice.mutation,
    addedExpenseId: addedExpenseId,
  );
}

/// White `r14` **Statement check** card on a card page (`V3.5f` item 1; Figma
/// `486:34073` / `486:34087` & `03-prototype/src/wave2.js` line 464):
/// - `"STATEMENT CHECK"`
/// - `"The 12 Oct statement is in."`
/// - `"Cove has ₹26,872 for it. Does it match?"`
/// - `"Check it"` (`burnt` primary small button)
class V3StatementCheckCard extends ConsumerWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_statement_check_card');
  static const ValueKey<String> kickerKey =
      ValueKey<String>('v3_statement_check_card_kicker');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_statement_check_card_title');
  static const ValueKey<String> bodyKey =
      ValueKey<String>('v3_statement_check_card_body');
  static const ValueKey<String> checkItButtonKey =
      ValueKey<String>('v3_statement_check_card_button');

  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3CardCycleDetails details;
  final VoidCallback? onCheckIt;

  const V3StatementCheckCard({
    super.key,
    required this.details,
    this.onCheckIt,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencySymbol = _resolveStatementCurrencySymbol(ref);
    final cycleSummary = details.lastPassedCycle;
    final cycle = details.statementInStatus.statementCycle ?? cycleSummary.cycle;
    final titleText = V3AccountPageHelpers.formatStatementCheckCardTitle(cycle);
    final bodyText = V3AccountPageHelpers.formatStatementCheckCardBody(
      total: cycleSummary.total,
      currencySymbol: currencySymbol,
    );

    void handleCheckTap() {
      if (onCheckIt != null) {
        onCheckIt!();
        return;
      }
      unawaited(
        openStatementCheckSheet(
          context,
          details: details,
        ),
      );
    }

    return Semantics(
      key: cardKey,
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.md,
            V3Space.md,
            V3Space.md,
            V3Space.md - _kSmallButtonOverhang,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                container: true,
                label: 'Statement check. $titleText $bodyText',
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STATEMENT CHECK',
                      key: kickerKey,
                      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                    ),
                    const SizedBox(height: V3Space.xxs),
                    V3InlineMonoText(
                      key: titleKey,
                      text: titleText,
                      proseStyle:
                          V3Text.rowTitle.copyWith(color: V3Colors.ink),
                      monoStyle:
                          V3Text.monoAmount.copyWith(color: V3Colors.ink),
                    ),
                    const SizedBox(height: V3Space.xs),
                    V3InlineMonoText(
                      key: bodyKey,
                      text: bodyText,
                      proseStyle:
                          V3Text.secondary.copyWith(color: V3Colors.graphite),
                      monoStyle: V3Text.monoRow.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: V3Space.cardPadding - _kSmallButtonOverhang,
              ),
              V3Button.primary(
                key: checkItButtonKey,
                label: 'Check it',
                size: V3ButtonSize.small,
                semanticLabel: 'Check ${cycle.statementDateLabel} statement',
                onPressed: handleCheckTap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small green `"Checked"` line replacing [V3StatementCheckCard] once a check
/// is recorded (`V3.5f` item 3 & `03-prototype/src/wave2.js` line 464):
/// - `"12 Oct statement checked · matched"`
/// - `"12 Oct statement checked · something was off, fixed"`
class V3StatementCheckedLine extends StatelessWidget {
  static const ValueKey<String> lineKey =
      ValueKey<String>('v3_statement_checked_line');

  final String text;

  const V3StatementCheckedLine({
    super.key,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: lineKey,
      container: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: V3Space.xxs),
            child: V3Icons.of(
              V3IconKey.check,
              size: V3Size.chevron,
              color: V3Colors.goodTextOnBg,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(width: V3Space.navPadding),
          Expanded(
            child: V3InlineMonoText(
              text: text,
              proseStyle:
                  V3Text.secondary.copyWith(color: V3Colors.goodTextOnBg),
              monoStyle: V3Text.monoRow.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.goodTextOnBg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cove v3 **Statement check** bottom sheet (`V3.5f` item 2; Figma `486:34128`
/// `Cove · More · Statement check` & `03-prototype/src/wave2.js`
/// `SHEETS.stmtCheck`):
/// - `"STATEMENT CHECK"`
/// - `"HDFC Regalia, 12 Oct"`
/// - `"IN COVE"` and `"13 SEP TO 12 OCT"`
/// - Hero amount in full (`CoveAmount`, `compact: false`)
/// - `"11 spends and 2 EMIs."`
/// - `"Open your statement. Same total?"`
/// - `"It matches"` (`burnt`) and `"Something’s off"` (`paper` white)
/// - `"Off? Add what Cove is missing. Nothing changes on its own."`
class V3StatementCheckSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_statement_check_sheet');
  static const ValueKey<String> kickerKey =
      ValueKey<String>('v3_statement_check_sheet_kicker');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_statement_check_sheet_title');
  static const ValueKey<String> inCoveCapsKey =
      ValueKey<String>('v3_statement_check_sheet_in_cove_caps');
  static const ValueKey<String> rangeCapsKey =
      ValueKey<String>('v3_statement_check_sheet_range_caps');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_statement_check_sheet_hero_amount');
  static const ValueKey<String> countsKey =
      ValueKey<String>('v3_statement_check_sheet_counts');
  static const ValueKey<String> questionKey =
      ValueKey<String>('v3_statement_check_sheet_question');
  static const ValueKey<String> matchesButtonKey =
      ValueKey<String>('v3_statement_check_matches_button');
  static const ValueKey<String> offButtonKey =
      ValueKey<String>('v3_statement_check_off_button');
  static const ValueKey<String> footnoteKey =
      ValueKey<String>('v3_statement_check_sheet_footnote');

  /// Effective inner width floor below which the two `54dp` action buttons
  /// stack cleanly onto full-width rows (`320dp` cover screen or `>= 1.15x`
  /// text scale) instead of wrapping `"Something’s off"`.
  static const double _kSideBySideButtonsWidthFloor =
      V3Size.contentDesignWidth - V3Space.lg;

  final LocalAccount card;
  final CardCycleWindow cycle;
  final CardCycleSummary summary;
  final ValueChanged<
      ({
        StatementCheckSheetAction action,
        StatementCheckMutationResult mutation,
      })>? onComplete;
  final VoidCallback? onDismiss;

  const V3StatementCheckSheet({
    super.key,
    required this.card,
    required this.cycle,
    required this.summary,
    this.onComplete,
    this.onDismiss,
  });

  @override
  ConsumerState<V3StatementCheckSheet> createState() =>
      _V3StatementCheckSheetState();
}

class _V3StatementCheckSheetState extends ConsumerState<V3StatementCheckSheet> {
  bool _saving = false;

  Future<void> _record(StatementCheckSheetAction action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final now = ref.read(homeClockNowProvider);
      final tzOffset = ref.read(homeTimeZoneOffsetProvider);
      final result = action == StatementCheckSheetAction.matched
          ? StatementCheckResult.matches
          : StatementCheckResult.off;
      final mutation =
          await ref.read(accountsControllerProvider).recordStatementCheck(
                accountId: widget.card.id,
                statementOn: widget.cycle.statementOnKey,
                result: result,
                coveTotalOverride: widget.summary.total,
                spendCountOverride: widget.summary.spendCount,
                emiCountOverride: widget.summary.emiCount,
                nowOverride: now,
                timeZoneOffset: tzOffset,
              );
      if (result == StatementCheckResult.matches) {
        try {
          unawaited(
            ref.read(notificationServiceProvider).cancelCardStatementInReminder(
                  accountId: widget.card.id,
                  statementOn: widget.cycle.statementOnKey,
                ),
          );
        } catch (_) {}
      }
      if (!mounted) return;
      if (widget.onComplete != null) {
        widget.onComplete!((action: action, mutation: mutation));
      } else {
        Navigator.of(context).pop((action: action, mutation: mutation));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencySymbol = _resolveStatementCurrencySymbol(ref);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final titleText = V3AccountPageHelpers.formatStatementCheckSheetTitle(
      card: widget.card,
      cycle: widget.cycle,
    );
    final rangeCapsText = widget.cycle.rangeLabel.toUpperCase();

    return V3Sheet(
      key: V3StatementCheckSheet.sheetKey,
      onDismiss: _saving ? null : widget.onDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'STATEMENT CHECK',
            key: V3StatementCheckSheet.kickerKey,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          Semantics(
            header: true,
            child: V3InlineMonoText(
              key: V3StatementCheckSheet.titleKey,
              text: titleText,
              proseStyle: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoCard.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.pickerGap),
          CoveReflowRow(
            allowStack: textScale > 1.35,
            stackGap: V3Space.xxs,
            trailingGap: V3Space.sm,
            body: Text(
              'IN COVE',
              key: V3StatementCheckSheet.inCoveCapsKey,
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            trailing: V3InlineMonoText(
              key: V3StatementCheckSheet.rangeCapsKey,
              text: rangeCapsText,
              proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: CoveAmount(
              key: V3StatementCheckSheet.heroAmountKey,
              amount: widget.summary.total,
              symbol: currencySymbol,
              compact: false,
              style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
              color: V3Colors.ink,
            ),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3StatementCheckSheet.countsKey,
            text: widget.summary.countsLabel,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.cardPadding),
          Text(
            'Open your statement. Same total?',
            key: V3StatementCheckSheet.questionKey,
            style: V3Text.cardTitle.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.ink,
            ),
          ),
          const SizedBox(height: V3Space.pageMargin),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons = (constraints.maxWidth / textScale) <
                  V3StatementCheckSheet._kSideBySideButtonsWidthFloor;
              final matchesButton = V3Button.primary(
                key: V3StatementCheckSheet.matchesButtonKey,
                label: 'It matches',
                size: V3ButtonSize.regular,
                expand: true,
                onPressed: _saving
                    ? null
                    : () => _record(StatementCheckSheetAction.matched),
              );
              final offButton = V3Button.secondary(
                key: V3StatementCheckSheet.offButtonKey,
                label: 'Something’s off',
                size: V3ButtonSize.regular,
                expand: true,
                onPressed: _saving
                    ? null
                    : () => _record(StatementCheckSheetAction.off),
              );

              if (stackButtons) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    matchesButton,
                    const SizedBox(height: V3Space.sm),
                    offButton,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: matchesButton),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: offButton),
                ],
              );
            },
          ),
          const SizedBox(height: V3Space.gridGap),
          Text(
            'Off? Add what Cove is missing. Nothing changes on its own.',
            key: V3StatementCheckSheet.footnoteKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }
}

String _resolveStatementCurrencySymbol(WidgetRef ref) {
  final homeCurrency = ref.watch(activeHomeProvider).value?.currency;
  if (homeCurrency != null && homeCurrency.trim().toUpperCase() == 'INR') {
    return '₹';
  }
  final pref = ref.watch(currencyPreferenceProvider);
  if (homeCurrency != null && homeCurrency.trim().isNotEmpty) {
    final match = supportedCurrencies.where(
      (c) => c.code.toUpperCase() == homeCurrency.trim().toUpperCase(),
    );
    if (match.isNotEmpty) {
      return match.first.symbol;
    }
  }
  return pref.code == 'USD' && homeCurrency == null ? '₹' : pref.symbol;
}
