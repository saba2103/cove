import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../home/home_headline.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_detail_sheet.dart';
import 'v3_edit_holding_form.dart';
import 'v3_saving_detail_widgets.dart';
import 'v3_saving_sheets.dart';
import 'v3_update_values_sheet.dart';
import 'v3_savings_page_sections.dart' show V3SectionMeta;
import '../commitments/commitment_providers.dart'
    show v3ViewerCommitmentRoleProvider;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../view/v3_view_scope.dart' show v3ViewScopeProvider;
import 'saving_who_put_in.dart';

/// "7.1" / "7" for a rate line, one decimal at most.
String formatSavingRatePct(double rate) {
  final rounded = (rate * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}

/// A holding, one kind of saving up close, as a tall item sheet (V3.14e,
/// changes 27, 44; Figma `692:30542` Mutual funds, `692:31175` Edit Mutual
/// funds; prototype `wave8.js` `IV`, `wave6.js` `SHEETS.editHolding`).
///
/// Replaces the kind page (`V3.6e` item 5). The holding opens over Savings;
/// the pencil turns the same sheet into **Edit `<kind>`**. A SIP or saving
/// row opens its own sheet in place with ‹ back.
abstract final class V3HoldingItem {
  static V3ItemPage pageById(String kindKey, {String name = 'Saving'}) {
    final clean = name.trim().isEmpty ? 'Saving' : name.trim();
    return V3ItemPage(
      id: 'holding:$kindKey',
      name: clean,
      tall: true,
      editTitle: 'Edit $clean',
      editKey: V3HoldingView.editKey,
      view: (_) => V3HoldingView(kindKey: kindKey),
      edit: (_, form) => V3EditHoldingForm(kindKey: kindKey, form: form),
    );
  }

  /// Opens the holding over the page [context] is on, or in place inside an
  /// item sheet.
  static Future<void> open(BuildContext context, String kindKey) {
    final container = ProviderScope.containerOf(context, listen: false);
    final kind = container.read(v3SavingKindByKeyProvider(kindKey));
    return V3ItemSheet.open(context, pageById(kindKey, name: kind.name));
  }
}

/// The read-only holding view (was the kind page, `V3.6e` item 5; Figma
/// `486:24978`). Typed kinds show the "Values from" card when the typed worth
/// is older than a month (Update opens Update values over the sheet); rate
/// kinds say Cove works the worth out from the rate; an empty kind shows
/// "Add a saving".
///
/// 1. **Header** (view): the kind's name.
/// 2. **Hero** (view): worth now, put in, the growth line.
/// 3. **Values from** card with **Update** (action), or the rate line.
/// 3b. **Who put it in** (view, `V3.15h`): with a real split, in Together,
///    the two cards and each person's funds; otherwise a Details row.
/// 4. **Coming up** and **History** (view); each row opens its SIP or
///    saving in place (action), All history (action).
class V3HoldingView extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_kind_page');

  /// The pencil.
  static const ValueKey<String> editKey = ValueKey<String>('v3_kind_edit');
  static const ValueKey<String> heroKey = ValueKey<String>('v3_kind_hero');
  static const ValueKey<String> putInKey = ValueKey<String>('v3_kind_put_in');
  static const ValueKey<String> growthKey = ValueKey<String>('v3_kind_growth');
  static const ValueKey<String> valuesCardKey =
      ValueKey<String>('v3_kind_values_card');
  static const ValueKey<String> updateKey = ValueKey<String>('v3_kind_update');
  static const ValueKey<String> rateLineKey =
      ValueKey<String>('v3_kind_rate_line');
  static const ValueKey<String> comingUpKey =
      ValueKey<String>('v3_kind_coming_up');
  static const ValueKey<String> historyKey = ValueKey<String>('v3_kind_history');
  static const ValueKey<String> allHistoryKey =
      ValueKey<String>('v3_kind_all_history');
  static const ValueKey<String> addSavingKey =
      ValueKey<String>('v3_kind_add_saving');
  static const ValueKey<String> stubSheetKey =
      ValueKey<String>('v3_kind_stub_sheet');
  static const ValueKey<String> whoRowKey = ValueKey<String>('v3_kind_who_row');
  static const ValueKey<String> whoCardsKey =
      ValueKey<String>('v3_kind_who_cards');
  static const ValueKey<String> youFundsKey =
      ValueKey<String>('v3_kind_funds_you');
  static const ValueKey<String> partnerFundsKey =
      ValueKey<String>('v3_kind_funds_partner');

  static ValueKey<String> comingUpRowKey(String sipId, String dueOn) =>
      ValueKey<String>('v3_kind_coming_up_${sipId}_$dueOn');
  static ValueKey<String> historyMonthKey(String monthKey) =>
      ValueKey<String>('v3_kind_history_month_$monthKey');
  static ValueKey<String> historyRowKey(String entryId) =>
      ValueKey<String>('v3_kind_history_row_$entryId');

  /// History shown on the page; the rest sit behind "All history".
  static const int historyMonthsOnPage = 3;
  static const int historyRowsOnPage = 12;

  final String kindKey;
  final bool? isDebugBuildOverride;

  /// Test hooks. When `null`, Update values opens the V3.6f sheet and All
  /// history a debug-only stub sheet.
  final VoidCallback? onOpenUpdateValues;
  final VoidCallback? onOpenAllHistory;

  const V3HoldingView({
    super.key,
    required this.kindKey,
    this.isDebugBuildOverride,
    this.onOpenUpdateValues,
    this.onOpenAllHistory,
  });

  @override
  ConsumerState<V3HoldingView> createState() => _V3HoldingViewState();
}

class _V3HoldingViewState extends ConsumerState<V3HoldingView> {
  bool get _isDebugBuild => widget.isDebugBuildOverride ?? kDebugMode;

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ItemSheet.maybeOf(context)?.toastHost ?? V3ToastHost.maybeOf(context);

  Future<void> _openStub(BuildContext context, String title) async {
    if (!_isDebugBuild) return;
    await V3Sheet.show<void>(
      context: context,
      builder: (_) => Padding(
        key: V3HoldingView.stubSheetKey,
        padding: const EdgeInsets.fromLTRB(
          V3Space.pageMargin,
          V3Space.lg,
          V3Space.pageMargin,
          V3Space.sheetBottom,
        ),
        child: Text(title, style: V3Text.sheetTitle.copyWith(color: V3Colors.ink)),
      ),
    );
  }

  void _update(BuildContext context) {
    if (widget.onOpenUpdateValues != null) {
      widget.onOpenUpdateValues!();
      return;
    }
    unawaited(
      openUpdateValuesSheet(context, toastHost: _toastHost(context)),
    );
  }

  void _allHistory(BuildContext context) {
    if (widget.onOpenAllHistory != null) {
      widget.onOpenAllHistory!();
      return;
    }
    unawaited(_openStub(context, 'History'));
  }

  /// Every SIP and saving row opens its detail (`V3.10e`).
  void _openDetail(BuildContext context, String id) =>
      unawaited(openSavingDetail(context, id));

  Future<void> _addSaving(BuildContext context) => openAddSaving(
        context,
        initialDraft: V3AddSavingDraft(kindKey: widget.kindKey),
        toastHost: _toastHost(context),
      );

  Widget _sorted(double order, Widget child) => Semantics(
        sortKey: OrdinalSortKey(order),
        container: true,
        explicitChildNodes: true,
        child: RepaintBoundary(child: child),
      );

  @override
  Widget build(BuildContext hostContext) {
    final holding = ref.watch(v3HoldingForKindProvider(widget.kindKey));
    final comingUp = ref.watch(v3ComingUpForKindProvider(widget.kindKey));
    final history =
        ref.watch(v3SavingHistoryGroupsForKindProvider(widget.kindKey));
    final now = ref.watch(homeClockNowProvider);
    final kind = holding.kind;
    final rate = kind.ratePct;
    final isRate = kind.isRateBased && rate != null;
    final items = comingUp.displayItems;
    final isEmpty = !holding.hasMoney && items.isEmpty && history.isEmpty;

    final body = <Widget>[];
    void add(double order, Widget w, {double gapBefore = 0}) {
      if (gapBefore > 0) body.add(SizedBox(height: gapBefore));
      body.add(_sorted(order, w));
    }

    add(2, _KindHero(holding: holding));

    if (isEmpty) {
      add(
        3,
        Align(
          alignment: Alignment.centerLeft,
          child: V3Button.primary(
            key: V3HoldingView.addSavingKey,
            label: 'Add a saving',
            size: V3ButtonSize.small,
            onPressed: () => _addSaving(hostContext),
          ),
        ),
        gapBefore: V3Space.lg,
      );
    } else if (isRate) {
      add(
        3,
        V3SavingMetaLine(
          'Cove works this out from the ${formatSavingRatePct(rate)}% rate.',
          key: V3HoldingView.rateLineKey,
          style: V3Text.secondary,
        ),
        gapBefore: V3Space.md,
      );
    } else {
      final typed = holding.latestTypedValue;
      if (typed != null &&
          isSavingTypedValueStale(asOnDateKey: typed.asOn, now: now)) {
        add(
          3,
          _ValuesFromCard(
            asOn: typed.asOn,
            onUpdate: () => _update(hostContext),
          ),
          gapBefore: V3Space.md,
        );
      }
    }

    // Who put it in (`V3.15h`, change log 24; Figma 692:31081, 692:30807).
    final household = resolveSavingHouseholdContext(ref);
    if (household.hasPartner && !isEmpty) {
      final who = computeHoldingWho(
        entries: holding.entries,
        viewerRole: ref.watch(v3ViewerCommitmentRoleProvider),
      );
      final together = ref.watch(v3ViewScopeProvider).isTogether;
      if (who.kind == V3HoldingWhoKind.split && together) {
        add(
          3.5,
          _HoldingWhoPutIn(
            holding: holding,
            who: who,
            partnerName: household.partnerName,
          ),
          gapBefore: V3Space.lg,
        );
      } else if (who.kind != V3HoldingWhoKind.none) {
        add(
          3.5,
          V3SavingDetailRow(
            key: V3HoldingView.whoRowKey,
            label: 'Who put it in',
            value: who.detailsValue(household.partnerName),
            showSeparator: false,
          ),
          gapBefore: V3Space.sm,
        );
      }
    }

    if (items.isNotEmpty) {
      add(
        4,
        Column(
          key: V3HoldingView.comingUpKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V3Section(
              label: 'Coming up',
              trailing: V3SectionMeta(
                '${items.length} ${items.length == 1 ? 'SIP' : 'SIPs'}',
              ),
            ),
            for (var i = 0; i < items.length; i++)
              V3SavingListRow(
                key: V3HoldingView.comingUpRowKey(
                  items[i].sip.subscriptionId,
                  items[i].dueOn,
                ),
                title: items[i].sip.name,
                subtitle: items[i].kindPageSubtitle,
                amount: items[i].amount,
                showSeparator: i < items.length - 1,
                onTap: () => _openDetail(
                  hostContext,
                  items[i].sip.subscriptionId,
                ),
              ),
          ],
        ),
        gapBefore: V3Space.xl + V3Space.md,
      );
    }

    if (history.isNotEmpty) {
      final rows = <Widget>[];
      var shownRows = 0;
      for (final g in history.take(V3HoldingView.historyMonthsOnPage)) {
        if (shownRows >= V3HoldingView.historyRowsOnPage) break;
        final parsedYear = int.parse(g.monthKey.substring(0, 4));
        rows.add(
          Padding(
            key: V3HoldingView.historyMonthKey(g.monthKey),
            padding: const EdgeInsets.only(top: V3Space.md, bottom: V3Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      parsedYear == now.year
                          ? g.monthUpperName
                          : g.headerWithOptionalYear(now.year),
                      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                    ),
                  ),
                ),
                Text(
                  g.formattedMonthTotal,
                  style: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
        );
        final groupItems = g.items
            .take(V3HoldingView.historyRowsOnPage - shownRows)
            .toList();
        for (var i = 0; i < groupItems.length; i++) {
          final it = groupItems[i];
          rows.add(
            V3SavingListRow(
              key: V3HoldingView.historyRowKey(it.entry.id),
              title: it.kindPageTitle,
              subtitle: it.kindPageSubtitle,
              amount: it.amount,
              showSeparator: i < groupItems.length - 1,
              onTap: () => _openDetail(hostContext, it.entry.id),
            ),
          );
        }
        shownRows += groupItems.length;
      }
      add(
        5,
        Column(
          key: V3HoldingView.historyKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const V3Section(
              label: 'History',
              trailing: V3SectionMeta('Newest first'),
            ),
            ...rows,
            V3SavingArrowLink(
              linkKey: V3HoldingView.allHistoryKey,
              label: 'All history',
              onTap: () => _allHistory(hostContext),
            ),
          ],
        ),
        gapBefore: V3Space.xl + V3Space.md,
      );
    }

    return Column(
      key: V3HoldingView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sorted(
          1,
          Semantics(
            header: true,
            child: Text(
              kind.name,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
        ),
        const SizedBox(height: V3Space.lg),
        ...body,
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

/// "WORTH NOW" with the hero, "PUT IN" and the growth line (`486:24984`).
class _KindHero extends StatelessWidget {
  final V3HoldingByKind holding;
  const _KindHero({required this.holding});

  @override
  Widget build(BuildContext context) {
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final worth = (holding.worthNowPaise / 100).roundToDouble();
    final grown = (holding.grownPaise / 100).round() * 100;
    final showGrowth = holding.netPutInPaise > 0 &&
        !holding.worthFallsBackToPutIn;
    final growthLine = formatHoldingGrowthLine(
      grownPaise: grown,
      putInPaise: holding.netPutInPaise,
      includeVerb: true,
    );
    final negative = grown < 0;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);

    final hero = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: CoveAmount(
        key: V3HoldingView.heroKey,
        amount: worth,
        compact: false,
        style: V3Text.monoBig,
        color: V3Colors.ink,
      ),
    );
    // One node, so the label is read with its figure, after the hero (V3.6j).
    final putIn = MergeSemantics(
      child: Column(
        crossAxisAlignment:
            scale > 1.3 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Text('PUT IN', style: caps),
          const SizedBox(height: V3Space.xxs),
          Text(
            formatSavingFullAmount(holding.putIn),
            key: V3HoldingView.putInKey,
            style: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: V3Size.hairline, thickness: V3Size.hairline, color: V3Colors.ink),
        const SizedBox(height: V3Space.md),
        Text('WORTH NOW', style: caps),
        const SizedBox(height: V3Space.xs),
        if (scale > 1.3) ...[
          hero,
          const SizedBox(height: V3Space.sm),
          putIn,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: hero),
              const SizedBox(width: V3Space.gridGap),
              putIn,
            ],
          ),
        if (showGrowth) ...[
          const SizedBox(height: V3Space.sm),
          V3SavingMetaLine(
            growthLine,
            key: V3HoldingView.growthKey,
            textAlign: scale > 1.3 ? TextAlign.left : TextAlign.right,
            style: V3Text.small.copyWith(fontWeight: FontWeight.w700),
            color: negative ? V3Colors.burnt : V3Colors.goodTextOnBg,
          ),
          if (negative) ...[
            const SizedBox(height: V3Space.xxs),
            V3SavingMetaLine(
              kNegativeMarketGrowthLine,
              textAlign: scale > 1.3 ? TextAlign.left : TextAlign.right,
            ),
          ],
        ],
      ],
    );
  }
}

/// "Values from 1 Oct. Markets moved since." with "Update" (`486:24996`).
class _ValuesFromCard extends StatelessWidget {
  final String asOn;
  final VoidCallback onUpdate;
  const _ValuesFromCard({required this.asOn, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final title = 'Values from ${formatSavingDayShortMonth(asOn)}';
    const line = 'Markets moved since. Update to see today’s worth.';
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final text = Semantics(
      container: true,
      label: '$title. $line',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3SavingMetaLine(
            title,
            style: V3Text.rowTitle,
            color: V3Colors.ink,
          ),
          const SizedBox(height: V3Space.xxs),
          const V3SavingMetaLine(line),
        ],
      ),
    );
    final button = V3Button.primary(
      key: V3HoldingView.updateKey,
      label: 'Update',
      size: V3ButtonSize.small,
      onPressed: onUpdate,
    );
    return DecoratedBox(
      key: V3HoldingView.valuesCardKey,
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.md),
        child: scale > 1.3
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [text, const SizedBox(height: V3Space.gridGap), button],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: V3Space.gridGap),
                  button,
                ],
              ),
      ),
    );
  }
}


/// Who put it in for one holding (Figma 692:31081): the two cards of
/// `V3.15g`, adding up to Put in, then each person's funds with what they are
/// worth now ("You · 2", "₹1,39,750 now"; 692:30807).
class _HoldingWhoPutIn extends ConsumerWidget {
  final V3HoldingByKind holding;
  final V3HoldingWho who;
  final String partnerName;

  const _HoldingWhoPutIn({
    required this.holding,
    required this.who,
    required this.partnerName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);
    final partner = header.partner ?? V3AvatarPerson(name: partnerName);
    final funds = computeHoldingPersonFunds(
      holding: holding,
      sips: ref.watch(v3SavingSipsProvider),
      viewerRole: ref.watch(v3ViewerCommitmentRoleProvider),
      partnerName: partnerName,
    );

    Widget section(Key key, String name, V3HoldingPersonFunds f) {
      final rows = f.rows;
      return Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(
            label: '$name · ${rows.length}',
            monoDigits: true,
            trailing: V3SectionMeta(
              '${formatSavingFullAmount(paiseToSavingRupees(f.worthPaise))} now',
            ),
          ),
          for (var i = 0; i < rows.length; i++)
            V3SavingListRow(
              title: rows[i].title,
              subtitle: rows[i].subtitle,
              amount: paiseToSavingRupees(rows[i].worthPaise),
              status: rows[i].putInPaise > 0
                  ? formatHoldingGrowthLine(
                      grownPaise: rows[i].grownPaise,
                      putInPaise: rows[i].putInPaise,
                    )
                  : null,
              statusColor: rows[i].grownPaise < 0
                  ? V3Colors.burnt
                  : V3Colors.goodTextOnBg,
              showSeparator: i < rows.length - 1,
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3WhoCardsSection(
          key: V3HoldingView.whoCardsKey,
          label: 'Who put it in',
          you: V3WhoCardSide(
            person: header.viewer,
            name: 'You',
            amount: who.breakdown.youAmount,
          ),
          partner: V3WhoCardSide(
            person: partner,
            name: partnerName,
            amount: who.breakdown.ancyAmount,
          ),
        ),
        if (funds.viewer.rows.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          section(V3HoldingView.youFundsKey, 'You', funds.viewer),
        ],
        if (funds.partner.rows.isNotEmpty) ...[
          const SizedBox(height: V3Space.lg),
          section(V3HoldingView.partnerFundsKey, partnerName, funds.partner),
        ],
      ],
    );
  }
}
