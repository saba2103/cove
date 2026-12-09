import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'saving_view.dart';
import 'v3_saving_detail_sheet.dart';
import 'v3_savings_page_sections.dart';

/// Keeps only the rows [keep] accepts and works the month totals out again.
List<V3SavingHistoryMonthGroup> filterSavingHistoryGroups(
  List<V3SavingHistoryMonthGroup> groups,
  bool Function(V3SavingHistoryItem item) keep,
) {
  final out = <V3SavingHistoryMonthGroup>[];
  for (final g in groups) {
    final items = g.items.where(keep).toList(growable: false);
    if (items.isEmpty) continue;
    var putIn = 0;
    var used = 0;
    for (final item in items) {
      if (item.amountPaise >= 0) {
        putIn += item.amountPaise;
      } else {
        used += -item.amountPaise;
      }
    }
    out.add(
      V3SavingHistoryMonthGroup(
        monthKey: g.monthKey,
        monthUpperName: g.monthUpperName,
        putInTotalPaise: putIn,
        usedTotalPaise: used,
        netTotalPaise: putIn - used,
        items: items,
      ),
    );
  }
  return out;
}

/// "4 put-ins" under the title (`692:33117`).
String formatSavingHistoryCount(int n) => n == 1 ? '1 put-in' : '$n put-ins';

/// Savings › All history (`692:33117`, change 53, prototype `savHistory`):
/// every put-in by month with the month's total, newest first; tap one to
/// change it. Reads the tab's view (V3.15e). From a goal or a holding it
/// shows that goal's or that kind's rows only.
class V3SavingsHistoryPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_savings_history_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_savings_history_back');
  static const ValueKey<String> countKey =
      ValueKey<String>('v3_savings_history_count');
  static const ValueKey<String> footKey =
      ValueKey<String>('v3_savings_history_foot');

  static const String footLine =
      'Every put-in since you started. Tap one to change it.';

  final String? goalId;
  final String? kindKey;
  final bool hasBottomNav;
  final ValueChanged<String>? onOpenSavingDetail;

  const V3SavingsHistoryPage({
    super.key,
    this.goalId,
    this.kindKey,
    this.hasBottomNav = true,
    this.onOpenSavingDetail,
  });

  static Future<void> push(
    BuildContext context, {
    String? goalId,
    String? kindKey,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3SavingsHistoryPage(goalId: goalId, kindKey: kindKey),
      ),
    );
  }

  @override
  ConsumerState<V3SavingsHistoryPage> createState() =>
      _V3SavingsHistoryPageState();
}

class _V3SavingsHistoryPageState extends ConsumerState<V3SavingsHistoryPage> {
  static const double _kBackHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;

  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    }
    if (nav.canPop()) nav.popUntil((route) => route.isFirst);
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

  void _openRow(BuildContext context, V3SavingHistoryItem item) {
    if (widget.onOpenSavingDetail != null) {
      widget.onOpenSavingDetail!(item.entry.id);
      return;
    }
    unawaited(openSavingDetail(context, item.entry.id));
  }

  Widget _buildPage(BuildContext hostContext) {
    var groups = ref.watch(v3ViewSavingHistoryGroupsProvider);
    final goalId = widget.goalId;
    final kindKey = widget.kindKey;
    // NO-FRAME: All history from a goal or a holding (V3.16e, reuses 692:33117).
    if (goalId != null) {
      groups = filterSavingHistoryGroups(
        groups,
        (item) => item.entry.goalRef == goalId,
      );
    } else if (kindKey != null) {
      groups = filterSavingHistoryGroups(
        groups,
        (item) => item.entry.kindKey == kindKey,
      );
    }
    final count = groups.fold<int>(0, (n, g) => n + g.items.length);

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final topPad = math.max(
      0.0,
      math.max(V3Space.headerTop, topInset + V3Space.md) - _kBackHitOverhang,
    );
    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    final bottomBar = widget.hasBottomNav && !insideShell
        ? Semantics(
            sortKey: const OrdinalSortKey(20.0),
            container: true,
            explicitChildNodes: true,
            child: Builder(
              builder: (navContext) => V3Nav(
                selected: V3NavPlace.money,
                onSelect: (place) => _handleNavSelect(navContext, place),
                onAdd: () => unawaited(
                  V3AddFlow.show(navContext, anchor: ref.homeNow()),
                ),
              ),
            ),
          )
        : null;

    return V3Scaffold.slivers(
      key: V3SavingsHistoryPage.pageKey,
      controller: _scrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: V3PageHeader(
          title: 'History',
          subtitle: formatSavingHistoryCount(count),
          subtitleKey: V3SavingsHistoryPage.countKey,
          onBack: () => Navigator.of(hostContext).maybePop(),
          backButtonKey: V3SavingsHistoryPage.backButtonKey,
        ),
      ),
      bodySlivers: [
        V3SavingsHistorySliver(
          groups: groups,
          referenceYear: ref.watch(homeClockNowProvider).year,
          pageStyle: true,
          onTapRow: (item) => _openRow(hostContext, item),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: V3Space.gridGap),
            child: Text(
              V3SavingsHistoryPage.footLine,
              key: V3SavingsHistoryPage.footKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(aboveNavBar: widget.hasBottomNav, child: child);
  }
}
