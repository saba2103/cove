import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/providers/active_home_provider.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// Bottom sheet for filtering day-to-day spends (`V3.2j` item 2; Figma
/// `486:14221` `Cove · Spends · Filter spends` and `03-prototype/src/spends.js`
/// `SHEETS.filter`):
///
/// - Sections matching the frame (`486:14224`):
///   1. `WHO`: `Everyone`, `You`, `<Partner>` (solo homes omit partner).
///   2. `CATEGORY`: `All`, the eight canonical v3 categories in the frame's
///      order (`[V3SpendCategory.filterOrder]`), followed by any unmapped
///      categories ordered by spend count descending.
///   3. `PAID WITH`: `Any`, `UPI`, `Cash`, `Card`, `Bank transfer` (plus any
///      legacy custom stored methods).
///   4. `MONTH`: offered months (`<= currentMonth`) + `Any month`.
/// - Actions (`486:14288`): side-by-side compact pills `"Show <n> spend(s)"`
///   (`burnt` primary, applying to [v3SpendsFilterProvider] and closing) and
///   `"Clear all"` (`paper` secondary, resetting all filter selections).
class V3SpendsFilterSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spends_filter_sheet');
  static const ValueKey<String> showButtonKey =
      ValueKey<String>('v3_spends_filter_show_button');
  static const ValueKey<String> clearAllButtonKey =
      ValueKey<String>('v3_spends_filter_clear_all_button');

  static ValueKey<String> whoChipKey(String id) =>
      ValueKey<String>('v3_spends_filter_who_$id');

  static ValueKey<String> categoryChipKey(String label) =>
      ValueKey<String>('v3_spends_filter_cat_$label');

  static ValueKey<String> paymentChipKey(String key) =>
      ValueKey<String>('v3_spends_filter_pay_$key');

  static ValueKey<String> monthChipKey(String key) =>
      ValueKey<String>('v3_spends_filter_month_$key');

  final String searchQuery;
  final V3SpendFilter? initialFilter;
  final ValueChanged<V3SpendFilter>? onApply;
  final VoidCallback? onDismiss;

  const V3SpendsFilterSheet({
    super.key,
    this.searchQuery = '',
    this.initialFilter,
    this.onApply,
    this.onDismiss,
  });

  /// Presents [V3SpendsFilterSheet] over [V3Colors.scrim], returning the
  /// applied [V3SpendFilter] when `"Show <n> spend(s)"` is tapped (or `null`
  /// when dismissed via scrim/grabber without applying).
  static Future<V3SpendFilter?> show({
    required BuildContext context,
    String searchQuery = '',
  }) {
    return V3Sheet.show<V3SpendFilter>(
      context: context,
      barrierLabel: 'Dismiss filter spends',
      builder: (sheetContext) => V3SpendsFilterSheet(
        searchQuery: searchQuery,
        onDismiss: () => Navigator.of(sheetContext).pop(),
        onApply: (applied) => Navigator.of(sheetContext).pop(applied),
      ),
    );
  }

  @override
  ConsumerState<V3SpendsFilterSheet> createState() =>
      _V3SpendsFilterSheetState();
}

class _V3SpendsFilterSheetState extends ConsumerState<V3SpendsFilterSheet> {
  late V3SpendFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialFilter ?? ref.read(v3SpendsFilterProvider);
  }

  void _handleClearAll() {
    const cleared = V3SpendFilter();
    setState(() => _draft = cleared);
    ref.read(v3SpendsFilterProvider.notifier).clearAll();
  }

  void _handleApply() {
    ref.read(v3SpendsFilterProvider.notifier).setFilter(_draft);
    if (widget.onApply != null) {
      widget.onApply!(_draft);
    } else {
      widget.onDismiss?.call();
    }
  }

  bool _isMonthSelected(String monthKey, String viewedMonth) {
    if (_draft.monthMode == V3SpendMonthFilterMode.anyMonth) return false;
    final effective =
        _draft.resolveEffectiveMonth(viewedMonth: viewedMonth) ?? viewedMonth;
    return effective == monthKey;
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final categories = ref.watch(v3FilterCategoriesProvider);
    final paymentOptions = ref.watch(v3FilterPaymentOptionsProvider);
    final monthItems = ref.watch(v3MonthPickerItemsProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerLabel = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : 'Partner';
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);

    final int matchCount;
    if (widget.searchQuery.trim().isNotEmpty) {
      final searchRes = computeSpendSearchResults(
        allExpenses: allSpends,
        query: widget.searchQuery,
        filter: _draft,
        viewedMonth: viewedMonth,
        now: now,
        currentUserId: header.currentUserId,
        partnerLabel: partnerLabel,
        viewerProfileName: header.viewer.name,
        hasPartner: hasPartner,
        timeZoneOffset: tzOffset,
        accountsById: accountsById,
      );
      matchCount = searchRes.matches.length;
    } else {
      final matches = filterAndSearchSpends(
        expenses: allSpends,
        filter: _draft,
        viewedMonth: viewedMonth,
        now: now,
        currentUserId: header.currentUserId,
        viewerProfileName: header.viewer.name,
        timeZoneOffset: tzOffset,
        accountsById: accountsById,
      );
      matchCount = matches.length;
    }

    final showLabel =
        'Show $matchCount ${matchCount == 1 ? 'spend' : 'spends'}';

    final showButton = V3Button.primary(
      key: V3SpendsFilterSheet.showButtonKey,
      label: showLabel,
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: _handleApply,
    );
    final clearButton = V3Button.secondary(
      key: V3SpendsFilterSheet.clearAllButtonKey,
      label: 'Clear all',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: _handleClearAll,
    );

    return V3Sheet(
      key: V3SpendsFilterSheet.sheetKey,
      title: 'Filter spends',
      onDismiss: widget.onDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. WHO
          Text(
            'WHO',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3SpendsFilterSheet.whoChipKey('everyone'),
                label: 'Everyone',
                selected: _draft.who == V3SpendWhoFilter.everyone,
                onSelected: (_) => setState(
                  () => _draft = _draft.copyWith(who: V3SpendWhoFilter.everyone),
                ),
              ),
              V3Chip(
                key: V3SpendsFilterSheet.whoChipKey('you'),
                label: 'You',
                selected: _draft.who == V3SpendWhoFilter.you,
                onSelected: (_) => setState(
                  () => _draft = _draft.copyWith(who: V3SpendWhoFilter.you),
                ),
              ),
              if (hasPartner)
                V3Chip(
                  key: V3SpendsFilterSheet.whoChipKey('partner'),
                  label: partnerLabel,
                  selected: _draft.who == V3SpendWhoFilter.partner,
                  onSelected: (_) => setState(
                    () =>
                        _draft = _draft.copyWith(who: V3SpendWhoFilter.partner),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),

          // 2. CATEGORY
          Text(
            'CATEGORY',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3SpendsFilterSheet.categoryChipKey('All'),
                label: 'All',
                selected: _draft.category == null,
                onSelected: (_) =>
                    setState(() => _draft = _draft.copyWith(category: null)),
              ),
              for (final cat in categories)
                V3Chip(
                  key: V3SpendsFilterSheet.categoryChipKey(cat.label),
                  label: cat.label,
                  selected: _draft.category != null &&
                      matchesSpendCategory(_draft.category, cat.label),
                  onSelected: (_) => setState(
                    () => _draft = _draft.copyWith(category: cat.label),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),

          // 3. PAID WITH
          Text(
            'PAID WITH',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3SpendsFilterSheet.paymentChipKey('any'),
                label: 'Any',
                selected: !_draft.hasPaymentOrAccountFilter,
                onSelected: (_) => setState(
                  () => _draft = _draft.copyWith(
                    paymentMethod: null,
                    accountId: null,
                  ),
                ),
              ),
              for (final opt in paymentOptions)
                Builder(
                  builder: (context) {
                    final isSelected = opt.isAccountOption
                        ? _draft.accountId == opt.accountId
                        : (_draft.accountId == null &&
                            _draft.paymentMethod != null &&
                            matchesSpendPaymentMethod(
                              _draft.paymentMethod,
                              opt.key,
                            ));
                    final semLabel = opt.semanticLabel == null
                        ? null
                        : (isSelected
                            ? '${opt.semanticLabel}, selected'
                            : opt.semanticLabel);
                    return V3Chip(
                      key: V3SpendsFilterSheet.paymentChipKey(opt.key),
                      label: opt.label,
                      monoFigures: opt.monoFigures,
                      semanticLabel: semLabel,
                      selected: isSelected,
                      onSelected: (_) => setState(() {
                        if (opt.isAccountOption) {
                          _draft = _draft.copyWith(
                            accountId: opt.accountId,
                            paymentMethod: null,
                          );
                        } else {
                          _draft = _draft.copyWith(
                            paymentMethod: opt.key,
                            accountId: null,
                          );
                        }
                      }),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),

          // 4. MONTH
          Text(
            'MONTH',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              for (final m in monthItems)
                V3Chip(
                  key: V3SpendsFilterSheet.monthChipKey(m.month),
                  label: m.title,
                  selected: _isMonthSelected(m.month, viewedMonth),
                  onSelected: (_) => setState(() {
                    if (m.month == viewedMonth) {
                      _draft = _draft.copyWith(
                        monthMode: V3SpendMonthFilterMode.viewedMonth,
                        specificMonth: null,
                      );
                    } else {
                      _draft = _draft.copyWith(
                        monthMode: V3SpendMonthFilterMode.specificMonth,
                        specificMonth: m.month,
                      );
                    }
                  }),
                ),
              V3Chip(
                key: V3SpendsFilterSheet.monthChipKey('any'),
                label: 'Any month',
                selected: _draft.monthMode == V3SpendMonthFilterMode.anyMonth,
                onSelected: (_) => setState(
                  () => _draft = _draft.copyWith(
                    monthMode: V3SpendMonthFilterMode.anyMonth,
                    specificMonth: null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: V3Space.cardPadding),

          // Actions: Show <n> spends + Clear all
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons =
                  textScale > 1.35 || constraints.maxWidth < 280.0;
              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    showButton,
                    const SizedBox(height: V3Space.sheetTopPadding),
                    clearButton,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: showButton),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: clearButton),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
