import 'package:flutter/material.dart';

import '../../features/calendar/calendar_screen.dart';
import '../../features/expenses/expenses_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../home/v3_home.dart';
import '../theme/v3_tokens.dart';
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
class V3Shell extends StatelessWidget {
  static const ValueKey<String> shellKey = ValueKey<String>('v3_shell');

  /// Matches `AppShell`'s legacy 540dp frame for v2 screens until their v3 phase.
  static const double _kLegacyV2ContainerMaxWidth = 540.0;

  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final VoidCallback onAdd;
  final DateTime? selectedCalendarDate;
  final ValueChanged<DateTime>? onSelectedCalendarDateChanged;
  final Widget? v2OverrideChild;
  final VoidCallback? onOpenHomeSettings;

  const V3Shell({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.selectedCalendarDate,
    this.onSelectedCalendarDateChanged,
    this.v2OverrideChild,
    this.onOpenHomeSettings,
  });

  Widget _buildActivePage() {
    if (v2OverrideChild != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _kLegacyV2ContainerMaxWidth,
          ),
          child: v2OverrideChild,
        ),
      );
    }

    switch (selected) {
      case V3NavPlace.home:
        return V3Home(onOpenSettings: onOpenHomeSettings);
      case V3NavPlace.money:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _kLegacyV2ContainerMaxWidth,
            ),
            child: ExpensesScreen(),
          ),
        );
      case V3NavPlace.time:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _kLegacyV2ContainerMaxWidth,
            ),
            child: CalendarScreen(
              initialSelectedDate: selectedCalendarDate,
              onSelectedDateChanged: onSelectedCalendarDateChanged,
            ),
          ),
        );
      case V3NavPlace.more:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _kLegacyV2ContainerMaxWidth,
            ),
            child: ProfileScreen(),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: shellKey,
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: _buildActivePage(),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: V3Nav(
              selected: selected,
              onSelect: onSelect,
              onAdd: onAdd,
            ),
          ),
        ],
      ),
    );
  }
}
