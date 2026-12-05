import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/cove_undo_toast.dart';
import '../../features/app_shell.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/expenses/expenses_screen.dart';
import '../../features/home/home_controller.dart';
import '../../features/home/home_settings_screen.dart';
import '../../features/lists/list_controller.dart';
import '../../features/lists/lists_screen.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/notifications/notification_copy.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../joining/v3_invite_screen.dart';
import '../../sync/providers/active_home_provider.dart';
import '../bills/v3_bills_page.dart';
import '../commitments/v3_did_you_pay_sheet.dart';
import '../loans/v3_loans_page.dart';
import '../savings/v3_goal_page.dart';
import '../savings/v3_savings_page.dart';
import '../shell/v3_shell_flag.dart';
import '../spends/v3_spends_page.dart';
import '../time/calendar/v3_calendar_day_page.dart';
import '../time/habits/habit_writer.dart';
import '../time/habits/v3_habit_form.dart';
import '../time/habits/v3_habits_page.dart';
import '../time/routines/v3_routines_page.dart';
import '../more/v3_add_todo_sheet.dart';
import '../more/v3_todo_page.dart';
import '../widgets/v3_toast.dart';
import 'home_headline.dart';
import 'v3_home_data.dart';
import 'v3_home_photo_controller.dart';
import 'v3_home_photos_page.dart';

/// Shows an undo/info toast inside the nearest [V3ToastHost] (`3.2s` v3 dark
/// ink pill), falling back to [CoveUndoToast.show] or [ScaffoldMessenger] when
/// rendered standalone outside [V3ToastHost].
void showV3OrLegacyUndoToast(
  BuildContext context, {
  required String message,
  FutureOr<void> Function()? onUndo,
}) {
  final v3Host = V3ToastHost.maybeOf(context);
  if (v3Host != null) {
    v3Host.show(
      CoveToastEntry(
        message: message,
        undoLabel: 'Undo',
        onUndo: onUndo == null
            ? null
            : () {
                unawaited(Future<void>.sync(onUndo));
              },
      ),
    );
    return;
  }
  if (onUndo != null) {
    CoveUndoToast.show(
      context,
      message: message,
      actionLabel: 'Undo',
      onUndo: onUndo,
    );
    return;
  }
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Navigates to Spends ([V3SpendsPage] when [v3ShellProvider] is on, or legacy
/// [ExpensesScreen] when off) via [AppShell] when mounted, or pushes it.
void openV3Expenses(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'expenses')) return;
  final isV3 = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(v3ShellProvider);
  if (isV3) {
    unawaited(V3SpendsPage.push(context, hasBottomNav: false));
    return;
  }
  Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => const ExpensesScreen()));
}

/// Opens the v3 Bills page ([V3BillsPage]). Inside [AppShell] the shell does
/// it (v3 shell: pushes [V3BillsPage]); anywhere else it is pushed directly.
/// The v2 Subscriptions screen is reachable only from the v2 shell (flag off).
void openV3Bills(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'commitments')) return;
  unawaited(V3BillsPage.push(context, hasBottomNav: false));
}

bool _isV3(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(v3ShellProvider);

/// Opens the Time tab via [AppShell] when mounted; elsewhere pushes the v3
/// Day page (`V3.7m`), or the v2 [CalendarScreen] with the flag off.
void openV3Calendar(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'day')) return;
  if (_isV3(context)) {
    unawaited(V3CalendarDayPage.push(context));
    return;
  }
  Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => const CalendarScreen()));
}

/// Opens the v3 Day page on [day] (`V3.7m`: Home's plan rows).
void openV3Day(BuildContext context, DateTime day) {
  unawaited(V3CalendarDayPage.push(context, day: day));
}

/// Opens the v3 Routines page (`V3.7i`): the Time tab, then the page.
void openV3Routines(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'routines')) return;
  unawaited(V3RoutinesPage.push(context));
}

/// Opens To-do via [AppShell] when mounted; elsewhere pushes the v3 To-do
/// page (`V3.8c`), or the v2 [ListsScreen] with the flag off.
void openV3Lists(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'todo')) return;
  if (_isV3(context)) {
    unawaited(V3TodoPage.push(context));
    return;
  }
  Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => const ListsScreen()));
}

/// Opens the v3 Habits page (`V3.7k`): via [AppShell] when mounted (the
/// Time tab, then the page), else pushed directly.
void openV3Habits(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'habits')) return;
  unawaited(V3HabitsPage.push(context));
}

/// Opens the v3 Loans page ([V3LoansPage]). Inside [AppShell] the shell does
/// it (v3 shell: pushes [V3LoansPage]); anywhere else it is pushed directly.
/// The v2 EMI tracker is reachable only from the v2 shell (flag off).
void openV3Loans(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'loans')) return;
  unawaited(V3LoansPage.push(context, hasBottomNav: false));
}

/// Opens the v3 Savings page (`V3.6d`) from Home's Savings widget
/// (`V3.6i` item 4): switches to the Money tab and pushes it when the app
/// shell is mounted, else pushes it directly.
void openV3Savings(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'savings')) return;
  unawaited(V3SavingsPage.push(context, hasBottomNav: false));
}

/// Opens one goal's page (`V3.6e`) from Home's Goal widget (`V3.6i` item 4).
void openV3Goal(BuildContext context, String goalId) {
  unawaited(V3GoalPage.push(context, goalId: goalId, hasBottomNav: false));
}

/// Backwards-compatible alias for [openV3Loans].
void openV3EmiTracker(BuildContext context) {
  openV3Loans(context);
}

/// Opens the Add a to-do sheet (`V3.8d`), on [listId] or the list chosen last.
Future<void> openV3AddListItem(BuildContext context, {String? listId}) =>
    V3AddTodoSheet.show(context, listId: listId);

/// Opens Add habit (`V3.7l`, [V3HabitForm]).
Future<void> openV3AddHabit(BuildContext context, {DateTime? anchor}) =>
    V3HabitForm.show(context);

/// Opens the v3 `"Did you pay ₹X?"` sheet ([openDidYouPaySheet], `V3.4i` item 2)
/// for [subscription], writing the payment record via
/// `CommitmentsController.markCommitmentPaid` (`V3.4a`) and showing an Undo toast.
Future<void> markV3CommitmentPaidWithUndo(
  BuildContext context,
  WidgetRef ref,
  LocalSubscription subscription, {
  String? dueOn,
  int additionalCount = 0,
}) async {
  await openDidYouPaySheet(
    context,
    subscription: subscription,
    dueOn: dueOn,
    additionalMissedCount: additionalCount,
    toastHost: V3ToastHost.maybeOf(context),
  );
}

/// Schedules one calm [kMissedPaymentTonightReminderHour] (`21:00` / `9:00 PM`)
/// local notification today for [subscription] through [NotificationService]
/// and shows a `3.2s` toast (`"Cove reminds you at 9 PM"`).
Future<void> remindV3MissedPaymentTonight(
  BuildContext context,
  WidgetRef ref,
  LocalSubscription subscription, {
  int additionalCount = 0,
}) async {
  final now = ref.read(homeClockNowProvider);
  final homeId = ref.read(activeHomeIdProvider) ?? subscription.homeId;
  final currencySymbol = ref.read(currencyPreferenceProvider).symbol;
  await ref
      .read(notificationServiceProvider)
      .scheduleMissedPaymentTonightReminder(
        subscriptionId: subscription.id,
        name: subscription.name,
        amount: subscription.amount,
        homeId: homeId,
        currencySymbol: currencySymbol,
        additionalCount: additionalCount,
        now: now,
      );

  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: composeMissedPaymentTonightToastMessage(),
  );
}

/// Completes an open list item using the existing [ListController.toggleItem]
/// flow and shows a `3.2s` undo toast (`Ticked off <title>`).
Future<void> completeV3TodoItemWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required String itemId,
  required String itemTitle,
  required String listName,
}) async {
  final listController = ref.read(listControllerProvider);
  await listController.toggleItem(
    itemId: itemId,
    isCompleted: true,
    itemTitle: itemTitle,
    listName: listName,
  );

  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'Ticked off $itemTitle',
    onUndo: () async {
      await listController.toggleItem(
        itemId: itemId,
        isCompleted: false,
        itemTitle: itemTitle,
        listName: listName,
      );
    },
  );
}

/// Keeps [habit] for today, or undoes it, through the Habits page's writer
/// ([V3HabitWriter.keep], `V3.7m`: the same rows as the Habits page) and
/// shows an Undo toast when keeping.
Future<void> toggleV3HabitTodayWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required LocalHabit habit,
  required DateTime now,
  required bool nextChecked,
}) async {
  final writer = ref.read(v3HabitWriterProvider);
  await writer.keep(habit, now, kept: nextChecked);

  if (!context.mounted || !nextChecked) return;
  showV3OrLegacyUndoToast(
    context,
    message: '${habit.name} done',
    onUndo: () async {
      await writer.keep(habit, now, kept: false);
    },
  );
}

/// Picks and sets the shared Home photo (`V3.10d`), showing `'Photo added to Home'`.
Future<void> pickV3HomePhoto(BuildContext context, WidgetRef ref) async {
  final saved = await ref.read(v3HomePhotoProvider.notifier).pickAndSavePhoto();
  if (!saved || !context.mounted) return;
  showV3OrLegacyUndoToast(context, message: 'Photo added to Home');
}

/// Opens the Home photos gallery (`V3.11e`) from the photo tile.
void openV3HomePhotos(BuildContext context) {
  unawaited(V3HomePhotosPage.push(context));
}

/// Replaces the shared Home photo in Edit mode.
Future<void> replaceV3HomePhoto(BuildContext context, WidgetRef ref) async {
  final saved = await ref.read(v3HomePhotoProvider.notifier).replacePhoto();
  if (!saved || !context.mounted) return;
  showV3OrLegacyUndoToast(context, message: 'Photo added to Home');
}

/// Removes the shared Home photo (on both phones) in Edit mode with a `3.2s` Undo toast.
Future<void> removeV3HomePhotoWithUndo(
  BuildContext context,
  WidgetRef ref,
) async {
  final notifier = ref.read(v3HomePhotoProvider.notifier);
  final removed = await notifier.removePhoto();
  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'Photos taken off Home',
    onUndo: removed == null
        ? null
        : () async {
            await notifier.restoreRemovedPhoto(removed);
          },
  );
}

/// Dismisses Home's `"<Month> report is ready"` card (`"Later"`, `486:11757`)
/// for the active person and shows a `3.2 s` Undo toast (`home.js:151`).
Future<void> dismissV3HomeMonthReportCardWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required String month,
}) async {
  final notifier = ref.read(v3HomeReportCardDismissedMonthsProvider.notifier);
  await notifier.dismiss(month);
  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'The report stays on Spends',
    onUndo: () async {
      await notifier.undoDismiss(month);
    },
  );
}

/// Dismisses Home's payday `"Give it a job"` card (`"Later"`, `486:11826`) for
/// the active person and month and shows a `3.2 s` Undo toast (`home.js:144`).
Future<void> dismissV3HomePaydayCardWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required String month,
}) async {
  final notifier = ref.read(v3HomePaydayCardDismissedMonthsProvider.notifier);
  await notifier.dismiss(month);
  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'It stays on Income',
    onUndo: () async {
      await notifier.undoDismiss(month);
    },
  );
}

/// Opens the existing household pairing invite QR sheet (`PairingQrView`,
/// falling back to `HomeSettingsScreen` when no symmetric key is stored yet in
/// isolated test harnesses).
Future<void> openV3PairingInvite(BuildContext context, WidgetRef ref) async {
  final activeHomeId = ref.read(activeHomeIdProvider);
  if (activeHomeId != null && activeHomeId.isNotEmpty) {
    try {
      final homeController = ref.read(homeControllerProvider);
      final payload = await homeController.getPairingPayload(activeHomeId);
      if (payload != null && context.mounted) {
        // V3.8k: the v3 invite page (486:35379), same pairing behaviour.
        await V3InviteScreen.push(
          context,
          payload: payload,
          onOpenMoney: () => AppShell.maybeNavigateTo(context, 'money'),
        );
        homeController.pairingCodeRevision.value++;
        return;
      }
    } catch (_) {
      // Fall through to HomeSettingsScreen when running without HomeKeyStore.
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const HomeSettingsScreen()),
  );
}
