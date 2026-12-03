import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/notifications/notification_controller.dart';
import '../../features/notifications/notification_copy.dart'
    show kAccountReminderHour;
import '../../features/profile/preferences_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../home/home_headline.dart';
import '../income/income_data.dart';
import '../money/money_providers.dart';

/// Keeps the payday `"Give it a job"` notification (`V3.3h` Part 4) in step
/// with the records (`V3.6i`): scheduled for 9 AM on the next payday only when
/// at least one savings goal exists and that month's regular pay has money
/// with no job yet; cancelled otherwise. Called on app resume. Safe no-op
/// without a live home, a payday or a notification service.
Future<void> syncPaydayGiveItAJobReminder(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return;
    final next = ref.read(v3PaydayProvider).nextDate;
    if (next == null) return;
    final monthKey = formatIncomeMonthKey(next);
    final service = ref.read(notificationServiceProvider);
    final hasGoals = ref.read(v3HasSavingsGoalsProvider);
    final plan = ref.read(v3PayPlanForMonthProvider(monthKey));
    if (!hasGoals || !plan.hasUnplannedPay) {
      await service.cancelPaydayGiveItAJobNotification(monthKey: monthKey);
      return;
    }
    final at = DateTime(next.year, next.month, next.day, kAccountReminderHour);
    if (!at.isAfter(ref.read(homeClockNowProvider))) return;
    await service.schedulePaydayGiveItAJobNotification(
      monthKey: monthKey,
      unplannedAmount: plan.noJobYet,
      hasGoals: hasGoals,
      scheduledAt: at,
      currencySymbol: ref.read(currencyPreferenceProvider).symbol,
      homeName: ref.read(activeHomeProvider).value?.name ?? 'Home',
      homeId: homeId,
    );
  } catch (_) {}
}
