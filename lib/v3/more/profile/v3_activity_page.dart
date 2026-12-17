import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/cove_currency_formatter.dart';
import '../../../features/activity/activity_formatter.dart';
import '../../../features/activity/activity_models.dart';
import '../../../features/auth/auth_controller.dart';
import '../../../features/profile/partner_profile_controller.dart';
import '../../../features/profile/preferences_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_activity_seen.dart';
import 'v3_profile_pages.dart';

/// How long Activity looks back ("It keeps 90 days.").
const Duration kV3ActivityKeeps = Duration(days: 90);

/// The local-only row a pairing writes on the phone that let the new phone in
/// (`V3.20f`): "Ancy paired a new phone". Never sent to the relay.
const String kDevicePairedEventType = 'device_paired';

/// What changed and who changed it, newest first, for the last 90 days.
final v3ActivityItemsProvider =
    StreamProvider.autoDispose<List<FormattedActivityItem>>((ref) {
      final homeId = ref.watch(activeHomeIdProvider);
      if (homeId == null) return Stream.value(const []);
      final db = ref.watch(appDatabaseProvider);
      final user = ref.watch(authProvider).value;
      final partnerName = ref.watch(partnerProfileProvider).displayName;
      final currency = ref.watch(currencyPreferenceProvider);
      return db
          .watchActivityEvents(homeId, currentUserId: user?.id, limit: 500)
          .asyncMap((rows) async {
            final from = clock.now().subtract(kV3ActivityKeeps);
            final out = <FormattedActivityItem>[];
            for (final row in rows) {
              if (row.createdAt.isBefore(from)) continue;
              out.add(
                await ActivityFormatter.formatWithDb(
                  rawEvent: row,
                  currentUserId: user?.id,
                  partnerName: partnerName,
                  preferredCurrencySymbol: currency.symbol,
                  db: db,
                ),
              );
            }
            return out;
          });
    });

/// The two lines of one Activity row (Figma `692:47139`):
/// "Ancy added Toit" over "₹2,491 · Eating out · 2 min ago".
(String, String) v3ActivityLines(
  FormattedActivityItem item,
  DateTime now, {
  String? symbol,
}) {
  final p = item.rawPayload;
  final when = v3ActivityWhen(item.timestamp, now);
  final who = item.actorName;
  switch (item.eventType) {
    case 'expense_logged':
      final title = (p['title'] as String?)?.trim();
      final category = (p['category'] as String?)?.trim();
      final amount = (p['amount'] as num?)?.toDouble();
      final sym = ActivityFormatter.getCurrencySymbol(
        p['currency'] as String?,
        fallbackSymbol: symbol,
      );
      final what = (title != null && title.isNotEmpty)
          ? title
          : ((category != null && category.isNotEmpty) ? category : 'a spend');
      return (
        '$who added $what',
        [
          if (amount != null) formatCoveAmount(amount, symbol: sym),
          if (category != null && category.isNotEmpty && category != what)
            category,
          when,
        ].join(' · '),
      );
    case kDevicePairedEventType:
      return ('$who paired a new phone', when);
    case 'member_joined':
      // NO-FRAME (PROPOSED): the old line said "joined the Home".
      return ('$who joined Cove', when);
    default:
      return ('$who ${item.actionText}', when);
  }
}

/// "Just now", "2 min ago" within the hour today, else "9:12 AM".
String v3ActivityWhen(DateTime at, DateTime now) {
  final local = at.toLocal();
  final diff = now.difference(local);
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  if (sameDay && !diff.isNegative && diff.inMinutes < 60) {
    return diff.inMinutes < 1 ? 'Just now' : '${diff.inMinutes} min ago';
  }
  return DateFormat('h:mm a').format(local);
}

/// "Today", "Yesterday", else "Mon, 7 Dec" (PROPOSED).
String v3ActivityDay(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(DateTime(day.year, day.month, day.day)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat('EEE, d MMM').format(day);
}

/// Activity (Profile › More settings; Figma `692:47105`): what changed and
/// who changed it, by day, and the line that it stays between the two of you.
/// Opening it clears the Home bell's dot (V3.21p).
class V3ActivityPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_activity_page');
  static const ValueKey<String> footKey = ValueKey('v3_activity_foot');
  static const ValueKey<String> emptyKey = ValueKey('v3_activity_empty');
  static ValueKey<String> dayKey(String label) =>
      ValueKey('v3_activity_day_$label');

  static const String foot = 'Only the two of you see this. It keeps 90 days.';

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3ActivityPage({super.key, this.onSelectNavPlace});

  /// The same push More settings makes, with the back arrow (V3.21p: the bell).
  static Future<void> push(
    BuildContext context, {
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      builder: (_) => V3ActivityPage(onSelectNavPlace: onSelectNavPlace),
    ),
  );

  @override
  ConsumerState<V3ActivityPage> createState() => _V3ActivityPageState();
}

class _V3ActivityPageState extends ConsumerState<V3ActivityPage> {
  @override
  void initState() {
    super.initState();
    // After this frame: a provider must not change while the tree builds.
    final seen = ref.read(v3ActivitySeenProvider.notifier);
    unawaited(Future<void>(seen.markOpened));
  }

  @override
  Widget build(BuildContext context) {
    final onSelectNavPlace = widget.onSelectNavPlace;
    final items = ref.watch(v3ActivityItemsProvider).value ?? const [];
    final now = clock.now();
    final symbol = ref.watch(currencyPreferenceProvider).symbol;
    final days = <DateTime, List<FormattedActivityItem>>{};
    for (final i in items) {
      final t = i.timestamp.toLocal();
      days.putIfAbsent(DateTime(t.year, t.month, t.day), () => []).add(i);
    }
    final children = <Widget>[];
    if (days.isEmpty) {
      // NO-FRAME: no activity yet, in the old Activity page's words.
      children.add(
        Padding(
          key: V3ActivityPage.emptyKey,
          padding: const EdgeInsets.only(top: V3Space.sm),
          child: Text(
            'No activity yet',
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          ),
        ),
      );
    }
    var first = true;
    for (final e in days.entries) {
      final label = v3ActivityDay(e.key, now);
      if (!first) children.add(const SizedBox(height: V3Space.lg));
      first = false;
      children.add(
        V3Section(key: V3ActivityPage.dayKey(label), label: label, monoDigits: true),
      );
      for (var n = 0; n < e.value.length; n++) {
        final (title, line) = v3ActivityLines(e.value[n], now, symbol: symbol);
        children.add(
          V3Row(
            title: title,
            subLineWidget: v3SettingsLine(line),
            showSeparator: n < e.value.length - 1,
            semanticLabel: '$title. $line',
            excludeSemanticsWhenLabeled: true,
          ),
        );
      }
    }
    children
      ..add(v3SettingsFoot(V3ActivityPage.foot, key: V3ActivityPage.footKey))
      ..add(const SizedBox(height: V3Space.lg));
    return V3SettingsPageShell(
      pageKey: V3ActivityPage.pageKey,
      title: 'Activity',
      onSelectNavPlace: onSelectNavPlace,
      lazy: true,
      children: children,
    );
  }
}
