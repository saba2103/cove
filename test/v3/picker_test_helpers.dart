// Drives the V3.14h pickers from a test.
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Slides the Time picker's ruler [minutes] later (negative for earlier),
/// then lets it snap.
Future<void> slideTimePicker(WidgetTester tester, int minutes) async {
  final dx = -minutes / kPickerTimeStep * kPickerTimeStepPx;
  await tester.timedDrag(
    find.byKey(V3TimePicker.rulerKey),
    Offset(dx, 0),
    const Duration(milliseconds: 300),
  );
  await tester.pumpAndSettle();
}

/// Taps Done on the Time picker.
Future<void> tapTimePickerDone(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(V3TimePicker.doneKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(V3TimePicker.doneKey));
  await tester.pumpAndSettle();
}

/// The big time the Time picker shows (`7:30 PM`).
String timePickerShows(WidgetTester tester) {
  final t = tester.widget<Text>(find.byKey(V3TimePicker.timeKey));
  return t.textSpan!.toPlainText().trim();
}
