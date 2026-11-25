import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/profile/profile_screen.dart';
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';
import 'v3_home_grid.dart';
import 'v3_home_headline.dart';

export 'home_widget_registry.dart';
export 'v3_home_data.dart';
export 'v3_home_grid.dart';
export 'v3_home_photo_controller.dart';
export 'widgets/bills_widget.dart';
export 'widgets/habit_streak_sheet.dart';
export 'widgets/habit_widget.dart';
export 'widgets/loan_free_widget.dart';
export 'widgets/next_plan_widget.dart';
export 'widgets/photo_widget.dart';
export 'widgets/spent_widget.dart';
export 'widgets/todo_widget.dart';

/// Cove v3 Home page (`486:11462` `Cove · Home`).
///
/// Vertical composition:
/// 1. Household header (`V3AvatarStack` + live uppercase member names + settings gear)
/// 2. Two-line [V3HomeHeadline] (`V3Colors.ink` + `V3Colors.ghostLarge`)
/// 3. Two-column [V3HomeGrid] (`Spent`, `Bills`, `Next plan`, `Habit`, `Photo`,
///    `Loan-free`, `To-do` in `V3.1c`–`V3.1d`)
/// 4. Centred `"Edit Home"` pill (`486:11529`; edit mode arrives in `V3.1e`)
/// 5. Centred foot line `"Two lives. One calm home."` (`486:11533`)
class V3Home extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_home_page');
  static const ValueKey<String> headerAvatarsKey =
      ValueKey<String>('v3_home_header_avatars');
  static const ValueKey<String> settingsButtonKey =
      ValueKey<String>('v3_home_settings_button');
  static const ValueKey<String> editHomePillKey =
      ValueKey<String>('v3_home_edit_pill');
  static const ValueKey<String> footLineKey =
      ValueKey<String>('v3_home_foot_line');

  /// Half of the vertical difference between the `48dp` accessible tap target
  /// and the `28dp` avatar row (`10dp`), keeping the visual row top at `64dp`
  /// and the headline gap at `16dp` (`486:11462`).
  static const double _kHeaderTapOverhang =
      (V3Size.minTapTarget - V3Size.avatar) / 2;

  final VoidCallback? onOpenSettings;
  final VoidCallback? onEditHome;
  final ScrollController? scrollController;
  final List<HomeWidgetKind>? widgetOrder;

  const V3Home({
    super.key,
    this.onOpenSettings,
    this.onEditHome,
    this.scrollController,
    this.widgetOrder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeData = ref.watch(v3HomeDataProvider);
    final insideV3Shell = context.findAncestorWidgetOfExactType<V3Shell>() != null;

    void handleOpenSettings() {
      if (onOpenSettings != null) {
        onOpenSettings!();
        return;
      }
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const ProfileScreen(),
        ),
      );
    }

    final scaffold = V3Scaffold(
      key: pageKey,
      controller: scrollController,
      topPadding: V3Scaffold.topPaddingFor(context) - _kHeaderTapOverhang,
      headerGap: V3Space.md - _kHeaderTapOverhang,
      header: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3AvatarStack(
                    key: headerAvatarsKey,
                    size: V3AvatarSize.s28,
                    people: homeData.headerPeople,
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Flexible(
                    child: Text(
                      homeData.headerNamesLabel.toUpperCase(),
                      style: V3Text.widgetCaps.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: V3Space.sm),
            _V3HomeSettingsButton(
              key: settingsButtonKey,
              onTap: handleOpenSettings,
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3HomeHeadline(headline: homeData.headline),
          const SizedBox(height: V3Space.pageMargin),
          V3HomeGrid(
            data: homeData,
            order: widgetOrder,
          ),
          const SizedBox(height: V3Space.pageMargin),
          Center(
            child: _EditHomePill(
              key: editHomePillKey,
              onTap: onEditHome ?? () {},
            ),
          ),
          const SizedBox(height: V3Space.lg),
          Text(
            'Two lives. One calm home.',
            key: footLineKey,
            textAlign: TextAlign.center,
            style: V3Text.rowTitle.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );

    if (V3ToastHost.maybeOf(context) != null) {
      return scaffold;
    }

    return V3ToastHost(
      aboveNavBar: insideV3Shell,
      child: scaffold,
    );
  }
}

class _EditHomePill extends StatelessWidget {
  final VoidCallback onTap;

  const _EditHomePill({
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

class _V3HomeSettingsButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3HomeSettingsButton({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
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
