import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import 'saving_providers.dart';
import 'saving_put_in.dart';
import 'saving_reminders.dart';

/// Keeps this phone's Savings reminders in step with the records (`V3.6f`
/// item 4). Called on app resume, after a put in, skip or typed values, and
/// when a Reminders switch changes. Safe no-op without a live home or service.
Future<void> syncActiveHomeSavingReminders(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return;
    final rows = computeUpdateValuesRows(ref.read(v3PortfolioSummaryProvider));
    await ref.read(notificationServiceProvider).syncSavingReminders(
          sips: ref.read(v3SavingSipsProvider),
          payments: ref.read(v3FilteredCommitmentPaymentsProvider),
          entries: ref.read(v3FilteredSavingEntriesProvider),
          goals: ref.read(v3FilteredSavingGoalRowsProvider),
          goalMaths: ref.read(v3ActiveGoalsMathsProvider),
          hasTypedKindsWithMoney: rows.rows.isNotEmpty,
          viewerRole: ref.read(v3ViewerCommitmentRoleProvider),
          now: ref.read(homeClockNowProvider),
          homeId: homeId,
          homeName: ref.read(activeHomeProvider).value?.name ?? 'Home',
          currencySymbol: ref.read(currencyPreferenceProvider).symbol,
          preferencesOverride: ref.read(savingReminderPreferencesProvider),
        );
  } catch (_) {}
}
