import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../savings/saving_maths.dart' show V3ComingUpSipItem;
import '../savings/v3_did_you_put_it_in_sheet.dart';
import '../savings/v3_savings_page_sections.dart' show V3MissedSavingCard;
import '../theme/v3_tokens.dart';
import '../time/asks/ask_providers.dart';
import '../time/asks/v3_ask_card.dart';
import '../time/asks/v3_clash_card.dart';
import '../time/sheets/v3_plan_sheet.dart';
import '../time/time_occurrences.dart' show civilDate;
import 'home_headline.dart' show homeClockNowProvider;
import '../widgets/v3_toast.dart';
import 'v3_home_savings_data.dart';
import 'v3_home_data.dart';
import 'v3_home_layout_controller.dart';
import 'widgets/missed_payment_card.dart';
import 'widgets/month_report_ready_card.dart';
import 'widgets/payday_give_it_a_job_card.dart';

/// Top state-card slots pinned above `V3HomeGrid` (`486:11689`, `486:11744`,
/// `486:11813`).
enum V3HomeStateCardKind {
  /// Slipped commitment/EMI (`486:11689`, active whenever `V3.1b` rule 1 applies).
  missedPayment,

  /// A by-you SIP whose due day passed with no put in, skip or tick
  /// (`V3.6f`, shown on Home from `V3.6i`).
  missedSaving,

  /// Unseen completed monthly report (`"<Month> report is ready"`, `486:11757`).
  monthReportReady,

  /// Payday unplanned regular pay (`"₹X has no plan yet"`, `486:11826`).
  paydayGiveItAJob,

  /// An ask waiting for you (`V3.7h` "ANCY ASKED YOU" card, on Home from
  /// `V3.7m`).
  timeAsk,

  /// Today's first clash (`V3.7h` clash card, on Home from `V3.7m`).
  timeClash,
}

/// Renders at most one pinned state card above `V3HomeGrid` in strict priority
/// order (`04-states-and-reminders.md` & `V3.3h` Part 2):
/// 1. [V3HomeStateCardKind.missedPayment]
/// 2. [V3HomeStateCardKind.missedSaving] (`V3.6i`; "Put it in" opens the Did
///    you put it in sheet, "Skip this month" skips through `V3.6f`)
/// 3. [V3HomeStateCardKind.monthReportReady]
/// 4. [V3HomeStateCardKind.paydayGiveItAJob]
/// 5. [V3HomeStateCardKind.timeAsk], else [V3HomeStateCardKind.timeClash]
///    (`V3.7m`; live Home only, the snapshot [data] carries no Time cards)
class V3HomeStateCardSlot extends ConsumerWidget {
  static const ValueKey<String> missedPaymentSlotKey =
      ValueKey<String>('v3_home_slot_missed_payment');
  static const ValueKey<String> missedSavingSlotKey =
      ValueKey<String>('v3_home_slot_missed_saving');
  static const ValueKey<String> monthReportReadySlotKey =
      ValueKey<String>('v3_home_slot_month_report_ready');
  static const ValueKey<String> paydayGiveItAJobSlotKey =
      ValueKey<String>('v3_home_slot_payday_give_it_a_job');
  static const ValueKey<String> timeAskSlotKey =
      ValueKey<String>('v3_home_slot_time_ask');
  static const ValueKey<String> timeClashSlotKey =
      ValueKey<String>('v3_home_slot_time_clash');

  /// Phase-3 feature gates (`true` in `V3.3h` now that Income, monthly reports,
  /// and `V3GiveItAJobSheet` have shipped).
  static const bool isMonthReportReadyEnabled = true;
  static const bool isPaydayGiveItAJobEnabled = true;

  /// Optional snapshot override; when `null` (live [V3Home]), watches the
  /// fine-grained Home state-card providers directly so changes to other
  /// widgets never rebuild this slot.
  final V3HomeData? data;
  final VoidCallback? onMarkPaid;
  final VoidCallback? onRemindTonight;
  final ValueChanged<V3ComingUpSipItem>? onPutSavingIn;
  final ValueChanged<V3ComingUpSipItem>? onSkipSaving;
  final VoidCallback? onOpenReport;
  final VoidCallback? onReportLater;
  final VoidCallback? onGiveItAJob;
  final VoidCallback? onPaydayLater;
  final OrdinalSortKey? semanticsSortKey;

  const V3HomeStateCardSlot({
    super.key,
    this.data,
    this.onMarkPaid,
    this.onRemindTonight,
    this.onPutSavingIn,
    this.onSkipSaving,
    this.onOpenReport,
    this.onReportLater,
    this.onGiveItAJob,
    this.onPaydayLater,
    this.semanticsSortKey,
  });

  /// Resolves the single highest-priority Home state card active for [data],
  /// or `null` when no state card should appear above the grid.
  static V3HomeStateCardKind? resolveActiveKind(V3HomeData data) =>
      _resolveKind(
        isEditing: data.isEditing,
        isDayOne: data.isDayOne,
        missedPayment: data.missedPayment,
        missedSaving: data.missedSaving,
        monthReportReady: data.monthReportReady,
        paydayGiveItAJob: data.paydayGiveItAJob,
      );

  static V3HomeStateCardKind? _resolveKind({
    required bool isEditing,
    required bool isDayOne,
    required V3MissedPaymentCardData? missedPayment,
    required V3ComingUpSipItem? missedSaving,
    required V3MonthReportReadyCardData? monthReportReady,
    required V3PaydayGiveItAJobCardData? paydayGiveItAJob,
  }) {
    if (isEditing || isDayOne) return null;
    if (missedPayment != null) {
      return V3HomeStateCardKind.missedPayment;
    }
    if (missedSaving != null) {
      return V3HomeStateCardKind.missedSaving;
    }
    if (isMonthReportReadyEnabled && monthReportReady != null) {
      return V3HomeStateCardKind.monthReportReady;
    }
    if (isPaydayGiveItAJobEnabled && paydayGiveItAJob != null) {
      return V3HomeStateCardKind.paydayGiveItAJob;
    }
    return null;
  }

  Widget _wrapSlot({
    required Key key,
    required Widget child,
  }) {
    Widget slot = Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: V3Space.md),
      child: RepaintBoundary(child: child),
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isEditing;
    final bool isDayOne;
    final V3MissedPaymentCardData? missedPayment;
    final V3ComingUpSipItem? missedSaving;
    final V3MonthReportReadyCardData? monthReportReady;
    final V3PaydayGiveItAJobCardData? paydayGiveItAJob;

    if (data != null) {
      isEditing = data!.isEditing;
      isDayOne = data!.isDayOne;
      missedPayment = data!.missedPayment;
      missedSaving = data!.missedSaving;
      monthReportReady = data!.monthReportReady;
      paydayGiveItAJob = data!.paydayGiveItAJob;
    } else {
      isEditing = ref.watch(v3HomeEditingProvider);
      isDayOne = isEditing ? false : ref.watch(v3HomeIsDayOneProvider);
      if (isEditing || isDayOne) {
        missedPayment = null;
        missedSaving = null;
        monthReportReady = null;
        paydayGiveItAJob = null;
      } else {
        missedPayment = ref.watch(v3HomeMissedPaymentProvider);
        missedSaving = missedPayment != null
            ? null
            : ref.watch(v3HomeMissedSavingProvider);
        final above = missedPayment != null || missedSaving != null;
        monthReportReady =
            above ? null : ref.watch(v3HomeMonthReportReadyProvider);
        paydayGiveItAJob = (above || monthReportReady != null)
            ? null
            : ref.watch(v3HomePaydayGiveItAJobProvider);
      }
    }

    var activeKind = _resolveKind(
      isEditing: isEditing,
      isDayOne: isDayOne,
      missedPayment: missedPayment,
      missedSaving: missedSaving,
      monthReportReady: monthReportReady,
      paydayGiveItAJob: paydayGiveItAJob,
    );
    // Time comes last (rule 5 order), on live Home only.
    final today = civilDate(ref.watch(homeClockNowProvider));
    if (activeKind == null && data == null && !isEditing && !isDayOne) {
      if (ref.watch(v3AskCardsProvider).isNotEmpty) {
        activeKind = V3HomeStateCardKind.timeAsk;
      } else if (ref.watch(v3ClashCardProvider(today)) != null) {
        activeKind = V3HomeStateCardKind.timeClash;
      }
    }
    switch (activeKind) {
      case V3HomeStateCardKind.missedPayment:
        return _wrapSlot(
          key: missedPaymentSlotKey,
          child: V3MissedPaymentCard(
            data: missedPayment!,
            onMarkPaid: onMarkPaid,
            onRemindTonight: onRemindTonight,
          ),
        );
      case V3HomeStateCardKind.missedSaving:
        final item = missedSaving!;
        return _wrapSlot(
          key: missedSavingSlotKey,
          child: V3MissedSavingCard(
            item: item,
            onPutItIn: () => onPutSavingIn != null
                ? onPutSavingIn!(item)
                : unawaited(
                    openDidYouPutItInSheet(
                      context,
                      item: item,
                      toastHost: V3ToastHost.maybeOf(context),
                    ),
                  ),
            onSkip: () => onSkipSaving != null
                ? onSkipSaving!(item)
                : unawaited(
                    skipSavingInstalment(
                      ref: ref,
                      context: context,
                      item: item,
                      toastHost: V3ToastHost.maybeOf(context),
                    ),
                  ),
          ),
        );
      case V3HomeStateCardKind.monthReportReady:
        return _wrapSlot(
          key: monthReportReadySlotKey,
          child: V3MonthReportReadyCard(
            data: monthReportReady!,
            onOpenReport: onOpenReport,
            onLater: onReportLater,
          ),
        );
      case V3HomeStateCardKind.paydayGiveItAJob:
        return _wrapSlot(
          key: paydayGiveItAJobSlotKey,
          child: V3PaydayGiveItAJobCard(
            data: paydayGiveItAJob!,
            onGiveItAJob: onGiveItAJob,
            onLater: onPaydayLater,
          ),
        );
      case V3HomeStateCardKind.timeAsk:
        return _wrapSlot(key: timeAskSlotKey, child: const V3AskSlot());
      case V3HomeStateCardKind.timeClash:
        return _wrapSlot(
          key: timeClashSlotKey,
          child: V3ClashSlot(
            day: today,
            onMoveOne: (planId) =>
                unawaited(V3PlanSheet.show(context, planId: planId)),
          ),
        );
      case null:
        return const SizedBox.shrink();
    }
  }
}
