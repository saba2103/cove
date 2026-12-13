import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accounts/account_providers.dart';
import '../savings/saving_reminder_sync.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_today.dart' show homeTodayProvider;
import '../home/v3_home.dart';
import '../home/v3_home_payday_reminder.dart';
import '../money/v3_money_page.dart';
import '../documents/documents_providers.dart' show syncPaperRemindersFromWidget;
import '../../sync/providers/cove_sync_providers.dart' show appDatabaseProvider;
import '../more/mood/mood_providers.dart'
    show tidyMoodFiles, v3MoodFileVaultProvider;
import '../more/mood/mood_reminder.dart' show syncMoodReminderFromWidget;
import '../more/profile/birthday_reminder_sync.dart';
import '../more/v3_more_page.dart';
import '../reports/report_providers.dart';
import '../reports/v3_month_report_sheet.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_budget_held_celebration_page.dart';
import '../spends/v3_spends_page.dart';
import '../theme/v3_tokens.dart';
import '../time/habits/habit_reminders.dart';
import '../time/routines/routine_reminder_sync.dart';
import '../time/time_page_providers.dart' show v3PartnerBirthdayPlanProvider;
import '../time/v3_time_tab.dart';
import '../widgets/v3_toast.dart';
import 'v3_nav.dart';

export 'v3_nav.dart';
export 'v3_shell_flag.dart';

/// Cove v3 shell (`V3.1a`, `V3.2f`, `V3.3e`) hosting [V3Nav] over the four
/// destinations:
/// - [V3NavPlace.home] -> [V3Home]
/// - [V3NavPlace.money] -> [V3MoneyPage] (with [V3SpendsPage] & `V3IncomePage`
///   inside Money)
/// - [V3NavPlace.time] -> [V3TimeTab], the calendar's Day view (`V3.17a`)
/// - [V3NavPlace.more] -> [V3MorePage] (`V3.8b`)
///
/// When a notification tap or Android home-screen widget URI deep-links to a
/// v2 module that does not have its own top-level v3 tab yet (such as
/// Commitments, Lists, Habits, or Routines), [v2OverrideChild] renders that
/// screen inside the root route so detail bottom sheets stay anchored cleanly.
/// The app's one [V3NavHostController] (V3.10a): `CoveApp` gives it to the
/// Navigator as an observer and wraps the Navigator in a [V3NavHost].
final v3NavHostControllerProvider = Provider<V3NavHostController>((ref) {
  final controller = V3NavHostController();
  ref.onDispose(controller.dispose);
  return controller;
});

class V3Shell extends ConsumerStatefulWidget {
  static const ValueKey<String> shellKey = ValueKey<String>('v3_shell');

  /// Matches `AppShell`'s legacy 540dp frame for v2 screens until their v3 phase.
  static const double _kLegacyV2ContainerMaxWidth = 540.0;

  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<BuildContext>? onAddWithContext;
  final ValueChanged<DateTime>? onSelectedCalendarDateChanged;
  final Widget? v2OverrideChild;
  final VoidCallback? onOpenHomeSettings;
  final V3SpendsTab initialSpendsTab;
  final bool enableAutoReport;

  const V3Shell({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.onAddWithContext,
    this.onSelectedCalendarDateChanged,
    this.v2OverrideChild,
    this.onOpenHomeSettings,
    this.initialSpendsTab = V3SpendsTab.categories,
    this.enableAutoReport = true,
  });

  @override
  ConsumerState<V3Shell> createState() => _V3ShellState();
}

class _V3ShellState extends ConsumerState<V3Shell>
    with WidgetsBindingObserver {
  final ScrollController _homeScrollController = ScrollController();
  final ScrollController _moneyScrollController = ScrollController();
  final ScrollController _timeScrollController = ScrollController();
  final ScrollController _moreScrollController = ScrollController();
  BuildContext? _toastHostContext;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // V3.21i: the partner's birthday reminder, on open (after a reboot or
    // an update too) and whenever the birthday or the name changes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncPartnerBirthdayReminder(ref);
    });
    ref.listenManual(v3PartnerBirthdayPlanProvider, (prev, next) {
      if (prev?.title != next?.title || prev?.startTime != next?.startTime) {
        syncPartnerBirthdayReminder(ref);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _homeScrollController.dispose();
    _moneyScrollController.dispose();
    _timeScrollController.dispose();
    _moreScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Back from the background: move "today" on if the date changed.
      if (ref.exists(homeTodayProvider)) {
        ref.read(homeTodayProvider.notifier).refresh();
      }
      final targetCtx = _toastHostContext;
      if (targetCtx != null && targetCtx.mounted) {
        V3AutoPaymentOpenGate.maybePresentPostFrame(
          context: targetCtx,
          ref: ref,
        );
      }
      syncActiveHomeAccountReminders(ref);
      syncActiveHomeSavingReminders(ref);
      syncActiveHomeRoutineReminders(ref);
      syncActiveHomeHabitReminders(ref);
      syncPartnerBirthdayReminder(ref);
      syncMoodReminderFromWidget(ref);
      syncPaperRemindersFromWidget(ref);
      // Retries sealing any Mood file still plain; the page may be playing,
      // so its scratch folder is left alone here.
      tidyMoodFiles(
        ref.read(v3MoodFileVaultProvider),
        ref.read(appDatabaseProvider),
        clearScratch: false,
      );
      syncPaydayGiveItAJobReminder(ref);
    }
  }

  void _scrollToTopIfNeeded(BuildContext context, ScrollController controller) {
    if (!controller.hasClients || controller.offset <= 0.0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0.0);
    } else {
      controller.animateTo(
        0.0,
        duration: V3Motion.quick,
        curve: V3Motion.easing,
      );
    }
  }

  void _handleSelectPlace(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    }
    if (widget.v2OverrideChild == null) {
      if (place == V3NavPlace.home && widget.selected == V3NavPlace.home) {
        _scrollToTopIfNeeded(context, _homeScrollController);
      } else if (place == V3NavPlace.money &&
          widget.selected == V3NavPlace.money) {
        _scrollToTopIfNeeded(context, _moneyScrollController);
      } else if (place == V3NavPlace.time &&
          widget.selected == V3NavPlace.time) {
        _scrollToTopIfNeeded(context, _timeScrollController);
      } else if (place == V3NavPlace.more &&
          widget.selected == V3NavPlace.more) {
        _scrollToTopIfNeeded(context, _moreScrollController);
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
        return V3MoneyPage(
          scrollController: _moneyScrollController,
          onSelectNavPlace: (place) => _handleSelectPlace(context, place),
        );
      case V3NavPlace.time:
        return V3TimeTab(
          scrollController: _timeScrollController,
          onSelectedCalendarDateChanged: widget.onSelectedCalendarDateChanged,
        );
      case V3NavPlace.more:
        return V3MorePage(
          scrollController: _moreScrollController,
          onSelectNavPlace: (place) => _handleSelectPlace(context, place),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingCelebration = ref.watch(v3PendingBudgetHeldCelebrationProvider);
    final pendingReportMonth = widget.enableAutoReport
        ? ref.watch(v3ReportToOpenOnceProvider)
        : null;
    final hasPendingAutoPayments = ref.watch(v3HasPendingAutoPaymentsProvider);
    if (pendingCelebration != null) {
      V3BudgetHeldCelebrationGate.maybePresentPostFrame(
        context: context,
        ref: ref,
        hasBottomNav: true,
        onSelectNavPlace: (place) => _handleSelectPlace(context, place),
        onClosed: () {
          if (mounted && widget.enableAutoReport) {
            V3MonthReportAutoOpenGate.maybePresentPostFrame(
              context: context,
              ref: ref,
            );
          }
        },
      );
    } else if (pendingReportMonth != null) {
      V3MonthReportAutoOpenGate.maybePresentPostFrame(
        context: context,
        ref: ref,
      );
    }

    return Scaffold(
      key: V3Shell.shellKey,
      backgroundColor: V3Colors.bg,
      body: V3ToastHost(
        aboveNavBar: true,
        child: Builder(
          builder: (innerContext) {
            _toastHostContext = innerContext;
            if (hasPendingAutoPayments) {
              V3AutoPaymentOpenGate.maybePresentPostFrame(
                context: innerContext,
                ref: ref,
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: _buildActivePage(),
                  ),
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
            );
          },
        ),
      ),
    );
  }
}
