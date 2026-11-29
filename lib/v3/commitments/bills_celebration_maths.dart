import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../bills/bill_sheet_helpers.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import 'bills_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';

/// Everything the `"All bills paid"` whole-page celebration shows
/// (`V3.4k` item 1; Figma `486:16830` `Cove · Bills · All bills paid`,
/// `wave3.js:25-28`).
///
/// - `"ALL PAID · OCTOBER"`
/// - `"Every bill is paid"`
/// - `"22 bills, ₹1,45,907. Nothing more to pay till Mon 2 Nov."`
/// - White `"Next up"` card: `"Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on
///   the 31st."` with a burnt `"See November’s bills"` button that leads to the
///   Bills page.
/// - `"Either of you can see it’s done."` when the home has a partner.
@immutable
class AllBillsPaidCelebrationData {
  /// Canonical `'YYYY-MM'` month that is now fully paid. Also the once-only
  /// key: the page is shown at most once per home and month.
  final String month;
  final String monthName;

  /// Bills and subscriptions that fall due in [month] (`22`).
  final int billCount;

  /// Total paid in [month] (`₹1,45,907`).
  final double totalPaid;

  /// Next bill after [month], when one is known.
  final AllBillsPaidNextUp? nextUp;

  final bool hasPartner;
  final String currencySymbol;

  const AllBillsPaidCelebrationData({
    required this.month,
    required this.monthName,
    required this.billCount,
    required this.totalPaid,
    this.nextUp,
    this.hasPartner = true,
    this.currencySymbol = '₹',
  });

  String get milestoneKey => month;

  /// `"ALL PAID · OCTOBER"`.
  String get eyebrow => 'ALL PAID · ${monthName.toUpperCase()}';

  /// `"Every bill is paid"`.
  String get title => 'Every bill is paid';

  /// `"22 bills, ₹1,45,907. Nothing more to pay till Mon 2 Nov."`
  String get proofLine {
    final amt = formatCoveCurrency(totalPaid, currencySymbol, compact: false);
    final noun = billCount == 1 ? 'bill' : 'bills';
    final head = '$billCount $noun, $amt.';
    final next = nextUp;
    if (next == null) return head;
    return '$head Nothing more to pay till ${next.dateLabel}.';
  }

  /// `"Next up"` (card title); only when [nextUp] is known.
  String get cardTitle => 'Next up';

  /// `"Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on the 31st."`
  String? get cardBody {
    final next = nextUp;
    if (next == null) return null;
    final amt = formatCoveCurrency(
      next.amount,
      currencySymbol,
      compact: false,
    );
    final head = '${next.name}, $amt, on ${next.dateLabel}.';
    final reminderDay = next.reminderDay;
    if (reminderDay == null) return head;
    return '$head Cove reminds you on the ${formatBillOrdinal(reminderDay)}.';
  }

  /// `"See November’s bills"`.
  String? get buttonLabel {
    final next = nextUp;
    if (next == null) return null;
    return 'See ${next.monthName}’s bills';
  }

  /// `"Either of you can see it’s done."`
  String? get partnerFootnote =>
      hasPartner ? 'Either of you can see it’s done.' : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AllBillsPaidCelebrationData &&
          month == other.month &&
          billCount == other.billCount &&
          totalPaid == other.totalPaid &&
          nextUp == other.nextUp &&
          hasPartner == other.hasPartner &&
          currencySymbol == other.currencySymbol;

  @override
  int get hashCode => Object.hash(
        month,
        billCount,
        totalPaid,
        nextUp,
        hasPartner,
        currencySymbol,
      );
}

/// The first bill due after the finished month (`Rent, ₹85,000, Mon 2 Nov`).
@immutable
class AllBillsPaidNextUp {
  final String name;
  final double amount;
  final DateTime dueDate;

  /// Day of the month Cove reminds the payer (`31`), or `null` when no reminder
  /// is planned (auto bills, a bill the other person pays, "On the day").
  final int? reminderDay;

  const AllBillsPaidNextUp({
    required this.name,
    required this.amount,
    required this.dueDate,
    this.reminderDay,
  });

  /// `"Mon 2 Nov"`.
  String get dateLabel =>
      '${shortCommitmentWeekday(dueDate)} ${dueDate.day} '
      '${shortSpendMonthName(dueDate.month)}';

  /// `"November"`.
  String get monthName => fullSpendMonthName(dueDate.month);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AllBillsPaidNextUp &&
          name == other.name &&
          amount == other.amount &&
          dueDate == other.dueDate &&
          reminderDay == other.reminderDay;

  @override
  int get hashCode => Object.hash(name, amount, dueDate, reminderDay);
}

/// A bill or subscription cycle that was just marked paid (`dueOn` is the
/// canonical `'YYYY-MM-DD'` due date when known).
typedef BillPaidMark = ({String subscriptionId, String? dueOn});

/// Pure rule for the `"All bills paid"` celebration (`V3.4k` item 1).
///
/// Returns data only when [marks] include at least one bill or subscription
/// (never a loan EMI) whose due month is the current month **and** nothing is
/// left to pay in the current month for the household (the month's last bill
/// has just been marked paid). Returns `null` otherwise.
///
/// [remindersActive] is `false` when reminders are muted or turned off, so the
/// `"Cove reminds you on the 31st."` sentence is never a promise Cove will
/// not keep.
AllBillsPaidCelebrationData? computeAllBillsPaidCelebrationData({
  required Iterable<LocalSubscription> subscriptions,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<BillPaidMark> marks,
  required DateTime now,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
  bool remindersActive = true,
  bool hasPartner = true,
  String currencySymbol = '₹',
}) {
  final subList = subscriptions.toList(growable: false);
  final payList = payments.toList(growable: false);
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final month = formatCommitmentMonthKey(today);

  // 1. The marked cycle must be a bill or subscription due this month.
  final subById = <String, LocalSubscription>{
    for (final s in subList) s.id: s,
  };
  var markedABillThisMonth = false;
  for (final mark in marks) {
    final sub = subById[mark.subscriptionId];
    if (sub == null) continue;
    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind != CommitmentKind.bill && kind != CommitmentKind.subscription) {
      continue;
    }
    final dueOn = mark.dueOn;
    if (dueOn != null && dueOn.length >= 7 && dueOn.substring(0, 7) != month) {
      continue;
    }
    markedABillThisMonth = true;
    break;
  }
  if (!markedABillThisMonth) return null;

  // 2. Nothing left to pay this month.
  final overview = computeBillsOverview(
    subscriptions: subList,
    payments: payList,
    month: month,
    now: now,
    tab: BillsTabFilter.all,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );
  if (overview.scheduledCount <= 0 || overview.toGoCount != 0) return null;

  // 3. The first bill after this month, for the "Next up" card.
  AllBillsPaidNextUp? nextUp;
  final nextDue = overview.nextUpcomingDueDate;
  if (nextDue != null) {
    final nextMonth = formatCommitmentMonthKey(nextDue);
    final nextOverview = computeBillsOverview(
      subscriptions: subList,
      payments: payList,
      month: nextMonth,
      now: now,
      tab: BillsTabFilter.all,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    final sameDay = <BillMonthItem>[
      for (final g in nextOverview.stillToGoGroups) ...g.items,
      for (final g in nextOverview.paidGroups) ...g.items,
    ].where((i) => commitmentCalendarDaysBetween(i.dueDate, nextDue) == 0).toList()
      ..sort((a, b) {
        final amt = moneyAmountInPaise(b.amount)
            .compareTo(moneyAmountInPaise(a.amount));
        if (amt != 0) return amt;
        return a.subscription.id.compareTo(b.subscription.id);
      });
    final first = sameDay.firstOrNull;
    if (first != null) {
      int? reminderDay;
      final isByYou = first.markedHow == CommitmentMarkedHow.manual &&
          isCommitmentPayableByRole(
            subscription: first.subscription,
            viewerRole: viewerRole,
            homeCreatorId: homeCreatorId,
          );
      if (remindersActive && isByYou) {
        final daysBefore = (first.subscription.remindDaysBefore ?? 1).clamp(0, 7);
        if (daysBefore > 0) {
          final reminderDate = DateTime(
            nextDue.year,
            nextDue.month,
            nextDue.day - daysBefore,
          );
          reminderDay = reminderDate.day;
        }
      }
      nextUp = AllBillsPaidNextUp(
        name: first.subscription.name,
        amount: first.amount,
        dueDate: DateTime(nextDue.year, nextDue.month, nextDue.day),
        reminderDay: reminderDay,
      );
    }
  }

  return AllBillsPaidCelebrationData(
    month: month,
    monthName: overview.monthName,
    billCount: overview.scheduledCount,
    totalPaid: overview.paidSoFarThisMonth,
    nextUp: nextUp,
    hasPartner: hasPartner,
    currencySymbol: currencySymbol,
  );
}
