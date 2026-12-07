import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter/material.dart';

import 'item_sheet_harness.dart';

/// V3.14e: a goal (was `V3GoalPage`) opened as its tall sheet over a plain
/// page, the way Savings opens it.
Widget goalSheetHost(String goalId, {Widget? background}) => ItemSheetHost(
      page: V3GoalItem.pageById(goalId, name: _goalNames[goalId]),
      background: background,
    );

/// V3.14e: a holding (was `V3SavingKindPage`) opened as its tall sheet.
Widget holdingSheetHost(String kindKey, {String name = 'Saving'}) =>
    ItemSheetHost(page: V3HoldingItem.pageById(kindKey, name: name));


/// The fixture goals' names, for the sheet's label (`V3GoalItem.open` reads
/// them from the providers).
const Map<String, String> _goalNames = {
  V3SavingsFixture.giftGoalId: 'Amma & Appa’s gift',
  V3SavingsFixture.emergencyGoalId: 'Emergency fund',
};
