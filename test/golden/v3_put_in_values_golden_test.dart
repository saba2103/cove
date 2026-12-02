import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

final DateTime _oct25 = DateTime(2026, 10, 25, 10);

Widget _sheetHost(Widget sheet) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: sheet,
              ),
            ),
          ),
        ],
      ),
    );

/// The gift SIP's October instalment on its due day (Figma `486:25433`).
V3ComingUpSipItem _giftDueToday(V3SavingsFixture f) {
  final sip = f.resolvedSips
      .firstWhere((s) => s.subscriptionId == V3SavingsFixture.giftSipId);
  return buildSavingSipItemForMonth(
    sip: sip,
    month: '2026-10',
    todayKey: formatSavingDateKey(_oct25),
    thisMonth: '2026-10',
    nextMonth: '2026-11',
    paymentByKey: {
      for (final p in f.payments) '${p.subscriptionId}|${p.dueOn}': p,
    },
    sipEntryByKey: {
      for (final e in f.entries)
        if (e.subscriptionRef != null && e.dueOn != null)
          '${e.subscriptionRef}|${e.dueOn}': e,
    },
    goalNameById: {for (final g in f.goals) g.id: g.name},
  )!;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('1. Did you put it in (486:25433) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_did_you_put_it_in',
      ProviderScope(
        overrides: [homeClockNowProvider.overrideWithValue(_oct25)],
        child: _sheetHost(V3DidYouPutItInSheet(item: _giftDueToday(f))),
      ),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Update values (486:25491) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_update_values',
      _sheetHost(
        const V3UpdateValuesSheet(
          initialTyped: <String, String>{'mutual_funds': '2,51,000'},
        ),
      ),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
