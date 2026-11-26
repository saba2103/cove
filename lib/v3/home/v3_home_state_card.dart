import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/v3_tokens.dart';
import 'v3_home_data.dart';
import 'v3_home_layout_controller.dart';
import 'widgets/missed_payment_card.dart';

/// Top state-card slots pinned above `V3HomeGrid` (`486:11689`, `486:11744`,
/// `486:11813`).
enum V3HomeStateCardKind {
  /// Slipped commitment/EMI (`486:11689`, active whenever `V3.1b` rule 1 applies).
  missedPayment,

  /// Reserved for Phase 3 (`"<Month> report is ready"`, `486:11757`).
  monthReportReady,

  /// Reserved for Phase 3 (payday `"Give it a job"`, `486:11826`).
  paydayGiveItAJob,
}

/// Renders at most one pinned state card above `V3HomeGrid` (`04-states-and-reminders.md`).
///
/// - [V3HomeStateCardKind.missedPayment] is rendered whenever `V3.1b` rule 1
///   applies (`data.missedPayment != null` and `!data.isEditing`).
/// - [V3HomeStateCardKind.monthReportReady] and
///   [V3HomeStateCardKind.paydayGiveItAJob] have reserved slots here and
///   intentionally render nothing until Phase 3 ships Income and monthly reports.
class V3HomeStateCardSlot extends ConsumerWidget {
  static const ValueKey<String> missedPaymentSlotKey =
      ValueKey<String>('v3_home_slot_missed_payment');
  static const ValueKey<String> monthReportReadySlotKey =
      ValueKey<String>('v3_home_slot_month_report_ready');
  static const ValueKey<String> paydayGiveItAJobSlotKey =
      ValueKey<String>('v3_home_slot_payday_give_it_a_job');

  /// Phase-3 feature gates: kept `false` in Phase 1 so neither reserved card
  /// renders before Income and monthly reports exist.
  static const bool isMonthReportReadyEnabled = false;
  static const bool isPaydayGiveItAJobEnabled = false;

  /// Optional snapshot override; when `null` (live [V3Home]), watches
  /// [v3HomeMissedPaymentProvider] and [v3HomeEditingProvider] directly so
  /// changes to other widgets never rebuild this slot.
  final V3HomeData? data;
  final VoidCallback? onMarkPaid;
  final VoidCallback? onRemindTonight;
  final OrdinalSortKey? semanticsSortKey;

  const V3HomeStateCardSlot({
    super.key,
    this.data,
    this.onMarkPaid,
    this.onRemindTonight,
    this.semanticsSortKey,
  });

  /// Resolves the single highest-priority Home state card active for [data],
  /// or `null` when no state card should appear above the grid.
  static V3HomeStateCardKind? resolveActiveKind(V3HomeData data) =>
      _resolveKind(
        isEditing: data.isEditing,
        missedPayment: data.missedPayment,
      );

  static V3HomeStateCardKind? _resolveKind({
    required bool isEditing,
    required V3MissedPaymentCardData? missedPayment,
  }) {
    if (isEditing) return null;
    if (missedPayment != null) {
      return V3HomeStateCardKind.missedPayment;
    }
    if (isMonthReportReadyEnabled) {
      return V3HomeStateCardKind.monthReportReady;
    }
    if (isPaydayGiveItAJobEnabled) {
      return V3HomeStateCardKind.paydayGiveItAJob;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isEditing;
    final V3MissedPaymentCardData? missedPayment;
    if (data != null) {
      isEditing = data!.isEditing;
      missedPayment = data!.missedPayment;
    } else {
      isEditing = ref.watch(v3HomeEditingProvider);
      missedPayment = isEditing
          ? null
          : ref.watch(v3HomeMissedPaymentProvider);
    }

    final activeKind = _resolveKind(
      isEditing: isEditing,
      missedPayment: missedPayment,
    );
    switch (activeKind) {
      case V3HomeStateCardKind.missedPayment:
        Widget slot = Padding(
          key: missedPaymentSlotKey,
          padding: const EdgeInsets.only(bottom: V3Space.md),
          child: RepaintBoundary(
            child: V3MissedPaymentCard(
              data: missedPayment!,
              onMarkPaid: onMarkPaid,
              onRemindTonight: onRemindTonight,
            ),
          ),
        );
        if (semanticsSortKey != null) {
          slot = Semantics(
            sortKey: semanticsSortKey,
            container: true,
            explicitChildNodes: true,
            child: slot,
          );
        }
        return slot;
      case V3HomeStateCardKind.monthReportReady:
      case V3HomeStateCardKind.paydayGiveItAJob:
      case null:
        return const SizedBox.shrink();
    }
  }
}
