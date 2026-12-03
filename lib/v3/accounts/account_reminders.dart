import 'package:flutter/foundation.dart'
    show immutable, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/notifications/notification_copy.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_due_maths.dart';
import 'account_maths.dart';

/// Kind of scheduled account or credit-card reminder (`V3.5f` item 4).
enum AccountReminderKind {
  /// Day after a card's statement closing day (`statementDate + 1 day` at
  /// `09:00` local):
  /// `"HDFC Regalia's statement is in. Does Cove's ₹26,872 match?"`
  cardStatementIn('card_statement_in_reminder'),

  /// Day before a card's pay-by date (`payByDate - 1 day` at `09:00` local):
  /// `"HDFC Regalia's bill is due tomorrow · ₹26,872"`
  cardBillDue('card_bill_due_reminder'),

  /// Bank account's `topUpDay` (`1..31`, clamped in short months, at `09:00`
  /// local):
  /// `"Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459"`
  bankTopUp('bank_top_up_reminder');

  final String eventType;
  const AccountReminderKind(this.eventType);

  static AccountReminderKind? tryFromEventType(String? raw) {
    for (final k in AccountReminderKind.values) {
      if (k.eventType == raw) return k;
    }
    return null;
  }
}

/// Per-reminder on/off preferences surfaced under `RemindersScreen` (`V3.5f`
/// item 4: *"The existing Reminders settings turn each off; add rows there if
/// the settings screen lists reminders one by one."*).
@immutable
class AccountReminderPreferences {
  static const String cardStatementInPrefKey =
      'cove_v3_reminder_card_statement_in';
  static const String cardBillDuePrefKey = 'cove_v3_reminder_card_bill_due';
  static const String bankTopUpPrefKey = 'cove_v3_reminder_bank_top_up';

  final bool cardStatementInEnabled;
  final bool cardBillDueEnabled;
  final bool bankTopUpEnabled;

  const AccountReminderPreferences({
    this.cardStatementInEnabled = true,
    this.cardBillDueEnabled = true,
    this.bankTopUpEnabled = true,
  });

  bool isKindEnabled(AccountReminderKind kind) => switch (kind) {
        AccountReminderKind.cardStatementIn => cardStatementInEnabled,
        AccountReminderKind.cardBillDue => cardBillDueEnabled,
        AccountReminderKind.bankTopUp => bankTopUpEnabled,
      };

  /// Returns `true` unless [eventType] is one of the three account/card
  /// reminders and has been explicitly switched off.
  bool isEventTypeEnabled(String eventType) {
    final kind = AccountReminderKind.tryFromEventType(eventType);
    if (kind == null) return true;
    return isKindEnabled(kind);
  }

  AccountReminderPreferences copyWith({
    bool? cardStatementInEnabled,
    bool? cardBillDueEnabled,
    bool? bankTopUpEnabled,
  }) {
    return AccountReminderPreferences(
      cardStatementInEnabled:
          cardStatementInEnabled ?? this.cardStatementInEnabled,
      cardBillDueEnabled: cardBillDueEnabled ?? this.cardBillDueEnabled,
      bankTopUpEnabled: bankTopUpEnabled ?? this.bankTopUpEnabled,
    );
  }

  static Future<AccountReminderPreferences> load([
    SharedPreferences? prefs,
  ]) async {
    try {
      final resolved = prefs ?? await SharedPreferences.getInstance();
      return AccountReminderPreferences(
        cardStatementInEnabled:
            resolved.getBool(cardStatementInPrefKey) ?? true,
        cardBillDueEnabled: resolved.getBool(cardBillDuePrefKey) ?? true,
        bankTopUpEnabled: resolved.getBool(bankTopUpPrefKey) ?? true,
      );
    } catch (_) {
      return const AccountReminderPreferences();
    }
  }

  Future<void> save([SharedPreferences? prefs]) async {
    try {
      final resolved = prefs ?? await SharedPreferences.getInstance();
      await resolved.setBool(cardStatementInPrefKey, cardStatementInEnabled);
      await resolved.setBool(cardBillDuePrefKey, cardBillDueEnabled);
      await resolved.setBool(bankTopUpPrefKey, bankTopUpEnabled);
    } catch (_) {}
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountReminderPreferences &&
          cardStatementInEnabled == other.cardStatementInEnabled &&
          cardBillDueEnabled == other.cardBillDueEnabled &&
          bankTopUpEnabled == other.bankTopUpEnabled;

  @override
  int get hashCode => Object.hash(
        cardStatementInEnabled,
        cardBillDueEnabled,
        bankTopUpEnabled,
      );
}

class AccountReminderPreferencesNotifier
    extends Notifier<AccountReminderPreferences> {
  static AccountReminderPreferences? cachedInitialValue;

  @visibleForTesting
  static void resetTestState() {
    cachedInitialValue = null;
  }

  @override
  AccountReminderPreferences build() {
    _load();
    return cachedInitialValue ?? const AccountReminderPreferences();
  }

  Future<void> _load() async {
    final loaded = await AccountReminderPreferences.load();
    cachedInitialValue = loaded;
    if (ref.mounted && state != loaded) {
      state = loaded;
    }
  }

  Future<void> setKindEnabled(AccountReminderKind kind, bool enabled) async {
    final next = switch (kind) {
      AccountReminderKind.cardStatementIn =>
        state.copyWith(cardStatementInEnabled: enabled),
      AccountReminderKind.cardBillDue =>
        state.copyWith(cardBillDueEnabled: enabled),
      AccountReminderKind.bankTopUp =>
        state.copyWith(bankTopUpEnabled: enabled),
    };
    state = next;
    cachedInitialValue = next;
    await next.save();
  }

  Future<void> toggleKind(AccountReminderKind kind) =>
      setKindEnabled(kind, !state.isKindEnabled(kind));
}

final accountReminderPreferencesProvider = NotifierProvider<
    AccountReminderPreferencesNotifier, AccountReminderPreferences>(
  AccountReminderPreferencesNotifier.new,
);

/// Deterministic notification tag for a card statement-in reminder.
String cardStatementInReminderTag(String accountId, String statementOn) =>
    'cove_card_statement_in_${accountId}_$statementOn';

/// Deterministic notification tag for a card bill-due reminder.
String cardBillDueReminderTag(String accountId, String payByOn) =>
    'cove_card_bill_due_${accountId}_$payByOn';

/// Deterministic notification tag for a bank top-up reminder.
String bankTopUpReminderTag(String accountId, String monthKey) =>
    'cove_bank_top_up_${accountId}_$monthKey';

/// Deterministic 31-bit notification ID derived from [tag].
int accountReminderNotificationId(String tag) => tag.hashCode & 0x7fffffff;

/// Returns `true` when [account] belongs to [viewerUserId] (and never to
/// [partnerUserId]), so card and bank reminders go strictly to that card or
/// bank account's owner (`V3.5f` item 4).
bool isAccountOwnedByViewer({
  required LocalAccount account,
  required String viewerUserId,
  String? partnerUserId,
  String? homeCreatorId,
}) {
  final owner = account.ownerUserId.trim();
  final cleanViewer = viewerUserId.trim();
  if (owner.isEmpty || cleanViewer.isEmpty) return false;
  if (partnerUserId != null &&
      partnerUserId.trim().isNotEmpty &&
      owner == partnerUserId.trim() &&
      owner != cleanViewer) {
    return false;
  }
  if (owner == cleanViewer) return true;
  if (owner == 'local_user') {
    final cleanCreator = homeCreatorId?.trim() ?? '';
    return cleanCreator.isEmpty || cleanViewer == cleanCreator;
  }
  return false;
}

/// Planned local reminder for a single credit card or bank account (`V3.5f`
/// item 4).
@immutable
class AccountReminderPlan {
  final LocalAccount account;
  final AccountReminderKind reminderKind;
  final DateTime scheduledAt;

  /// `statementOn` (`'YYYY-MM-DD'`) for [AccountReminderKind.cardStatementIn],
  /// `payByOn` (`'YYYY-MM-DD'`) for [AccountReminderKind.cardBillDue], or
  /// `monthKey` (`'YYYY-MM'`) for [AccountReminderKind.bankTopUp].
  final String referenceKey;

  final double amount;
  final int? autoDebitCount;

  /// `true` on [AccountReminderKind.cardBillDue] when `card.dueDay == null` and
  /// `payByDate` was inferred as `statementDate + 20 days` (`V3.5a` / Phase 5
  /// Decision 2).
  final bool isDueDayInferred;

  final NotificationCopy copy;
  final String tag;
  final int notificationId;

  const AccountReminderPlan({
    required this.account,
    required this.reminderKind,
    required this.scheduledAt,
    required this.referenceKey,
    required this.amount,
    this.autoDebitCount,
    this.isDueDayInferred = false,
    required this.copy,
    required this.tag,
    required this.notificationId,
  });

  Map<String, dynamic> toPayloadMap() => <String, dynamic>{
        'account_id': account.id,
        'id': account.id,
        'kind': account.kind,
        'owner_user_id': account.ownerUserId,
        'amount': amount,
        'reminder_kind': reminderKind.name,
        if (reminderKind == AccountReminderKind.bankTopUp) ...<String, dynamic>{
          'account_label': formatAccountDisplayLabel(
            nickname: account.nickname,
            last4: account.last4,
          ),
          'month_key': referenceKey,
          'month_name': fullAccountMonthName(
            parseAccountMonthKey(referenceKey).month,
          ),
          if (autoDebitCount != null) 'auto_debit_count': autoDebitCount,
        } else ...<String, dynamic>{
          'card_name': account.nickname.trim().isNotEmpty
              ? account.nickname.trim()
              : formatAccountDisplayLabel(
                  nickname: account.nickname,
                  last4: account.last4,
                ),
          if (reminderKind == AccountReminderKind.cardStatementIn)
            'statement_on': referenceKey,
          if (reminderKind == AccountReminderKind.cardBillDue) ...<String, dynamic>{
            'pay_by_on': referenceKey,
            'is_due_day_inferred': isDueDayInferred,
          },
        },
      };
}

/// Evaluates calm credit-card and bank-account reminders for [viewerUserId]
/// (`V3.5f` item 4):
///
/// 1. **Card statement in** (`statementDate + 1 day` at `09:00` local):
///    `"<Card>'s statement is in. Does Cove's ₹26,872 match?"`
///    - Sent strictly to the card's owner.
///    - Omitted when the cycle total is `₹0` or when `(card.id, statementOn)`
///      already has a `'matches'` check recorded.
/// 2. **Card bill due** (`payByDate - 1 day` at `09:00` local):
///    `"<Card>'s bill is due tomorrow · ₹26,872"`
///    - Sent strictly to the card's owner when `dueDay` is explicitly set or
///      inferred (`statementDate + 20 days` when [allowInferredDueDay] is
///      `true`, the default matching `V3AccountSheet` and `V3CardPage`; set
///      `allowInferredDueDay: false` to restrict to explicit `dueDay != null`).
///    - Omitted when the statement cycle total is `₹0`.
/// 3. **Bank top-up** (`topUpDay` at `09:00` local):
///    `"Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459"`
///    - Sent strictly to the bank account's owner using `V3.5a`'s
///      [computeBankAutoDebitsForMonth], auto-debit SIPs included through
///      [savingPlans] (`V3.6i` item 6).
///    - Omitted when `autoDebitCount == 0` or `keepInHere == ₹0`.
/// 4. **Settings gating**: returns empty when [remindersEnabled] is `false` or
///    [commitmentsNotificationsMuted] is `true`, and respects individual
///    per-kind switches in [preferences].
List<AccountReminderPlan> evaluateAccountRemindersForViewer({
  required Iterable<LocalAccount> accounts,
  Iterable<LocalStatementCheck> checks = const <LocalStatementCheck>[],
  Iterable<LocalExpense> expenses = const <LocalExpense>[],
  Iterable<LocalSubscription> subscriptions = const <LocalSubscription>[],
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Iterable<LocalSavingPlan> savingPlans = const <LocalSavingPlan>[],
  required DateTime now,
  required String viewerUserId,
  String? partnerUserId,
  String? homeCreatorId,
  bool remindersEnabled = true,
  bool commitmentsNotificationsMuted = false,
  AccountReminderPreferences preferences = const AccountReminderPreferences(),
  bool allowInferredDueDay = true,
  bool onlyFutureFromNow = false,
  String homeName = 'Home',
  String currencySymbol = '₹',
  Duration? timeZoneOffset,
  int horizonDays = 62,
}) {
  if (!remindersEnabled || commitmentsNotificationsMuted) {
    return const <AccountReminderPlan>[];
  }

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final zonedNow =
      (timeZoneOffset != null && now.isUtc) ? now.add(timeZoneOffset) : now;
  final horizonEndUtc =
      DateTime.utc(today.year, today.month, today.day + horizonDays);
  final horizonEnd = DateTime(
    horizonEndUtc.year,
    horizonEndUtc.month,
    horizonEndUtc.day,
  );

  final checkList = checks is List<LocalStatementCheck>
      ? checks
      : checks.toList(growable: false);
  final expenseList =
      expenses is List<LocalExpense> ? expenses : expenses.toList(growable: false);
  final subList = subscriptions is List<LocalSubscription>
      ? subscriptions
      : subscriptions.toList(growable: false);
  final paymentList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);

  final plans = <AccountReminderPlan>[];

  for (final acc in accounts) {
    if (acc.closedAt != null) continue;
    if (!isAccountOwnedByViewer(
      account: acc,
      viewerUserId: viewerUserId,
      partnerUserId: partnerUserId,
      homeCreatorId: homeCreatorId,
    )) {
      continue;
    }

    final kind = AccountKind.tryFromWire(acc.kind);
    if (kind == null) continue;

    if (kind == AccountKind.card) {
      final stmtDay = acc.statementDay;
      if (stmtDay == null || !isValidCardStatementDay(stmtDay)) continue;
      if (!preferences.cardStatementInEnabled &&
          !preferences.cardBillDueEnabled) {
        continue;
      }

      final alignedCreated = alignCommitmentDateZone(
        acc.createdAt,
        now: now,
        timeZoneOffset: timeZoneOffset,
      );
      final createdDate = DateTime(
        alignedCreated.year,
        alignedCreated.month,
        alignedCreated.day,
      );

      final cardName = acc.nickname.trim().isNotEmpty
          ? acc.nickname.trim()
          : formatAccountDisplayLabel(
              nickname: acc.nickname,
              last4: acc.last4,
            );

      var cycle = computeLastPassedCardCycle(
        statementDay: stmtDay,
        today: today,
      );

      for (var step = 0; step < 6; step++) {
        if (cycle.cycleFrom.isAfter(horizonEnd)) break;

        final summary = computeCardCycleSummary(
          card: acc,
          cycle: cycle,
          expenses: expenseList,
          subscriptions: subList,
          payments: paymentList,
          today: today,
          timeZoneOffset: timeZoneOffset,
          homeCreatorId: homeCreatorId,
        );

        final existedForCycle = !createdDate.isAfter(cycle.statementOn) ||
            summary.totalPaise > 0;

        if (existedForCycle && summary.totalPaise > 0) {
          // 1. Day after statement closing date (`statementOn + 1 day` @ 09:00):
          if (preferences.cardStatementInEnabled) {
            final alreadyMatched = checkList.any(
              (c) =>
                  c.accountId == acc.id &&
                  c.statementOn == cycle.statementOnKey &&
                  c.result == StatementCheckResult.matches.wireValue,
            );
            if (!alreadyMatched) {
              final nextDayUtc = DateTime.utc(
                cycle.statementOn.year,
                cycle.statementOn.month,
                cycle.statementOn.day + 1,
              );
              final reminderDay = DateTime(
                nextDayUtc.year,
                nextDayUtc.month,
                nextDayUtc.day,
              );
              if (!reminderDay.isBefore(today) &&
                  !reminderDay.isAfter(horizonEnd)) {
                final scheduledAt = DateTime(
                  reminderDay.year,
                  reminderDay.month,
                  reminderDay.day,
                  kAccountReminderHour,
                );
                if (!onlyFutureFromNow || !scheduledAt.isBefore(zonedNow)) {
                  final copy = composeCardStatementInReminder(
                    cardName: cardName,
                    amount: summary.total,
                    currencySymbol: currencySymbol,
                    homeName: homeName,
                    homeId: acc.homeId,
                    accountId: acc.id,
                    statementOn: cycle.statementOnKey,
                  );
                  if (copy != null) {
                    final tag = cardStatementInReminderTag(
                      acc.id,
                      cycle.statementOnKey,
                    );
                    plans.add(
                      AccountReminderPlan(
                        account: acc,
                        reminderKind: AccountReminderKind.cardStatementIn,
                        scheduledAt: scheduledAt,
                        referenceKey: cycle.statementOnKey,
                        amount: summary.total,
                        copy: copy,
                        tag: tag,
                        notificationId: accountReminderNotificationId(tag),
                      ),
                    );
                  }
                }
              }
            }
          }

          // 2. Day before pay-by date (`payByDate - 1 day` @ 09:00):
          if (preferences.cardBillDueEnabled &&
              isValidCardDueDay(acc.dueDay)) {
            final payBy = computeCardPayByDate(
              statementDate: cycle.statementOn,
              dueDay: acc.dueDay,
            );
            if (allowInferredDueDay || !payBy.isDueDayInferred) {
              final dayBeforeUtc = DateTime.utc(
                payBy.payByDate.year,
                payBy.payByDate.month,
                payBy.payByDate.day - 1,
              );
              final reminderDay = DateTime(
                dayBeforeUtc.year,
                dayBeforeUtc.month,
                dayBeforeUtc.day,
              );
              if (!reminderDay.isBefore(today) &&
                  !reminderDay.isAfter(horizonEnd)) {
                final scheduledAt = DateTime(
                  reminderDay.year,
                  reminderDay.month,
                  reminderDay.day,
                  kAccountReminderHour,
                );
                if (!onlyFutureFromNow || !scheduledAt.isBefore(zonedNow)) {
                  final copy = composeCardBillDueReminder(
                    cardName: cardName,
                    amount: summary.total,
                    currencySymbol: currencySymbol,
                    homeName: homeName,
                    homeId: acc.homeId,
                    accountId: acc.id,
                    payByOn: payBy.payByDateKey,
                  );
                  if (copy != null) {
                    final tag = cardBillDueReminderTag(
                      acc.id,
                      payBy.payByDateKey,
                    );
                    plans.add(
                      AccountReminderPlan(
                        account: acc,
                        reminderKind: AccountReminderKind.cardBillDue,
                        scheduledAt: scheduledAt,
                        referenceKey: payBy.payByDateKey,
                        amount: summary.total,
                        isDueDayInferred: payBy.isDueDayInferred,
                        copy: copy,
                        tag: tag,
                        notificationId: accountReminderNotificationId(tag),
                      ),
                    );
                  }
                }
              }
            }
          }
        }

        final nextCycleSeedUtc = DateTime.utc(
          cycle.cycleTo.year,
          cycle.cycleTo.month,
          cycle.cycleTo.day + 1,
        );
        cycle = computeCardCycleForDate(
          statementDay: stmtDay,
          date: DateTime(
            nextCycleSeedUtc.year,
            nextCycleSeedUtc.month,
            nextCycleSeedUtc.day,
          ),
        );
      }
    } else {
      // Bank account top-up reminder (`topUpDay` @ 09:00):
      if (!preferences.bankTopUpEnabled) continue;
      final clampedTopUp = acc.topUpDay.clamp(1, 31);
      final accountLabel = formatAccountDisplayLabel(
        nickname: acc.nickname,
        last4: acc.last4,
      );
      final seenMonths = <String>{};

      for (var monthOffset = 0; monthOffset < 4; monthOffset++) {
        final anchorUtc =
            DateTime.utc(today.year, today.month + monthOffset, 1);
        final resolvedDay = resolveCardStatementDayInMonth(
          year: anchorUtc.year,
          month: anchorUtc.month,
          statementDay: clampedTopUp,
        );
        final topUpDate =
            DateTime(anchorUtc.year, anchorUtc.month, resolvedDay);
        if (topUpDate.isBefore(today)) continue;
        if (topUpDate.isAfter(horizonEnd)) break;

        final scheduledAt = DateTime(
          topUpDate.year,
          topUpDate.month,
          topUpDate.day,
          kAccountReminderHour,
        );
        if (onlyFutureFromNow && scheduledAt.isBefore(zonedNow)) continue;

        final planMonth = resolveBankPlanningMonth(
          account: acc,
          subscriptions: subList,
          payments: paymentList,
          today: topUpDate,
          timeZoneOffset: timeZoneOffset,
          homeCreatorId: homeCreatorId,
          savingPlans: savingPlans,
        );
        if (!seenMonths.add(planMonth)) continue;

        final bankSummary = computeBankAutoDebitsForMonth(
          account: acc,
          month: planMonth,
          subscriptions: subList,
          payments: paymentList,
          today: topUpDate,
          timeZoneOffset: timeZoneOffset,
          homeCreatorId: homeCreatorId,
          savingPlans: savingPlans,
        );
        if (bankSummary.autoDebitCount <= 0 ||
            bankSummary.keepInHerePaise <= 0) {
          continue;
        }

        final copy = composeBankTopUpReminder(
          accountLabel: accountLabel,
          monthName: bankSummary.monthName,
          autoDebitCount: bankSummary.autoDebitCount,
          amount: bankSummary.keepInHere,
          currencySymbol: currencySymbol,
          homeName: homeName,
          homeId: acc.homeId,
          accountId: acc.id,
          monthKey: planMonth,
        );
        if (copy != null) {
          final tag = bankTopUpReminderTag(acc.id, planMonth);
          plans.add(
            AccountReminderPlan(
              account: acc,
              reminderKind: AccountReminderKind.bankTopUp,
              scheduledAt: scheduledAt,
              referenceKey: planMonth,
              amount: bankSummary.keepInHere,
              autoDebitCount: bankSummary.autoDebitCount,
              copy: copy,
              tag: tag,
              notificationId: accountReminderNotificationId(tag),
            ),
          );
        }
      }
    }
  }

  plans.sort((a, b) {
    final cmp = a.scheduledAt.compareTo(b.scheduledAt);
    if (cmp != 0) return cmp;
    return a.tag.compareTo(b.tag);
  });
  return List<AccountReminderPlan>.unmodifiable(plans);
}
