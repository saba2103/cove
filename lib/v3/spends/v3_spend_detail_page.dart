import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_providers.dart';

/// Minimal Spend detail page (`V3.2h` item 3 forward link to `V3.2i`; Figma
/// `486:14023` `Spends · spend (Toit)` and `03-prototype/src/spends.js`
/// `SCREENS.spend`):
/// - Pushed via [CupertinoPageRoute] ([V3SpendDetailPage.push]) so `<` back
///   button, Android/system Back, and horizontal edge swipe-back all work.
/// - Renders the header (`<` back, `32dp` Bold spend title) and hero `"SPENT"`
///   amount (`44dp` Regular `SpaceMonoCove` with `50%` `₹` via [CoveAmount]),
///   or `"Deleted"` / `"This spend is gone."` (`spends.js:176`) when the spend
///   no longer exists.
/// - `V3.2i` expands this shell with `Edit`, category over-budget context,
///   `Details` rows, and `Delete this spend`.
class V3SpendDetailPage extends ConsumerWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spend_detail_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_spend_detail_back');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_spend_detail_amount');

  final String expenseId;
  final LocalExpense? fallbackExpense;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3SpendDetailPage({
    super.key,
    required this.expenseId,
    this.fallbackExpense,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  /// Pushes [V3SpendDetailPage] with [CupertinoPageRoute] so left-edge swipe-back,
  /// system Back, and `<` back all work identically to [V3SpendCategoryDetailPage].
  static Future<void> push(
    BuildContext context, {
    required String expenseId,
    LocalExpense? fallbackExpense,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3SpendDetailPage(
          expenseId: expenseId,
          fallbackExpense: fallbackExpense,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    Navigator.of(context).maybePop();
    if (place == V3NavPlace.money) return;
    if (onSelectNavPlace != null) {
      onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'expenses');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Future<void> _handleNavAdd(BuildContext context, WidgetRef ref) async {
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    LocalExpense? resolved;
    for (final exp in allSpends) {
      if (exp.id == expenseId) {
        resolved = exp;
        break;
      }
    }
    resolved ??= allSpends.isEmpty ? fallbackExpense : null;

    final topInset = MediaQuery.paddingOf(context).top;
    final headerTopPad = math.max(
      V3Size.sheetTopClearance,
      topInset + V3Space.md,
    );

    final Widget scaffold;
    if (resolved == null) {
      scaffold = V3Scaffold(
        key: pageKey,
        hasBottomNav: hasBottomNav,
        topPadding: headerTopPad,
        headerGap: V3Space.xs,
        bottomBar: hasBottomNav
            ? Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext, ref),
                ),
              )
            : null,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3SpendDetailBackButton(
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                'Deleted',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
        body: Text(
          'This spend is gone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    } else {
      final spentSemantic =
          'Spent ₹${formatCoveAmount(resolved.amount)} on ${resolved.title}.';
      scaffold = V3Scaffold(
        key: pageKey,
        hasBottomNav: hasBottomNav,
        topPadding: headerTopPad,
        headerGap: V3Space.lg,
        bottomBar: hasBottomNav
            ? Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext, ref),
                ),
              )
            : null,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3SpendDetailBackButton(
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: V3InlineMonoText(
                text: resolved.title,
                proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                monoStyle: V3Text.monoWidget.copyWith(
                  fontWeight: FontWeight.w700,
                  color: V3Colors.ink,
                ),
              ),
            ),
          ],
        ),
        body: Semantics(
          container: true,
          label: spentSemantic,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SPENT',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.xs),
              V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: heroAmountKey,
                  amount: resolved.amount,
                  compact: false,
                  style: V3Text.monoBig.copyWith(fontWeight: FontWeight.w400),
                  color: V3Colors.ink,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (V3ToastHost.maybeOf(context) != null) {
      return scaffold;
    }
    return V3ToastHost(
      aboveNavBar: hasBottomNav,
      child: scaffold,
    );
  }
}

class _V3SpendDetailBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3SpendDetailBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        offset: const Offset(-V3Space.sm, 0),
        child: Semantics(
          button: true,
          enabled: true,
          onTap: onTap,
          label: 'Back',
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: V3SpendDetailPage.backButtonKey,
              customBorder: shape,
              onTap: onTap,
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: V3Space.sm),
                    child: V3Icons.of(
                      V3IconKey.chevronLeft,
                      size: V3Size.avatarTiny,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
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
