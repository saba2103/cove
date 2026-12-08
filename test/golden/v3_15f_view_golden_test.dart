// V3.15f: To-do, Mood and Accounts in Together and in Ancy's view (on Saba's
// phone), at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;
import 'v3_todo_page_golden_test.dart' show todoGoldenOverrides;

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final accounts = V3AccountFixtures.today();
  final pages = <String, (Widget, List<Override>, DateTime, List<Size>)>{
    'todo': (
      const V3TodoPage(),
      todoGoldenOverrides(V3MoreFixture.today()),
      V3MoreFixture.now,
      const [Size(393, 852), Size(320, 700)],
    ),
    'mood': (
      const V3MoodPage(),
      moodGoldenOverrides(moodFrameEntries()),
      V3MoreFixture.now,
      const [Size(393, 1100), Size(320, 1300)],
    ),
    'accounts': (
      const V3AccountsAndCardsPage(),
      accounts.providerOverrides(),
      accounts.now,
      const [Size(393, 1500), Size(320, 1700)],
    ),
  };
  const views = <V3View, String>{
    V3View.together: 'together',
    V3View.partner: 'ancy',
  };

  for (final page in pages.entries) {
    for (final view in views.entries) {
      testWidgets('${page.key} in ${view.value}', (tester) async {
        await v3ScreenGoldenMatrix(
          tester,
          'v3_15f_${page.key}_${view.value}',
          page.value.$1,
          widths: page.value.$4,
          textScales: const [1.0],
          overrides: [
            ...page.value.$2,
            v3ViewProvider.overrideWith(() => V3ViewController(view.key)),
          ],
          clock: Clock.fixed(page.value.$3),
        );
      });
    }
  }
}
