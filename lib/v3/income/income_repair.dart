import 'package:drift/drift.dart' show Value;

import '../../sync/db/app_database.dart';
import 'income_data.dart';

/// Counts from one run of [repairHiddenMonthlyIncomes] (`V3.11b`). Counts
/// only: no amounts, no names.
class IncomeRepairCounts {
  final int checked;
  final int hidden;
  final int repaired;
  final int noHistory;

  const IncomeRepairCounts({
    this.checked = 0,
    this.hidden = 0,
    this.repaired = 0,
    this.noHistory = 0,
  });

  /// The one quiet line for the local log.
  String get logLine => '[IncomeRepair] v3.11b checked=$checked '
      'hidden=$hidden repaired=$repaired no_history=$noHistory';
}

/// One-time repair (`V3.11b`, finding 19) for monthly incomes hidden by a
/// beta-2 edit: "Comes in on" moved to a day before the Starts from day, so
/// the first month's payday fell before `startsOn` and that month stopped
/// counting (a past month dropped from history, or this month dropped from
/// Income, Money, Home and Reports).
///
/// For each monthly income on this phone that is hidden that way, it finds in
/// [history] (income event payloads: this phone's outbox and the relay, which
/// is what the other phone received) the latest version, no newer than the
/// row on this phone, whose first month counted, and sends one
/// `income_updated` that puts back that version's day of month and start
/// date. Every other field stays as it is now. An amount row is added only
/// if the start month would still have none.
///
/// Stamped one second after the hidden version, so it replaces the hidden
/// copy on both phones but any genuinely later edit (from either phone) still
/// wins. Deletes nothing. Idempotent: a repaired income is no longer hidden.
Future<IncomeRepairCounts> repairHiddenMonthlyIncomes({
  required AppDatabase db,
  required String homeId,
  required Iterable<Map<String, dynamic>> history,
  required String actorId,
  required Future<void> Function(String eventType, Map<String, dynamic> payload)
      emit,
}) async {
  var checked = 0;
  var hidden = 0;
  var repaired = 0;
  var noHistory = 0;

  final incomes = await db.getIncomes(homeId);
  for (final income in incomes) {
    if (income.kind != IncomeKind.monthly.wireValue) continue;
    if (await db.getTombstone(incomeTombstoneId(income.id)) != null) continue;
    checked += 1;

    final startsOn = income.startsOn;
    if (startsOn == null || !isValidIncomeDateKey(startsOn)) continue;
    final startMonth = startsOn.substring(0, 7);
    if (isMonthlyIncomeActiveInMonth(income: income, month: startMonth)) {
      continue;
    }

    // The latest earlier version of this income whose first month counted.
    final currentSec = income.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
    ({int day, String startsOn, DateTime at})? good;
    for (final p in history) {
      if (p['id'] != income.id) continue;
      if (p.containsKey('kind') && p['kind'] != IncomeKind.monthly.wireValue) {
        continue;
      }
      final day = (p['day_of_month'] as num?)?.toInt();
      final vStarts = p['starts_on'];
      final at = DateTime.tryParse(p['updated_at']?.toString() ?? '')?.toUtc();
      if (day == null ||
          !isValidIncomeDayOfMonth(day) ||
          vStarts is! String ||
          !isValidIncomeDateKey(vStarts) ||
          at == null) {
        continue;
      }
      if (at.millisecondsSinceEpoch ~/ 1000 > currentSec) continue;
      final version = income.copyWith(dayOfMonth: Value(day), startsOn: Value(vStarts));
      if (!isMonthlyIncomeActiveInMonth(
        income: version,
        month: vStarts.substring(0, 7),
      )) {
        continue;
      }
      if (good == null || !at.isBefore(good.at)) {
        good = (day: day, startsOn: vStarts, at: at);
      }
    }
    if (good == null) {
      // Could be a salary set up to start after a payday on purpose; with no
      // earlier version to compare, it is left alone.
      noHistory += 1;
      continue;
    }
    hidden += 1;

    final stamp = DateTime.fromMillisecondsSinceEpoch(
      (currentSec + 1) * 1000,
      isUtc: true,
    );
    final repairedIncome = income.copyWith(
      dayOfMonth: Value(good.day),
      startsOn: Value(good.startsOn),
    );
    final amounts = await db.getIncomeAmounts(income.id);
    final upserted = <Map<String, dynamic>>[];
    if (resolveIncomeAmountForMonth(
              income: repairedIncome,
              month: good.startsOn.substring(0, 7),
              amounts: amounts,
            ) ==
            null &&
        amounts.isNotEmpty) {
      // The last good amount: the earliest row, the one the salary began with.
      upserted.add(<String, dynamic>{
        'effective_from': good.startsOn,
        'amount': amounts.first.amount,
        'updated_at': stamp.toIso8601String(),
        'updated_by': actorId,
      });
    }

    await emit(IncomeEventTypes.updated, <String, dynamic>{
      'id': income.id,
      'home_id': income.homeId,
      'name': income.name,
      'kind': income.kind,
      'category': income.category,
      'source': income.source,
      'who_user_id': income.whoUserId,
      'day_of_month': good.day,
      'marked_how': income.markedHow,
      'starts_on': good.startsOn,
      'stopped_on': income.stoppedOn,
      'received_on': income.receivedOn,
      'visibility': income.visibility,
      'note': income.note,
      'account_ref': income.accountRef,
      'goal_ref': income.goalRef,
      'paid_for': income.paidFor,
      'paid_for_from': income.paidForFrom,
      'created_at': income.createdAt.toUtc().toIso8601String(),
      'created_by': income.createdBy,
      'updated_at': stamp.toIso8601String(),
      'updated_by': actorId,
      if (upserted.isNotEmpty) 'upserted_amounts': upserted,
    });
    repaired += 1;
  }

  return IncomeRepairCounts(
    checked: checked,
    hidden: hidden,
    repaired: repaired,
    noHistory: noHistory,
  );
}
