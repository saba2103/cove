import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_max_width.dart';
import '../../features/app_shell.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_add.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_in_view.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_spend_sheet.dart';
import 'v3_spends_filter_sheet.dart';
import '../view/partner_words.dart';

/// Local, debounced Spends search page (`V3.2j` item 1; Figma `486:14166`
/// `Cove · Spends · Search ('auto')` and `03-prototype/src/spends.js`
/// `SCREENS.search`):
///
/// - Pushed via [CupertinoPageRoute] ([V3SpendsSearchPage.push]) from the
///   header search button on `V3SpendsPage`, so `<` back, Android/system Back,
///   and left-edge swipe-back all return to Spends.
/// - Searches **title**, **note**, **category**, and **amount** across all
///   months locally (zero network calls) with debounced input updates
///   ([debounceDuration], `180ms` default).
/// - Displays the four dropdown filter chips (`Everyone ⌄`, `All categories ⌄`,
///   `Any account ⌄`, `<Month> ⌄`) opening [V3SpendsFilterSheet], the summary
///   line (`"4 spends · ₹1,200 · all by you"`, or `"0 spends · ₹0"` when empty),
///   newest-first day-grouped result rows opening [V3SpendSheet], and the
///   `"Earlier"` past-months section (`486:14215`).
class V3SpendsSearchPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spends_search_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_spends_search_back');
  static const ValueKey<String> textFieldKey =
      ValueKey<String>('v3_spends_search_input');
  static const ValueKey<String> clearButtonKey =
      ValueKey<String>('v3_spends_search_clear');
  static const ValueKey<String> summaryKey =
      ValueKey<String>('v3_spends_search_summary');
  static const ValueKey<String> noResultsKey =
      ValueKey<String>('v3_spends_search_no_results');
  static const ValueKey<String> clearSearchAndFiltersKey =
      ValueKey<String>('v3_spends_search_clear_all');
  static const ValueKey<String> earlierSectionKey =
      ValueKey<String>('v3_spends_search_earlier_section');

  static ValueKey<String> filterChipKey(String id) =>
      ValueKey<String>('v3_spends_search_chip_$id');

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_spends_search_row_$expenseId');

  static ValueKey<String> earlierMonthRowKey(String monthKey) =>
      ValueKey<String>('v3_spends_search_earlier_$monthKey');

  static const Duration kDefaultDebounceDuration = Duration(milliseconds: 180);

  final String initialQuery;
  final bool autoFocus;
  final Duration debounceDuration;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3SpendsSearchPage({
    super.key,
    this.initialQuery = '',
    this.autoFocus = false,
    this.debounceDuration = kDefaultDebounceDuration,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  /// Pushes [V3SpendsSearchPage] via [CupertinoPageRoute].
  static Future<void> push(
    BuildContext context, {
    String initialQuery = '',
    bool autoFocus = true,
    Duration debounceDuration = kDefaultDebounceDuration,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3SpendsSearchPage(
          initialQuery: initialQuery,
          autoFocus: autoFocus,
          debounceDuration: debounceDuration,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SpendsSearchPage> createState() => _V3SpendsSearchPageState();
}

class _V3SpendsSearchPageState extends ConsumerState<V3SpendsSearchPage> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  Timer? _debounceTimer;
  late String _committedQuery;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    _committedQuery = widget.initialQuery;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleQueryChanged(String value) {
    setState(() {});
    _debounceTimer?.cancel();
    if (widget.debounceDuration <= Duration.zero) {
      setState(() => _committedQuery = value);
      return;
    }
    _debounceTimer = Timer(widget.debounceDuration, () {
      if (!mounted) return;
      setState(() => _committedQuery = value);
    });
  }

  void _handleClearQuery() {
    _debounceTimer?.cancel();
    _controller.clear();
    setState(() => _committedQuery = '');
  }

  /// "Clear search and filters" (`692:32532`, `wave9.js` `qReset`): empties
  /// the query and the filters; the month stays as it was.
  void _handleClearSearchAndFilters() {
    _handleClearQuery();
    final filter = ref.read(v3SpendsFilterProvider);
    ref.read(v3SpendsFilterProvider.notifier).setFilter(
          V3SpendFilter(
            monthMode: filter.monthMode,
            specificMonth: filter.specificMonth,
          ),
        );
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    _focusNode.unfocus();
    await V3SpendsFilterSheet.show(
      context: context,
      searchQuery: _committedQuery,
    );
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).maybePop();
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

  Future<void> _handleNavAdd(BuildContext context) async {
    final now = ref.homeNow();
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final filter = ref.watch(v3SpendsFilterProvider);
    final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerLabel = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final accountsById = ref.watch(v3AccountsByIdMapProvider);

    // The search follows the Who spent pick of the Spends page (`V3.21b`).
    final lens = ref.watch(v3SpendsPickLensProvider);
    final whose = lens.forViewer == false ? "$partnerLabel's" : 'your';
    final result = computeSpendSearchResults(
      allExpenses: lens.isPicked ? allSpends.where(lens.shows) : allSpends,
      amountOf: lens.amountOf,
      query: _committedQuery,
      filter: filter,
      viewedMonth: viewedMonth,
      now: now,
      currentUserId: header.currentUserId,
      partnerLabel: partnerLabel,
      viewerProfileName: header.viewer.name,
      hasPartner: hasPartner,
      timeZoneOffset: tzOffset,
      accountsById: accountsById,
    );

    final whoChipLabel = filter.whoChipLabel(partnerLabel: partnerLabel);
    final catChipLabel = filter.categoryChipLabel;
    final payChipLabel =
        filter.resolvePaymentChipLabel(accounts: accountsById.values);
    final monthChipLabel = result.expandedToAllMonths
        ? 'Any month'
        : filter.monthChipLabel(viewedMonth: viewedMonth, now: zonedNow);

    final topPad = V3Scaffold.topPaddingFor(context);
    final bottomPad = V3Scaffold.bottomClearanceFor(
      context,
      hasBottomNav: widget.hasBottomNav,
    );

    // Flatten day headers and spend rows so hundreds of results scroll lazily.
    final listEntries = <_V3SearchListEntry>[];
    for (var gIdx = 0; gIdx < result.dayGroups.length; gIdx++) {
      final group = result.dayGroups[gIdx];
      listEntries.add(_V3SearchDayHeaderEntry(group: group));
      for (final exp in group.spends) {
        final byYou = isSpendPaidByViewer(
          exp,
          currentUserId: header.currentUserId,
          viewerName: header.viewer.name,
        );
        listEntries.add(
          _V3SearchSpendRowEntry(
            expense: exp,
            whoLabel: byYou ? 'You' : partnerLabel,
          ),
        );
      }
    }

    final bodyContent = LayoutBuilder(
      builder: (context, constraints) {
        final availW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final maxContentW = CoveMaxWidth.maxWidthFor(context);
        final innerAvail = math.max(0.0, availW - V3Space.pageMargin * 2);
        final targetW = math.min(innerAvail, maxContentW);
        final hPad = math.max(V3Space.pageMargin, (availW - targetW) / 2.0);

        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            // 1. Search bar + 1dp ink rule
            // The search row stays put while the results scroll (V3.21d).
            V3PinnedHeaderSliver(
              color: V3Colors.bg,
              child: Padding(
                padding: EdgeInsets.only(
                  left: hPad,
                  right: hPad,
                  top: topPad,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    V3Pinned(child: _V3SearchTopBar(
                      controller: _controller,
                      focusNode: _focusNode,
                      autoFocus: widget.autoFocus,
                      hasText: _controller.text.isNotEmpty,
                      onBack: () => Navigator.of(context).maybePop(),
                      onChanged: _handleQueryChanged,
                      onClear: _handleClearQuery,
                    )),
                    const SizedBox(height: V3Space.xl),
                    const ColoredBox(
                      color: V3Colors.ink,
                      child: SizedBox(
                        height: V3Size.hairline,
                        width: double.infinity,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Full-bleed horizontal filter dropdown chip row (`486:14178`)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: V3Space.sheetTopPadding),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  child: Row(
                    children: [
                      _V3SearchFilterDropdownChip(
                        key: V3SpendsSearchPage.filterChipKey('who'),
                        label: whoChipLabel,
                        active: filter.who != V3SpendWhoFilter.everyone,
                        onTap: () => _openFilterSheet(context),
                      ),
                      const SizedBox(width: V3Space.sm),
                      _V3SearchFilterDropdownChip(
                        key: V3SpendsSearchPage.filterChipKey('category'),
                        label: catChipLabel,
                        active: filter.category != null,
                        onTap: () => _openFilterSheet(context),
                      ),
                      const SizedBox(width: V3Space.sm),
                      _V3SearchFilterDropdownChip(
                        key: V3SpendsSearchPage.filterChipKey('payment'),
                        label: payChipLabel,
                        active: filter.hasPaymentOrAccountFilter,
                        onTap: () => _openFilterSheet(context),
                      ),
                      const SizedBox(width: V3Space.sm),
                      _V3SearchFilterDropdownChip(
                        key: V3SpendsSearchPage.filterChipKey('month'),
                        label: monthChipLabel,
                        active: result.expandedToAllMonths ||
                            filter.monthMode ==
                                V3SpendMonthFilterMode.anyMonth ||
                            (filter.monthMode ==
                                    V3SpendMonthFilterMode.specificMonth &&
                                filter.specificMonth != viewedMonth),
                        onTap: () => _openFilterSheet(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 3. Summary line (`"4 spends · ₹1,200 · all by you"` / `"0 spends · ₹0"`)
            SliverPadding(
              padding: EdgeInsets.only(
                left: hPad,
                right: hPad,
                top: V3Space.xs,
                bottom: V3Space.xs,
              ),
              sliver: SliverToBoxAdapter(
                child: V3InlineMonoText(
                  key: V3SpendsSearchPage.summaryKey,
                  text: result.summaryLine,
                  proseStyle:
                      V3Text.secondary.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ),
            ),

            // 4. Lazy day-grouped matching spend rows (`486:14203`..`486:14214`)
            if (listEntries.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                sliver: SliverList.builder(
                  addAutomaticKeepAlives: false,
                  itemCount: listEntries.length,
                  itemBuilder: (context, index) {
                    final entry = listEntries[index];
                    return switch (entry) {
                      _V3SearchDayHeaderEntry() => _V3SearchDayHeader(
                          group: entry.group,
                        ),
                      _V3SearchSpendRowEntry() => _V3SearchSpendRow(
                          key: V3SpendsSearchPage.spendRowKey(entry.expense.id),
                          expense: entry.expense,
                          whoLabel: entry.whoLabel,
                          accountsById: accountsById,
                          share: lens.isPicked
                              ? lens.share(entry.expense)
                              : null,
                          whose: whose,
                          // PROPOSED 1: the spend opens over Search.
                          onTap: () =>
                              V3SpendSheet.show(context, entry.expense),
                        ),
                    };
                  },
                ),
              ),

            // 4b. Nothing matches (`692:32509`, change log 53, `wave9.js`).
            if (listEntries.isEmpty &&
                result.earlierMonths.isEmpty &&
                (_committedQuery.trim().isNotEmpty ||
                    filter !=
                        V3SpendFilter(
                          monthMode: filter.monthMode,
                          specificMonth: filter.specificMonth,
                        )))
              SliverPadding(
                padding: EdgeInsets.only(
                  left: hPad,
                  right: hPad,
                  top: V3Space.xl,
                ),
                sliver: SliverToBoxAdapter(
                  child: _V3SearchNoResults(
                    key: V3SpendsSearchPage.noResultsKey,
                    query: _committedQuery.trim(),
                    onClear: _handleClearSearchAndFilters,
                  ),
                ),
              ),

            // 5. `"Earlier"` past-months section (`486:14215`..`486:14218`)
            if (result.earlierMonths.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.only(
                  left: hPad,
                  right: hPad,
                  top: V3Space.xl,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    key: V3SpendsSearchPage.earlierSectionKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      V3Section(
                        label: 'Earlier',
                        trailing: result.earlierRightCaption == null
                            ? null
                            : V3InlineMonoText(
                                text: result.earlierRightCaption!,
                                proseStyle: V3Text.small.copyWith(
                                  color: V3Colors.graphite,
                                ),
                                monoStyle: V3Text.monoSmall.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: V3Colors.graphite,
                                ),
                              ),
                      ),
                      for (final item in result.earlierMonths)
                        _V3EarlierMonthRow(
                          key:
                              V3SpendsSearchPage.earlierMonthRowKey(item.month),
                          summary: item,
                          onTap: () {
                            ref
                                .read(v3SpendsFilterProvider.notifier)
                                .setMonthScope(
                                  mode: V3SpendMonthFilterMode.specificMonth,
                                  specificMonth: item.month,
                                );
                          },
                        ),
                    ],
                  ),
                ),
              ),

            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
          ],
        );
      },
    );

    final scaffold = Scaffold(
      key: V3SpendsSearchPage.pageKey,
      backgroundColor: V3Colors.bg,
      body: V3StatusBarBackdrop(
        color: V3Colors.bg,
        child: widget.hasBottomNav
            ? Stack(
                fit: StackFit.expand,
                children: [
                  bodyContent,
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Builder(
                      builder: (navContext) => V3Nav(
                        selected: V3NavPlace.money,
                        onSelect: (place) => _handleNavSelect(navContext, place),
                        onAdd: () => _handleNavAdd(navContext),
                      ),
                    ),
                  ),
                ],
              )
            : bodyContent,
      ),
    );

    if (V3ToastHost.maybeOf(context) != null) {
      return scaffold;
    }
    return V3ToastHost(
      aboveNavBar: widget.hasBottomNav,
      child: scaffold,
    );
  }
}

/// The empty result (`692:32509`): "Nothing matches “pottery class”" (or
/// "Nothing with these filters" with no words typed), the hint, and a white
/// "Clear search and filters" (`692:32532`).
class _V3SearchNoResults extends StatelessWidget {
  final String query;
  final VoidCallback onClear;

  const _V3SearchNoResults({
    super.key,
    required this.query,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            text: query.isEmpty
                // NO-FRAME: filters alone match nothing (V3.16i, the prototype's words).
                ? 'Nothing with these filters'
                : 'Nothing matches “$query”',
            proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoRow.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Text(
          'Try a shop name or a category, or clear the filters.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        V3Button.secondary(
          key: V3SpendsSearchPage.clearSearchAndFiltersKey,
          label: 'Clear search and filters',
          size: V3ButtonSize.small,
          onPressed: onClear,
        ),
      ],
    );
  }
}

sealed class _V3SearchListEntry {
  const _V3SearchListEntry();
}

class _V3SearchDayHeaderEntry extends _V3SearchListEntry {
  final SearchDayGroup group;
  const _V3SearchDayHeaderEntry({required this.group});
}

class _V3SearchSpendRowEntry extends _V3SearchListEntry {
  final LocalExpense expense;
  final String whoLabel;
  const _V3SearchSpendRowEntry({
    required this.expense,
    required this.whoLabel,
  });
}

class _V3SearchTopBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autoFocus;
  final bool hasText;
  final VoidCallback onBack;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _V3SearchTopBar({
    required this.controller,
    required this.focusNode,
    required this.autoFocus,
    required this.hasText,
    required this.onBack,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final backShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    final clearShape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    final backButton = Transform.translate(
      offset: const Offset(-V3Space.sm, 0),
      child: Semantics(
        button: true,
        enabled: true,
        onTap: onBack,
        label: 'Back',
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: V3SpendsSearchPage.backButtonKey,
            customBorder: backShape,
            onTap: onBack,
            child: SizedBox(
              width: V3Size.minTapTarget,
              height: V3Size.minTapTarget,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: V3Space.sm),
                  child: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.fabIcon,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    const pillVerticalInset =
        (V3Size.minTapTarget - V3Size.sectionHeight) / 2;
    final useCompactSearchPad = textScale > 1.0;
    final textVerticalPad = useCompactSearchPad
        ? V3Space.sheetTopPadding
        : V3Space.sheetTopPadding + pillVerticalInset + (V3Size.iconStroke / 1.5);
    final pillField = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: (hasText || useCompactSearchPad)
                    ? 0.0
                    : pillVerticalInset,
              ),
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.toast,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: V3Space.md,
              right: hasText ? 0.0 : V3Space.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                V3Icons.of(
                  V3IconKey.search,
                  size: V3Size.navIcon,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (!hasText)
                        IgnorePointer(
                          child: ExcludeSemantics(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: textVerticalPad,
                              ),
                              child: Text(
                                'Search spends',
                                style: V3Text.cardTitle.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: V3Colors.midText,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Semantics(
                        label: 'Search spends',
                        textField: true,
                        child: TextField(
                          key: V3SpendsSearchPage.textFieldKey,
                          controller: controller,
                          focusNode: focusNode,
                          autofocus: autoFocus,
                          maxLines: textScale > 1.0 ? null : 1,
                          textInputAction: TextInputAction.search,
                          onChanged: onChanged,
                          style: V3Text.cardTitle.copyWith(
                            fontWeight: FontWeight.w500,
                            color: V3Colors.ink,
                          ),
                          cursorColor: V3Colors.burnt,
                          decoration: InputDecoration(
                            isCollapsed: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              vertical: textVerticalPad,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (hasText)
                Semantics(
                  button: true,
                  enabled: true,
                  onTap: onClear,
                  label: 'Clear search',
                  excludeSemantics: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: V3SpendsSearchPage.clearButtonKey,
                      customBorder: clearShape,
                      onTap: onClear,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: V3Size.minTapTarget,
                          minHeight: V3Size.minTapTarget,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(
                            left: V3Space.sm,
                            right: V3Space.md,
                          ),
                          child: Align(
                            alignment: Alignment.centerRight,
                            widthFactor: 1.0,
                            child: Text(
                              'Clear',
                              style: V3Text.pill.copyWith(
                                color: V3Colors.graphite,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        backButton,
        const SizedBox(width: V3Space.xxs),
        Expanded(child: pillField),
      ],
    );
  }
}

class _V3SearchFilterDropdownChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _V3SearchFilterDropdownChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderSide = active
        ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
        : BorderSide.none;
    final shape = CoveShape.border(
      V3Radius.menuItem,
      side: borderSide,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      selected: active,
      enabled: true,
      onTap: onTap,
      label: '$label, filter spends',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.menuItem,
                  color: V3Colors.paper,
                  side: borderSide,
                  smoothing: V3Radius.smoothing,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.chipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.gridGap,
                      vertical: V3Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        V3InlineMonoText(
                          text: label,
                          proseStyle: V3Text.pill.copyWith(color: V3Colors.ink),
                          monoStyle: V3Text.monoRow.copyWith(
                            color: V3Colors.ink,
                          ),
                        ),
                        const SizedBox(width: V3Space.xs),
                        V3Icons.of(
                          V3IconKey.chevronDown,
                          size: V3Size.chevron,
                          color: V3Colors.graphite,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3SearchDayHeader extends StatelessWidget {
  final SearchDayGroup group;

  const _V3SearchDayHeader({required this.group});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final showSubtotal = group.spends.length > 1;
    final totalFormatted = '₹${formatCoveAmount(group.dayTotal)}';
    final semanticLabel = showSubtotal
        ? '${group.headerLabel}, $totalFormatted.'
        : '${group.headerLabel}.';

    final leftLabel = V3InlineMonoText(
      text: group.headerLabel,
      proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final Widget? rightSubtotal = showSubtotal
        ? CoveAmount(
            amount: group.dayTotal,
            compact: false,
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
            ),
            color: V3Colors.graphite,
          )
        : null;

    return Semantics(
      header: true,
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(
          top: V3Space.md,
          bottom: V3Space.sm,
        ),
        child: rightSubtotal == null
            ? leftLabel
            : (textScale > 1.5
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xxs,
                    children: [leftLabel, rightSubtotal],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: leftLabel),
                      const SizedBox(width: V3Space.sm),
                      rightSubtotal,
                    ],
                  )),
      ),
    );
  }
}

class _V3SearchSpendRow extends StatelessWidget {
  final LocalExpense expense;
  final String whoLabel;
  final Map<String, LocalAccount> accountsById;
  final VoidCallback onTap;
  final V3ViewShare? share;
  final String whose;

  const _V3SearchSpendRow({
    super.key,
    required this.expense,
    required this.whoLabel,
    required this.accountsById,
    required this.onTap,
    this.share,
    this.whose = 'your',
  });

  @override
  Widget build(BuildContext context) {
    final categoryLabel = resolveSpendCategoryLabel(expense.category);
    final howLabel = resolveSpendPaidWithLabel(
      expense,
      accountsById: accountsById,
    );
    final howSpeechLabel = resolveSpendPaidWithSpeechLabel(
      expense,
      accountsById: accountsById,
    );
    final metaParts = <String>[
      categoryLabel,
      whoLabel,
      ?howLabel,
    ];
    final metaStr = metaParts.join(' · ');
    final amountStr = share == null
        ? '₹${formatCoveAmount(expense.amount)}'
        : spendAmountSpeech(expense, share!, whose: whose);
    final howSpeech = howSpeechLabel != null ? ', $howSpeechLabel' : '';
    final semanticSummary =
        '${expense.title}, $amountStr, $categoryLabel, paid by $whoLabel$howSpeech.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.line,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        V3Row(
          title: expense.title,
          titleWidget: V3InlineMonoText(
            text: expense.title,
            proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoAmount.copyWith(
              fontWeight: FontWeight.w600,
              color: V3Colors.ink,
            ),
          ),
          subLineWidget: V3InlineMonoText(
            text: metaStr,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          trailing: V3SpendRowAmount(
            expense: expense,
            share: share,
            style: V3Text.monoAmount,
          ),
          showSeparator: false,
          semanticLabel: semanticSummary,
          excludeSemanticsWhenLabeled: true,
          onTap: onTap,
        ),
      ],
    );
  }
}

class _V3EarlierMonthRow extends StatelessWidget {
  final SearchEarlierMonthSummary summary;
  final VoidCallback onTap;

  const _V3EarlierMonthRow({
    super.key,
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final totalStr = '₹${formatCoveAmount(summary.total)}';
    final semanticLabel =
        '${summary.monthTitle}, ${summary.subline}, $totalStr.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.line,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        V3Row(
          title: summary.monthTitle,
          titleWidget: V3InlineMonoText(
            text: summary.monthTitle,
            proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoAmount.copyWith(
              fontWeight: FontWeight.w600,
              color: V3Colors.ink,
            ),
          ),
          subLineWidget: V3InlineMonoText(
            text: summary.subline,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          trailing: CoveAmount(
            amount: summary.total,
            compact: false,
            style: V3Text.monoAmount,
            color: V3Colors.ink,
          ),
          showSeparator: false,
          semanticLabel: semanticLabel,
          excludeSemanticsWhenLabeled: true,
          onTap: onTap,
        ),
      ],
    );
  }
}
