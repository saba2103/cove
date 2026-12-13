import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_in_view.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_spend_sheet.dart';
import '../view/partner_words.dart';

/// Bottom sheet showing a single calendar day's spends (`V3.2h` item 3;
/// Figma `486:13246` `Spends · day sheet`, `sheet-11-day.png`, and
/// `03-prototype/src/spends.js` `SHEETS.daySheet`):
/// - Uppercase day label (`"WED 21 OCT · TODAY"` or `"THU 1 OCT"`).
/// - Full Indian-grouped day total (`SpaceMonoCove` `26dp` Regular via [CoveAmount]).
/// - Daily budget comparison line when a monthly budget is set:
///   - Over: `"₹4,018 over the day’s ₹1,613."` in [V3Colors.burnt] +
///     `" Mostly Namdhari's."` in [V3Colors.graphite].
///   - Under / equal: `"₹793 under the day’s ₹1,613."` in [V3Colors.goodTextOnBg].
/// - That day's spends ordered newest-first (`"<Title> · <Who>"` + full amount)
///   with `1dp` [V3Colors.ink] top hairlines (`486:13254`), or `"Nothing that day."`
///   when empty (`spends.js:340`). Tapping any row opens the spend in
///   place (V3.14c), with `‹ <day>` back to the day.
/// - Side-by-side `"Add a spend"` (`burnt` primary, anchored to [date] so Step 2's
///   `When` row pre-selects that day) and `"Close"` (`paper` secondary), plus
///   the `"Tap a spend to see or change it."` footnote.
/// - V3.14c: an item sheet with the top row's close (no pencil: it edits
///   nothing).
/// - V3.21c: opened from Spends ([followsPick]) it follows the Who spent
///   pick: the picked person's spends (Both at their part) and total, then the
///   other person's spends disabled under "Ancy's" (PROPOSED 3).
class V3DaySpendSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_day_spend_sheet');
  static const ValueKey<String> capsLabelKey =
      ValueKey<String>('v3_day_spend_sheet_caps');
  static const ValueKey<String> totalAmountKey =
      ValueKey<String>('v3_day_spend_sheet_total');
  static const ValueKey<String> budgetNoteKey =
      ValueKey<String>('v3_day_spend_sheet_budget_note');
  static const ValueKey<String> emptyStateKey =
      ValueKey<String>('v3_day_spend_sheet_empty');
  static const ValueKey<String> addSpendButtonKey =
      ValueKey<String>('v3_day_spend_sheet_add_spend');
  static const ValueKey<String> closeButtonKey =
      ValueKey<String>('v3_day_spend_sheet_close');

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_day_spend_sheet_row_$expenseId');

  final DateTime date;
  final String? monthOverride;
  final VoidCallback onDismiss;
  final VoidCallback? onAddSpend;
  final ValueChanged<LocalExpense>? onTapSpend;
  final V3ToastHostState? pageToastHost;

  /// Opened from Spends: follows the Who spent pick (`V3.21c`).
  final bool followsPick;

  const V3DaySpendSheet({
    super.key,
    required this.date,
    this.monthOverride,
    required this.onDismiss,
    this.onAddSpend,
    this.onTapSpend,
    this.pageToastHost,
    this.followsPick = false,
  });

  /// Presents [V3DaySpendSheet] over [V3Colors.scrim]. "Add a spend" closes
  /// it and opens [V3AddFlow] anchored to [date] from [context]; a spend opens
  /// in place inside the same sheet.
  static Future<void> show({
    required BuildContext context,
    required DateTime date,
    String? monthOverride,
    bool followsPick = false,
  }) async {
    Object? nextAction;
    final pageToasts = V3ToastHost.maybeOf(context);
    await V3Sheet.show<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss day sheet',
      builder: (sheetContext) => V3DaySpendSheet(
        date: date,
        monthOverride: monthOverride,
        pageToastHost: pageToasts,
        followsPick: followsPick,
        onDismiss: () => Navigator.of(sheetContext).pop(),
        onAddSpend: () {
          nextAction = const _OpenAddForDayAction();
          Navigator.of(sheetContext).pop();
        },
      ),
    );

    if (!context.mounted || nextAction == null) return;

    if (nextAction is _OpenAddForDayAction) {
      final container = ProviderScope.containerOf(context, listen: false);
      final now = container.homeNow();
      final tzOffset = container.read(homeTimeZoneOffsetProvider);
      final zonedNow =
          (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
      final cleanDay = v3DateOnly(date);
      final isToday = cleanDay == v3DateOnly(zonedNow);
      final anchor = isToday
          ? zonedNow
          : clampV3SpendDateToPastOrToday(
              DateTime(
                cleanDay.year,
                cleanDay.month,
                cleanDay.day,
                zonedNow.hour,
                zonedNow.minute,
              ),
              now: zonedNow,
            );
      await V3AddFlow.show(
        context,
        initialType: V3AddType.spend,
        anchor: anchor,
      );
    }
  }

  static String _shortMostlyTitle(String rawTitle) {
    final beforeComma = rawTitle.split(',').first;
    final beforeFor = beforeComma.split(' for ').first;
    return beforeFor.trim();
  }

  Widget? _buildBudgetComparisonLine(
    BuildContext context, {
    required DailySpendPoint point,
    required int? dailyBudget,
  }) {
    if (dailyBudget == null || dailyBudget <= 0) return null;

    final allow = dailyBudget.toDouble();
    final dayPaise = spendAmountInPaise(point.dayTotal);
    final allowPaise = spendAmountInPaise(allow);
    final allowFormatted = formatCoveAmount(allow);

    if (dayPaise > allowPaise) {
      final overAmt = (dayPaise - allowPaise) / 100.0;
      final overFormatted = formatCoveAmount(overAmt);
      final sortedByAmt = sortSpendsByAmountDesc(point.spends);
      final topTitle = sortedByAmt.isEmpty
          ? ''
          : _shortMostlyTitle(sortedByAmt.first.title);

      final burntProse = V3Text.small
          .copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.burnt,
          )
          .resolveBold(context);
      final burntMono = V3Text.monoSmall
          .copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.burnt,
          )
          .resolveBold(context);
      final graphiteProse = V3Text.small
          .copyWith(color: V3Colors.graphite)
          .resolveBold(context);
      final graphiteMono = V3Text.monoSmall
          .copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          )
          .resolveBold(context);

      return Text.rich(
        key: budgetNoteKey,
        TextSpan(
          children: [
            TextSpan(
              style: burntProse,
              children: V3InlineMonoText.buildSpans(
                input: '₹$overFormatted over the day’s ₹$allowFormatted.',
                prose: burntProse,
                mono: burntMono,
              ),
            ),
            if (topTitle.isNotEmpty)
              TextSpan(
                style: graphiteProse,
                children: V3InlineMonoText.buildSpans(
                  input: ' Mostly $topTitle.',
                  prose: graphiteProse,
                  mono: graphiteMono,
                ),
              ),
          ],
        ),
        style: graphiteProse,
      );
    }

    final underAmt = math.max(0, allowPaise - dayPaise) / 100.0;
    final underFormatted = formatCoveAmount(underAmt);
    return V3InlineMonoText(
      key: budgetNoteKey,
      text: '₹$underFormatted under the day’s ₹$allowFormatted.',
      proseStyle: V3Text.small.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.goodTextOnBg,
      ),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.goodTextOnBg,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return V3ItemSheet(
      initial: V3ItemPage(
        id: 'day:${formatBudgetMonthKey(date)}:${date.day}',
        name: formatSpendShortDayLabel(date),
        view: (_) => Consumer(builder: (c, r, _) => _buildBody(c, r)),
      ),
      onClose: onDismiss,
      pageToastHost: pageToastHost,
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref) {
    void close() {
      final sheet = V3ItemSheet.maybeOf(context);
      if (sheet != null) {
        sheet.close();
      } else {
        onDismiss();
      }
    }

    final targetMonth = monthOverride ?? formatBudgetMonthKey(date);
    final lens = followsPick
        ? ref.watch(v3SpendsPickLensProvider)
        : V3SpendsPickLens.everyone;
    // In a pick the sheet reads the Daily bars' own series (`V3.21c`).
    final series = lens.isPicked
        ? ref.watch(v3ActiveDailySpendSeriesProvider)
        : ref.watch(v3DailySpendSeriesForMonthProvider(targetMonth));
    final others = lens.isPicked
        ? ref.watch(v3PickOthersOnDayProvider(date.day))
        : const <LocalExpense>[];
    final headerData = ref.watch(v3HomeHeaderProvider);
    final partnerName = headerData.partner?.name.trim() ?? '';
    final partnerLabel = partnerName.isNotEmpty ? partnerName : kYourPartner;
    String whoOf(LocalExpense e) => isSpendPaidByViewer(
          e,
          currentUserId: headerData.currentUserId,
          viewerName: headerData.viewer.name,
        )
            ? 'You'
            : partnerLabel;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final dayIndex = (date.day - 1).clamp(0, series.days.length - 1);
    final point = series.days[dayIndex];

    final baseDayCaps = formatSpendShortDayLabel(point.date).toUpperCase();
    final capsText = point.isToday ? '$baseDayCaps · TODAY' : baseDayCaps;

    final budgetLine = _buildBudgetComparisonLine(
      context,
      point: point,
      dailyBudget: series.dailyBudget,
    );

    final addButton = V3Button.primary(
      key: addSpendButtonKey,
      label: 'Add a spend',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onAddSpend ?? close,
    );
    final closeButton = V3Button.secondary(
      key: closeButtonKey,
      label: 'Close',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: close,
    );

    return KeyedSubtree(
      key: sheetKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3InlineMonoText(
            key: capsLabelKey,
            text: capsText,
            proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          V3MonoFloorBox.figureOnly(
            child: CoveAmount(
              key: totalAmountKey,
              amount: point.dayTotal,
              compact: false,
              style: V3Text.monoCard,
              color: V3Colors.ink,
            ),
          ),
          if (budgetLine != null) ...[
            const SizedBox(height: V3Space.xs),
            budgetLine,
          ],
          const SizedBox(height: V3Space.md),
          if (point.spends.isEmpty) ...[
            const ColoredBox(
              color: V3Colors.ink,
              child: SizedBox(height: V3Size.hairline, width: double.infinity),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: Text(
                // NO-FRAME: "Nothing from you this day." (PROPOSED 3, V3.21c).
                others.isEmpty
                    ? 'Nothing that day.'
                    : spendsNothingFromLine(
                        forViewer: lens.forViewer!,
                        partnerName: partnerName,
                      ),
                key: emptyStateKey,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            ),
          ] else
            for (final expense in point.spends)
              _V3DaySheetSpendRow(
                key: spendRowKey(expense.id),
                expense: expense,
                whoLabel: whoOf(expense),
                share: lens.isPicked ? lens.share(expense) : null,
                whose: lens.forViewer == false ? "$partnerLabel's" : 'your',
                textScale: textScale,
                onTap: () => onTapSpend != null
                    ? onTapSpend!(expense)
                    : V3SpendSheet.show(context, expense),
              ),
          if (others.isNotEmpty)
            V3SpendsOthersSection(
              line: spendsOthersLine(
                forViewer: lens.forViewer!,
                partnerName: partnerName,
              ),
              rows: [
                for (final expense in others)
                  _V3DaySheetSpendRow(
                    key: spendRowKey(expense.id),
                    expense: expense,
                    whoLabel: whoOf(expense),
                    textScale: textScale,
                    disabled: true,
                  ),
              ],
            ),
          const SizedBox(height: V3Space.pageMargin),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons =
                  textScale > 1.35 || constraints.maxWidth < 260.0;
              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    addButton,
                    const SizedBox(height: V3Space.sm),
                    closeButton,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: addButton),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: closeButton),
                ],
              );
            },
          ),
          const SizedBox(height: V3Space.gridGap),
          Text(
            'Tap a spend to see or change it.',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }
}

class _V3DaySheetSpendRow extends StatelessWidget {
  final LocalExpense expense;
  final String whoLabel;
  final double textScale;
  final VoidCallback? onTap;

  /// The picked person's part of a Both spend (`V3.21b`), or `null`.
  final V3ViewShare? share;
  final String whose;

  /// The other person's spend under the pick (`V3.21c`): no tap.
  final bool disabled;

  const _V3DaySheetSpendRow({
    super.key,
    required this.expense,
    required this.whoLabel,
    required this.textScale,
    this.onTap,
    this.share,
    this.whose = 'your',
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final leftLabel = '${expense.title} · $whoLabel';
    final amountFormatted = share == null
        ? '₹${formatCoveAmount(expense.amount)}'
        : spendAmountSpeech(expense, share!, whose: whose);
    final semanticLabel =
        '${expense.title}, paid by $whoLabel, $amountFormatted.';

    final titleWidget = V3InlineMonoText(
      text: leftLabel,
      proseStyle: V3Text.rowTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
      monoStyle: V3Text.monoAmount.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );

    final trailingAmount = V3SpendRowAmount(
      expense: expense,
      share: share,
      style: V3Text.monoAmount,
    );

    final rowContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ink,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: Align(
                alignment: Alignment.centerLeft,
                child: CoveReflowRow(
                  trailingGap: V3Space.gridGap,
                  stackGap: V3Space.xs,
                  allowStack: textScale > 1.35,
                  body: titleWidget,
                  trailing: trailingAmount,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (disabled) {
      return Semantics(
        container: true,
        enabled: false,
        label: semanticLabel,
        excludeSemantics: true,
        child: rowContent,
      );
    }

    if (onTap == null) {
      return Semantics(
        container: true,
        label: semanticLabel,
        child: rowContent,
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: CoveShape.border(
            V3Radius.iconPlate,
            smoothing: V3Radius.smoothing,
          ),
          onTap: onTap,
          child: rowContent,
        ),
      ),
    );
  }
}

class _OpenAddForDayAction {
  const _OpenAddForDayAction();
}

