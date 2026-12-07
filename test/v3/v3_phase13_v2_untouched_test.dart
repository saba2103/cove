// V3.13h item 6: with the v3 flag off, v2 is untouched. V3.13b made a spend
// show its day only in three v2 surfaces that v3 still opens (the old
// receipt, the activity feed and the activity detail). V3.13h gates each on
// the v3 shell flag: off (v2) keeps the time exactly as alpha.3 did; on (v3)
// shows the day only.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/activity/activity_formatter.dart';
import 'package:cove/features/expenses/expense_detail_sheet.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 10, 21, 18, 30);

LocalExpense _spend({String? notesCategory}) => LocalExpense(
  id: 's1',
  homeId: 'h',
  title: 'Toit',
  amount: 620,
  currency: 'INR',
  paidBy: 'u_saba',
  splitRatio: 0.5,
  expenseDate: DateTime(2026, 10, 20, 21, 40),
  category: notesCategory,
  isTransfer: false,
  createdAt: DateTime(2026, 10, 20, 21, 40),
);

LocalActivityEvent _event(String type, DateTime at) => LocalActivityEvent(
  id: 'e1',
  homeId: 'h',
  actorId: 'u_saba',
  eventType: type,
  payloadJson: jsonEncode({'id': 's1', 'title': 'Toit', 'amount': 620.0}),
  createdAt: at,
  syncStatus: 'savedLocally',
  isPrivate: false,
);

void main() {
  test('the old receipt: v2 keeps the time; v3 shows the day only', () {
    String? r(bool v3) => buildExpenseReceipt(
      expense: _spend(),
      currencySymbol: '₹',
      currentUserId: 'u_saba',
      homeCreatedBy: 'u_saba',
      partnerDisplayName: 'Ancy',
      spendDayOnly: v3,
    ).subtitle;
    expect(r(false), '9:40 PM');
    expect(r(true), isEmpty);
    // The default is v2.
    expect(
      buildExpenseReceipt(
        expense: _spend(),
        currencySymbol: '₹',
        currentUserId: 'u_saba',
        homeCreatedBy: 'u_saba',
        partnerDisplayName: 'Ancy',
      ).subtitle,
      '9:40 PM',
    );
  });

  test('the activity feed: v2 says "5m ago" for a spend; v3 says the day', () {
    withClock(Clock.fixed(_now), () {
      final e = _event('expense_logged', _now.subtract(const Duration(minutes: 5)));
      final v2 = ActivityFormatter.format(rawEvent: e, currentUserId: 'u_saba');
      final v3 = ActivityFormatter.format(rawEvent: e, currentUserId: 'u_saba', spendDayOnly: true);
      expect(v2.timeAgo, '5m ago');
      expect(v3.timeAgo, 'Today');
      // A non-spend event keeps its time in both.
      final plan = _event('calendar_event_created', _now.subtract(const Duration(minutes: 5)));
      expect(ActivityFormatter.format(rawEvent: plan, currentUserId: 'u_saba', spendDayOnly: true).timeAgo, '5m ago');
    });
  });
}

