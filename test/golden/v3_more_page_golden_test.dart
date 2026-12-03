import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

final DateTime _now = V3MoreFixture.now;
const String _todayEntryId = 'mood_${V3MoreFixture.youId}_2026-10-21';

List<Override> _overrides({
  required V3AccountFixture accounts,
  V3MoreFixture? more,
  bool keepTodayEntry = true,
  bool loading = false,
}) {
  final m = more ?? V3MoreFixture.dayOne();
  return <Override>[
    ...accounts.providerOverrides(),
    v3MoreShowUnshippedProvider.overrideWithValue(true),
    v3DocumentsAccessProvider.overrideWithValue(V3DocumentsAccess.available),
    activeHomeAllListItemsProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalListItem>>()
          : AsyncData<List<LocalListItem>>(m.items),
    ),
    v3MoreMoodEntriesProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalMoodEntry>>()
          : AsyncData<List<LocalMoodEntry>>([
              for (final e in m.moodEntries)
                if (keepTodayEntry || e.id != _todayEntryId) e,
            ]),
    ),
    v3MorePapersProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalPaper>>()
          : AsyncData<List<LocalPaper>>(m.papers),
    ),
  ];
}

/// More front page (`V3.8b`, Figma `486:32987`) at 393 and 320, 1x and 2x.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3MoreStatementLaterNotifier.resetTestState();
  });

  group('Goldens at 393 and 320 (1x and 2x)', () {
    const widths = [Size(393, 852), Size(320, 700)];
    final cases = <String, List<Override> Function()>{
      'v3_more_with_data': () => _overrides(
        accounts: V3AccountFixtures.today(),
        more: V3MoreFixture.today(),
        keepTodayEntry: false,
      ),
      'v3_more_statement_waiting': () => _overrides(
        accounts: V3AccountFixtures.statementIn(),
        more: V3MoreFixture.today(),
        keepTodayEntry: false,
      ),
      'v3_more_day_one': () => _overrides(accounts: V3AccountFixtures.dayOne()),
      'v3_more_loading': () =>
          _overrides(accounts: V3AccountFixtures.today(), loading: true),
    };
    for (final entry in cases.entries) {
      testWidgets(entry.key, (tester) async {
        await v3ScreenGoldenMatrix(
          tester,
          entry.key,
          const V3MorePage(),
          widths: widths,
          overrides: entry.value(),
          clock: Clock.fixed(_now),
        );
      });
    }
  });
}
