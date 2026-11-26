import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../features/calendar/calendar_screen.dart';
import '../../features/expenses/expenses_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../home/v3_home.dart';
import '../theme/v3_tokens.dart';
import '../widgets/v3_toast.dart';
import 'v3_nav.dart';

export 'v3_nav.dart';
export 'v3_shell_flag.dart';

/// Cove v3 shell (`V3.1a`) hosting [V3Nav] over the four destinations:
/// - [V3NavPlace.home] -> [V3Home]
/// - [V3NavPlace.money] -> [ExpensesScreen] (v2 in light mode until Phase 2/3)
/// - [V3NavPlace.time] -> [CalendarScreen] (v2 in light mode until Phase 6)
/// - [V3NavPlace.more] -> [ProfileScreen] (v2 in light mode until Phase 7)
///
/// When a notification tap or Android home-screen widget URI deep-links to a
/// v2 module that does not have its own top-level v3 tab yet (such as
/// Commitments, Lists, Habits, or Routines), [v2OverrideChild] renders that
/// screen inside the root route so detail bottom sheets stay anchored cleanly.
class V3Shell extends StatefulWidget {
  static const ValueKey<String> shellKey = ValueKey<String>('v3_shell');

  /// Matches `AppShell`'s legacy 540dp frame for v2 screens until their v3 phase.
  static const double _kLegacyV2ContainerMaxWidth = 540.0;

  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<BuildContext>? onAddWithContext;
  final DateTime? selectedCalendarDate;
  final ValueChanged<DateTime>? onSelectedCalendarDateChanged;
  final Widget? v2OverrideChild;
  final VoidCallback? onOpenHomeSettings;

  const V3Shell({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.onAddWithContext,
    this.selectedCalendarDate,
    this.onSelectedCalendarDateChanged,
    this.v2OverrideChild,
    this.onOpenHomeSettings,
  });

  @override
  State<V3Shell> createState() => _V3ShellState();
}

class _V3ShellState extends State<V3Shell> {
  final ScrollController _homeScrollController = ScrollController();

  @override
  void dispose() {
    _homeScrollController.dispose();
    super.dispose();
  }

  void _handleSelectPlace(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.home &&
        widget.selected == V3NavPlace.home &&
        widget.v2OverrideChild == null &&
        _homeScrollController.hasClients &&
        _homeScrollController.offset > 0.0) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _homeScrollController.jumpTo(0.0);
      } else {
        _homeScrollController.animateTo(
          0.0,
          duration: V3Motion.quick,
          curve: V3Motion.easing,
        );
      }
    }
    widget.onSelect(place);
  }

  Widget _buildActivePage() {
    if (widget.v2OverrideChild != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: V3Shell._kLegacyV2ContainerMaxWidth,
          ),
          child: widget.v2OverrideChild,
        ),
      );
    }

    switch (widget.selected) {
      case V3NavPlace.home:
        return V3Home(
          scrollController: _homeScrollController,
          onOpenSettings: widget.onOpenHomeSettings,
        );
      case V3NavPlace.money:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: V3Shell._kLegacyV2ContainerMaxWidth,
            ),
            child: ExpensesScreen(),
          ),
        );
      case V3NavPlace.time:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: V3Shell._kLegacyV2ContainerMaxWidth,
            ),
            child: CalendarScreen(
              initialSelectedDate: widget.selectedCalendarDate,
              onSelectedDateChanged: widget.onSelectedCalendarDateChanged,
            ),
          ),
        );
      case V3NavPlace.more:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: V3Shell._kLegacyV2ContainerMaxWidth,
            ),
            child: ProfileScreen(),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: V3Shell.shellKey,
      backgroundColor: V3Colors.bg,
      body: V3ToastHost(
        aboveNavBar: true,
        child: Builder(
          builder: (innerContext) => Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: _buildActivePage(),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Semantics(
                  sortKey: const OrdinalSortKey(20.0),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: V3Nav(
                      selected: widget.selected,
                      onSelect: (place) => _handleSelectPlace(context, place),
                      onAdd: () {
                        if (widget.onAddWithContext != null) {
                          widget.onAddWithContext!(innerContext);
                        } else {
                          widget.onAdd();
                        }
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
