import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../brand/cove_logo.dart';
import '../launch/v3_launch_handoff.dart';
import '../more/profile/v3_activity_page.dart';
import '../more/profile/v3_activity_seen.dart';
import '../more/profile/v3_profile_page.dart';
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart' show V3DayOnePicture;
import '../widgets/v3_widgets.dart';
import 'home_headline.dart';
import 'home_widget_registry.dart';
import 'v3_home_actions.dart';
import 'v3_home_data.dart';
import 'v3_home_edit_sheets.dart';
import 'v3_home_grid.dart';
import 'v3_home_headline.dart';
import 'v3_home_layout_controller.dart';
import 'v3_home_state_card.dart';
import 'widgets/home_day_one_body.dart';

export 'home_widget_registry.dart';
export 'v3_home_data.dart';
export 'v3_home_edit_sheets.dart';
export 'v3_home_grid.dart';
export 'v3_home_layout_controller.dart';
export 'v3_home_photo_controller.dart';
export 'v3_home_savings_data.dart';
export 'v3_home_state_card.dart';
export 'v3_home_time.dart';
export 'widgets/big_days_widget.dart';
export 'widgets/bills_widget.dart';
export 'widgets/goal_widget.dart';
export 'widgets/habit_streak_sheet.dart';
export 'widgets/habit_widget.dart';
export 'widgets/home_day_one_body.dart';
export 'widgets/loan_free_widget.dart';
export 'widgets/missed_payment_card.dart';
export 'widgets/month_report_ready_card.dart';
export 'widgets/next_plan_widget.dart';
export 'widgets/payday_give_it_a_job_card.dart';
export 'widgets/photo_widget.dart';
export 'widgets/savings_widget.dart';
export 'widgets/spent_widget.dart';
export 'widgets/todo_widget.dart';

/// Cove v3 Home page (`486:11462` `Cove · Home` & `486:11595` `Cove · Home · Edit`).
///
/// Normal mode (`isEditing == false`):
/// 1. Household header (`V3AvatarStack` + live uppercase member names + settings gear)
/// 2. Two-line [V3HomeHeadline] (`V3Colors.ink` + `V3Colors.ghostLarge`)
/// 3. Two-column [V3HomeGrid] ordered by `LocalHomeLayouts` (defaulting to
///    `Spent, Bills, Next plan, Habit, To-do, Loan-free`, then remaining kinds)
/// 4. Centred `"Edit Home"` pill (`486:11529`)
/// 5. Centred foot line `"Two lives. One calm home."` (`486:11533`)
///
/// Edit mode (`isEditing == true`, `486:11595`):
/// 1. `"Edit Home"` header + `"Hold and drag to move. Tap − to take one off."` +
///    `"Done"` pill (`486:11600`)
/// 2. [V3HomeGrid] with `"−"` badges, drag-to-reorder + burnt drop indicator,
///    and WCAG 2.5.7 non-drag sheet + `Semantics` custom actions
/// 3. Dashed `"Add a widget"` tile (`486:11627`) opening [V3AddWidgetSheet]
class V3Home extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_home_page');
  static const ValueKey<String> headerAvatarsKey =
      ValueKey<String>('v3_home_header_avatars');
  static const ValueKey<String> headerNamesKey =
      ValueKey<String>('v3_home_header_names');
  static const ValueKey<String> settingsButtonKey =
      ValueKey<String>('v3_home_settings_button');
  static const ValueKey<String> bellButtonKey =
      ValueKey<String>('v3_home_bell_button');
  static const ValueKey<String> bellDotKey =
      ValueKey<String>('v3_home_bell_dot');
  static const ValueKey<String> editHomePillKey =
      ValueKey<String>('v3_home_edit_pill');
  static const ValueKey<String> editDoneButtonKey =
      ValueKey<String>('v3_home_edit_done_button');
  static const ValueKey<String> addWidgetTileKey =
      ValueKey<String>('v3_home_add_widget_tile');
  static const ValueKey<String> footLineKey =
      ValueKey<String>('v3_home_foot_line');

  /// Half of the vertical difference between the `48dp` accessible tap target
  /// and the `28dp` avatar row (`10dp`), keeping the visual row top at `64dp`
  /// and the headline gap at `16dp` (`486:11462`).
  static const double _kHeaderTapOverhang =
      (V3Size.minTapTarget - V3Size.avatar) / 2;

  final VoidCallback? onOpenSettings;
  final VoidCallback? onEditHome;
  final VoidCallback? onDayOneAddIncome;
  final VoidCallback? onDayOneAddPlan;
  final VoidCallback? onDayOneSetBudget;
  final ScrollController? scrollController;
  final List<HomeWidgetKind>? widgetOrder;
  final bool? isEditingOverride;

  const V3Home({
    super.key,
    this.onOpenSettings,
    this.onEditHome,
    this.onDayOneAddIncome,
    this.onDayOneAddPlan,
    this.onDayOneSetBudget,
    this.scrollController,
    this.widgetOrder,
    this.isEditingOverride,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _V3HomeScopeHost(
      onOpenSettings: onOpenSettings,
      onEditHome: onEditHome,
      onDayOneAddIncome: onDayOneAddIncome,
      onDayOneAddPlan: onDayOneAddPlan,
      onDayOneSetBudget: onDayOneSetBudget,
      scrollController: scrollController,
      widgetOrder: widgetOrder,
      isEditingOverride: isEditingOverride,
    );
  }
}

/// Ensures [V3ToastHost] wraps the inner [V3Home] content so toasts shown by
/// Edit Home (`"<Name> taken off Home"` / `"<Name> added to Home"` with Undo)
/// always find [V3ToastHost.maybeOf] via the inner `BuildContext`.
class _V3HomeScopeHost extends ConsumerWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onEditHome;
  final VoidCallback? onDayOneAddIncome;
  final VoidCallback? onDayOneAddPlan;
  final VoidCallback? onDayOneSetBudget;
  final ScrollController? scrollController;
  final List<HomeWidgetKind>? widgetOrder;
  final bool? isEditingOverride;

  const _V3HomeScopeHost({
    this.onOpenSettings,
    this.onEditHome,
    this.onDayOneAddIncome,
    this.onDayOneAddPlan,
    this.onDayOneSetBudget,
    this.scrollController,
    this.widgetOrder,
    this.isEditingOverride,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insideV3Shell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final content = _V3HomeContent(
      onOpenSettings: onOpenSettings,
      onEditHome: onEditHome,
      onDayOneAddIncome: onDayOneAddIncome,
      onDayOneAddPlan: onDayOneAddPlan,
      onDayOneSetBudget: onDayOneSetBudget,
      scrollController: scrollController,
      widgetOrder: widgetOrder,
      isEditingOverride: isEditingOverride,
    );

    if (V3ToastHost.maybeOf(context) != null) {
      return content;
    }

    return V3ToastHost(
      aboveNavBar: insideV3Shell,
      child: content,
    );
  }
}

class _V3HomeContent extends ConsumerWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onEditHome;
  final VoidCallback? onDayOneAddIncome;
  final VoidCallback? onDayOneAddPlan;
  final VoidCallback? onDayOneSetBudget;
  final ScrollController? scrollController;
  final List<HomeWidgetKind>? widgetOrder;
  final bool? isEditingOverride;

  const _V3HomeContent({
    this.onOpenSettings,
    this.onEditHome,
    this.onDayOneAddIncome,
    this.onDayOneAddPlan,
    this.onDayOneSetBudget,
    this.scrollController,
    this.widgetOrder,
    this.isEditingOverride,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providerEditing = ref.watch(v3HomeEditingProvider);
    final isEditing = isEditingOverride ?? providerEditing;

    void handleOpenSettings() {
      if (onOpenSettings != null) {
        onOpenSettings!();
        return;
      }
      unawaited(V3ProfilePage.push(context));
    }

    void enterEditMode() {
      ref.read(v3HomeEditingProvider.notifier).enter();
      onEditHome?.call();
    }

    void exitEditMode() {
      HapticFeedback.selectionClick();
      ref.read(v3HomeEditingProvider.notifier).exit();
    }

    Future<void> handleRemoveWidget(HomeWidgetKind kind) async {
      final spec = HomeWidgetRegistry.specFor(kind);
      final previous = await ref
          .read(v3HomeLayoutProvider.notifier)
          .removeWidget(kind);
      if (!context.mounted) return;
      showV3OrLegacyUndoToast(
        context,
        message: '${spec.displayName} taken off Home',
        onUndo: () async {
          await ref
              .read(v3HomeLayoutProvider.notifier)
              .restoreSnapshot(previous);
        },
      );
    }

    Future<void> handleAddWidget(HomeWidgetKind kind) async {
      final spec = HomeWidgetRegistry.specFor(kind);
      final previous = await ref
          .read(v3HomeLayoutProvider.notifier)
          .addWidgetAtEnd(kind);
      if (!context.mounted) return;
      showV3OrLegacyUndoToast(
        context,
        message: '${spec.displayName} added to Home',
        onUndo: () async {
          await ref
              .read(v3HomeLayoutProvider.notifier)
              .restoreSnapshot(previous);
        },
      );
    }

    void handleOpenAddWidgetSheet() {
      HapticFeedback.selectionClick();
      final homeData =
          ref.read(v3HomeDataProvider).copyWith(isEditing: isEditing);
      final currentLayout = ref.read(v3HomeLayoutProvider);
      final addable = currentLayout.addableKindsFor(homeData);
      V3AddWidgetSheet.show(
        context,
        data: homeData,
        addableKinds: addable,
        onAddWidget: (kind) {
          unawaited(handleAddWidget(kind));
        },
      );
    }

    void handleTapEditSlot(
      HomeWidgetKind kind,
      int visibleIndex,
      int visibleCount,
    ) {
      final spec = HomeWidgetRegistry.specFor(kind);
      V3EditWidgetActionsSheet.show(
        context,
        widgetTitle: spec.displayName,
        canMoveEarlier: visibleIndex > 0,
        canMoveLater: visibleIndex >= 0 && visibleIndex < visibleCount - 1,
        onMoveEarlier: () {
          final snapshot = ref.read(v3HomeDataProvider).copyWith(isEditing: true);
          unawaited(
            ref
                .read(v3HomeLayoutProvider.notifier)
                .moveWidgetEarlier(kind, snapshot),
          );
        },
        onMoveLater: () {
          final snapshot = ref.read(v3HomeDataProvider).copyWith(isEditing: true);
          unawaited(
            ref
                .read(v3HomeLayoutProvider.notifier)
                .moveWidgetLater(kind, snapshot),
          );
        },
        onRemove: () {
          unawaited(handleRemoveWidget(kind));
        },
      );
    }

    if (isEditing) {
      return PopScope<void>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            ref.read(v3HomeEditingProvider.notifier).exit();
          }
        },
        child: V3Scaffold(
          key: V3Home.pageKey,
          controller: scrollController,
          // Home keeps its header scrolling (V3.21d).
          pinTopRow: false,
          topPadding: V3Scaffold.topPaddingFor(context),
          headerGap: V3Space.pageMargin,
          header: _EditHomeHeader(onDone: exitEditMode),
          body: _V3HomeEditBody(
            widgetOrder: widgetOrder,
            onReorderVisible: (fromIndex, toIndex) {
              final snapshot =
                  ref.read(v3HomeDataProvider).copyWith(isEditing: true);
              unawaited(
                ref.read(v3HomeLayoutProvider.notifier).reorderVisible(
                      data: snapshot,
                      fromVisibleIndex: fromIndex,
                      toVisibleIndex: toIndex,
                    ),
              );
            },
            onRemoveWidget: (kind) {
              unawaited(handleRemoveWidget(kind));
            },
            onMoveEarlier: (kind) {
              final snapshot =
                  ref.read(v3HomeDataProvider).copyWith(isEditing: true);
              unawaited(
                ref
                    .read(v3HomeLayoutProvider.notifier)
                    .moveWidgetEarlier(kind, snapshot),
              );
            },
            onMoveLater: (kind) {
              final snapshot =
                  ref.read(v3HomeDataProvider).copyWith(isEditing: true);
              unawaited(
                ref
                    .read(v3HomeLayoutProvider.notifier)
                    .moveWidgetLater(kind, snapshot),
              );
            },
            onTapEditSlot: handleTapEditSlot,
            onOpenAddWidgetSheet: handleOpenAddWidgetSheet,
          ),
        ),
      );
    }

    final dayOneState = ref.watch(v3HomeDayOneStateProvider);

    return V3Scaffold(
      key: V3Home.pageKey,
      controller: scrollController,
      // Home keeps its header scrolling (V3.21d).
      pinTopRow: false,
      topPadding: V3Scaffold.topPaddingFor(context) -
          V3Home._kHeaderTapOverhang,
      headerGap: (dayOneState.showDayOneBody
              ? V3Space.pickerSectionTop
              : V3Space.md) -
          V3Home._kHeaderTapOverhang,
      header: _V3HomeHeaderBar(onOpenSettings: handleOpenSettings),
      body: dayOneState.showDayOneBody
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const V3LaunchRise(child: V3DayOnePicture(V3Art.home)),
                const V3LaunchRise(child: _V3HomeHeadlineSlot()),
                V3LaunchRise(
                  child: V3HomeDayOneBody(
                    state: dayOneState,
                    onAddIncome: onDayOneAddIncome,
                    onAddFirstPlan: onDayOneAddPlan,
                    onSetBudget: onDayOneSetBudget,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // V3.12e: each block rises in after a cold open; the grid
                // wraps each widget itself.
                const V3LaunchRise(child: _V3HomeHeadlineSlot()),
                const SizedBox(height: V3Space.pageMargin),
                const V3LaunchRise(
                  child: V3HomeStateCardSlot(
                    semanticsSortKey: OrdinalSortKey(2.0),
                  ),
                ),
                V3HomeGrid(
                  order: widgetOrder,
                  onLongPressEnterEdit: enterEditMode,
                ),
                const SizedBox(height: V3Space.pageMargin),
                V3LaunchRise(
                  child: Center(
                    child: _EditHomePill(
                      key: V3Home.editHomePillKey,
                      semanticsSortKey: const OrdinalSortKey(10.0),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        enterEditMode();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.lg),
                const V3LaunchRise(
                  child: _V3HomeFootLine(
                    semanticsSortKey: OrdinalSortKey(11.0),
                  ),
                ),
              ],
            ),
    );
  }
}

class _V3HomeHeaderBar extends ConsumerWidget {
  final VoidCallback onOpenSettings;

  const _V3HomeHeaderBar({required this.onOpenSettings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              sortKey: const OrdinalSortKey(0.0),
              label: header.namesLabel,
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3LaunchHeaderFade(
                    delayMs: V3LaunchHomeMotion.avatarDelay,
                    child: V3AvatarStack(
                      key: V3Home.headerAvatarsKey,
                      size: V3AvatarSize.s28,
                      people: header.people,
                    ),
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Flexible(
                    // Saba ∞ Ancy (07): the loop replaces the "&"; one
                    // member alone shows the name with no loop.
                    // V3.12e: the launch's loop lands on this one.
                    child: V3LaunchPairNames(
                      builder: (loopBoxKey) => CovePairNames(
                        key: V3Home.headerNamesKey,
                        loopBoxKey: loopBoxKey,
                        names: [
                          for (final p in header.people) p.name.toUpperCase(),
                        ],
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: V3Space.sm),
          // V3.21p: the bell fades in with the gear.
          V3LaunchHeaderFade(
            delayMs: V3LaunchHomeMotion.trailingDelay,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _V3HomeBellButton(
                  key: V3Home.bellButtonKey,
                  semanticsSortKey: const OrdinalSortKey(0.05),
                  onTap: () => unawaited(V3ActivityPage.push(context)),
                ),
                _V3HomeSettingsButton(
                  key: V3Home.settingsButtonKey,
                  semanticsSortKey: const OrdinalSortKey(0.1),
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _V3HomeHeadlineSlot extends ConsumerWidget {
  const _V3HomeHeadlineSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final headline = ref.watch(
      MediaQuery.alwaysUse24HourFormatOf(context)
          ? homeHeadline24HourProvider
          : homeHeadlineProvider,
    );
    return V3HomeHeadline(
      headline: headline,
      semanticsSortKey: const OrdinalSortKey(1.0),
    );
  }
}

class _V3HomeFootLine extends ConsumerWidget {
  final OrdinalSortKey? semanticsSortKey;

  const _V3HomeFootLine({this.semanticsSortKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDayOne = ref.watch(v3HomeIsDayOneProvider);
    final copy = isDayOne
        ? 'Add a few things and Home fills in.'
        : 'Two lives. One calm home.';
    return Semantics(
      sortKey: semanticsSortKey,
      child: Text(
        copy,
        key: V3Home.footLineKey,
        textAlign: TextAlign.center,
        style: V3Text.rowTitle.copyWith(color: V3Colors.graphite),
      ),
    );
  }
}

class _V3HomeEditBody extends ConsumerWidget {
  final List<HomeWidgetKind>? widgetOrder;
  final V3HomeReorderCallback onReorderVisible;
  final ValueChanged<HomeWidgetKind> onRemoveWidget;
  final ValueChanged<HomeWidgetKind> onMoveEarlier;
  final ValueChanged<HomeWidgetKind> onMoveLater;
  final V3HomeEditSlotTapCallback onTapEditSlot;
  final VoidCallback onOpenAddWidgetSheet;

  const _V3HomeEditBody({
    required this.widgetOrder,
    required this.onReorderVisible,
    required this.onRemoveWidget,
    required this.onMoveEarlier,
    required this.onMoveLater,
    required this.onTapEditSlot,
    required this.onOpenAddWidgetSheet,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final baseOrder =
        widgetOrder ?? ref.watch(v3HomeOrderedKindsProvider).kinds;
    final hasVisibleWidgets = baseOrder.any(
      (kind) => ref.watch(v3HomeWidgetAvailableProvider(kind)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasVisibleWidgets) ...[
          V3HomeGrid(
            order: widgetOrder,
            isEditing: true,
            onReorderVisible: onReorderVisible,
            onRemoveWidget: onRemoveWidget,
            onMoveEarlier: onMoveEarlier,
            onMoveLater: onMoveLater,
            onTapEditSlot: onTapEditSlot,
          ),
          const SizedBox(height: V3Space.gridGap),
        ],
        _DashedAddWidgetTile(
          key: V3Home.addWidgetTileKey,
          onTap: onOpenAddWidgetSheet,
        ),
      ],
    );
  }
}

/// Edit Home top header (`486:11596`):
/// - Left: `"Edit Home"` (`32dp` Bold `ink`) + `"Hold and drag to move. Tap − to take one off."` (`15dp` Medium `graphite`)
/// - Trailing: `"Done"` black squircle pill (`38dp` visual height inside `48×48dp` target)
/// - Reflows vertically under `>= 1.5x` accessibility text scaling so narrow
///   `320dp` cover screens never clip or overflow.
class _EditHomeHeader extends StatelessWidget {
  final VoidCallback onDone;

  const _EditHomeHeader({required this.onDone});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackVertically = textScale >= 1.5;

    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Edit Home',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'Hold and drag to move. Tap − to take one off.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );

    final donePill = _EditDonePill(
      key: V3Home.editDoneButtonKey,
      onTap: onDone,
    );

    if (stackVertically) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          titleColumn,
          const SizedBox(height: V3Space.sm),
          donePill,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleColumn),
        const SizedBox(width: V3Space.gridGap),
        donePill,
      ],
    );
  }
}

class _EditDonePill extends StatelessWidget {
  final VoidCallback onTap;

  const _EditDonePill({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Done',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Material(
              color: V3Colors.ink,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: shape,
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.monthPillHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.toastHorizontal,
                      vertical: V3Space.sm,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: Text(
                        'Done',
                        style: V3Text.pill.copyWith(color: V3Colors.paper),
                      ),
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

/// Full-width dashed `"Add a widget"` tile at the bottom of Edit Home
/// (`486:11627`, `64dp` tall, `r19` squircle with `1.5dp` dashed `midMark`
/// border clearing `>= 3:1` on `bg` and transparent fill).
class _DashedAddWidgetTile extends StatelessWidget {
  final VoidCallback onTap;

  const _DashedAddWidgetTile({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Add a widget',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
        child: CustomPaint(
          foregroundPainter: const _DashedAddTileBorderPainter(),
          child: Material(
            color: Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: V3Space.md,
                  vertical: V3Space.cardPadding,
                ),
                child: Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xxs,
                    children: [
                      V3Icons.of(
                        V3IconKey.plus,
                        size: V3Space.toastHorizontal,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                      Text(
                        'Add a widget',
                        style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                      ),
                    ],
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

class _DashedAddTileBorderPainter extends CustomPainter {
  const _DashedAddTileBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.iconStroke;
    final inset = strokeW / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - strokeW),
      math.max(0.0, size.height - strokeW),
    );
    final outline = smoothCornerPath(
      rect,
      radius: V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );

    final paint = Paint()
      ..color = V3Colors.midMark
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashLength = V3Space.navPadding;
    const gapLength = V3Space.xs + V3Size.hairline;

    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedAddTileBorderPainter oldDelegate) =>
      false;
}

class _EditHomePill extends StatelessWidget {
  final VoidCallback onTap;
  final OrdinalSortKey? semanticsSortKey;

  const _EditHomePill({
    super.key,
    required this.onTap,
    this.semanticsSortKey,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      sortKey: semanticsSortKey,
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Edit Home',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Material(
              color: V3Colors.paper,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: shape,
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.monthPillHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.md,
                      vertical: V3Space.sm,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        V3Icons.of(
                          V3IconKey.edit,
                          size: V3Size.chevron,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: V3Space.navPadding),
                        Text(
                          'Edit Home',
                          style: V3Text.pill.copyWith(color: V3Colors.ink),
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

/// The bell (V3.21p; Ancy's 5 Dec Home): opens Activity. A 9dp burnt dot
/// sits on the bell's top right while the partner has done something since
/// Activity was last opened here (PROPOSED 3). The icon sits at the right of
/// its 48dp target, next to the gear's.
class _V3HomeBellButton extends ConsumerWidget {
  final VoidCallback onTap;
  final OrdinalSortKey? semanticsSortKey;

  const _V3HomeBellButton({
    super.key,
    required this.onTap,
    this.semanticsSortKey,
  });

  static const double _dot = 9;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasNew = ref.watch(v3ActivityHasNewProvider);
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      sortKey: semanticsSortKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Activity',
      value: hasNew ? 'new' : null,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  V3Icons.of(
                    V3IconKey.bell,
                    size: V3Size.navIcon,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                  if (hasNew)
                    Positioned(
                      top: -1,
                      right: 0,
                      child: Container(
                        key: V3Home.bellDotKey,
                        width: _dot,
                        height: _dot,
                        decoration: const BoxDecoration(
                          color: V3Colors.burnt,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3HomeSettingsButton extends StatelessWidget {
  final VoidCallback onTap;
  final OrdinalSortKey? semanticsSortKey;

  const _V3HomeSettingsButton({
    super.key,
    required this.onTap,
    this.semanticsSortKey,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      sortKey: semanticsSortKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Settings',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: V3Icons.of(
                V3IconKey.settings,
                size: V3Size.navIcon,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
