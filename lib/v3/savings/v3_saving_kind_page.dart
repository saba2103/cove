import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_detail_sheet.dart';
import 'v3_saving_detail_widgets.dart';
import 'v3_saving_sheets.dart';
import 'v3_update_values_sheet.dart';
import 'v3_savings_page_sections.dart' show V3SectionMeta;

/// "7.1" / "7" for a rate line, one decimal at most.
String formatSavingRatePct(double rate) {
  final rounded = (rate * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}

/// Cove v3 kind page, one kind of saving up close (`V3.6e` item 5; Figma
/// `486:24978` Mutual funds). Typed kinds show the "Values from" card when the
/// typed worth is older than a month; rate kinds (PPF, fixed deposit) say Cove
/// works the worth out from the rate; an empty kind shows "Add a saving".
class V3SavingKindPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_kind_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_kind_back');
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
  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// Test hooks. When `null`, Update values opens the V3.6f sheet and All
  /// history a debug-only stub sheet.
  final VoidCallback? onOpenUpdateValues;
  final VoidCallback? onOpenAllHistory;

  const V3SavingKindPage({
    super.key,
    required this.kindKey,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onSelectNavPlace,
    this.onOpenUpdateValues,
    this.onOpenAllHistory,
  });

  static Future<void> push(
    BuildContext context, {
    required String kindKey,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: const RouteSettings(name: '/v3/savings/kind'),
        builder: (_) => V3SavingKindPage(
          kindKey: kindKey,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SavingKindPage> createState() => _V3SavingKindPageState();
}

class _V3SavingKindPageState extends ConsumerState<V3SavingKindPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackController = ScrollController();

  ScrollController get _controller =>
      widget.scrollController ?? _fallbackController;
  bool get _isDebugBuild => widget.isDebugBuildOverride ?? kDebugMode;

  @override
  void dispose() {
    _fallbackController.dispose();
    super.dispose();
  }

  Future<void> _openStub(BuildContext context, String title) async {
    if (!_isDebugBuild) return;
    await V3Sheet.show<void>(
      context: context,
      builder: (_) => Padding(
        key: V3SavingKindPage.stubSheetKey,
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
    unawaited(openUpdateValuesSheet(context));
  }

  void _allHistory(BuildContext context) {
    if (widget.onOpenAllHistory != null) {
      widget.onOpenAllHistory!();
      return;
    }
    unawaited(_openStub(context, 'History'));
  }

  /// Every SIP and saving row opens its detail (`V3.10e`).
  void _openDetail(BuildContext context, String id) => unawaited(
        openSavingDetail(
          context,
          id,
          toastHost: V3ToastHost.maybeOf(context) ??
              _localToastHostKey.currentState,
        ),
      );

  Future<void> _addSaving(BuildContext context) => openAddSaving(
        context,
        initialDraft: V3AddSavingDraft(kindKey: widget.kindKey),
        toastHost: V3ToastHost.maybeOf(context) ??
            _localToastHostKey.currentState,
      );

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    if (widget.onSelectNavPlace != null) {
      widget.onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Widget? _bottomBar(BuildContext hostContext) {
    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return RepaintBoundary(
      child: Builder(
        builder: (navContext) => V3Nav(
          selected: V3NavPlace.money,
          onSelect: (p) => _handleNavSelect(navContext, p),
          onAdd: () => V3AddFlow.show(
            navContext,
            anchor: ref.read(homeClockNowProvider),
          ),
        ),
      ),
    );
  }

  Widget _sorted(double order, Widget child) => Semantics(
        sortKey: OrdinalSortKey(order),
        container: true,
        explicitChildNodes: true,
        child: RepaintBoundary(child: child),
      );

  Widget _buildPage(BuildContext hostContext) {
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
            key: V3SavingKindPage.addSavingKey,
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
          key: V3SavingKindPage.rateLineKey,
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

    if (items.isNotEmpty) {
      add(
        4,
        Column(
          key: V3SavingKindPage.comingUpKey,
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
                key: V3SavingKindPage.comingUpRowKey(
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
      for (final g in history.take(V3SavingKindPage.historyMonthsOnPage)) {
        if (shownRows >= V3SavingKindPage.historyRowsOnPage) break;
        final parsedYear = int.parse(g.monthKey.substring(0, 4));
        rows.add(
          Padding(
            key: V3SavingKindPage.historyMonthKey(g.monthKey),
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
            .take(V3SavingKindPage.historyRowsOnPage - shownRows)
            .toList();
        for (var i = 0; i < groupItems.length; i++) {
          final it = groupItems[i];
          rows.add(
            V3SavingListRow(
              key: V3SavingKindPage.historyRowKey(it.entry.id),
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
          key: V3SavingKindPage.historyKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const V3Section(
              label: 'History',
              trailing: V3SectionMeta('Newest first'),
            ),
            ...rows,
            V3SavingArrowLink(
              linkKey: V3SavingKindPage.allHistoryKey,
              label: 'All history',
              onTap: () => _allHistory(hostContext),
            ),
          ],
        ),
        gapBefore: V3Space.xl + V3Space.md,
      );
    }

    return V3Scaffold(
      key: V3SavingKindPage.pageKey,
      controller: _controller,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(hostContext),
      headerGap: V3Space.xl,
      bottomBar: _bottomBar(hostContext),
      header: _sorted(
        1,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            V3SavingBackButton(
              key: V3SavingKindPage.backKey,
              onTap: () => Navigator.of(hostContext).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                kind.name,
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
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
        key: V3SavingKindPage.heroKey,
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
            key: V3SavingKindPage.putInKey,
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
            key: V3SavingKindPage.growthKey,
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
      key: V3SavingKindPage.updateKey,
      label: 'Update',
      size: V3ButtonSize.small,
      onPressed: onUpdate,
    );
    return DecoratedBox(
      key: V3SavingKindPage.valuesCardKey,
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
