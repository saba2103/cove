// V3.20h: what the other phone says (PROPOSED 4), Your mood as the default
// for new days (PROPOSED 6) and the Privacy words for the two new rows.
import 'package:clock/clock.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/privacy/v3_partner_share_note.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3AvatarPerson;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'time/habits_harness.dart';
import 'time/time_page_harness.dart';

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: 'user_saba',
  partnerUserId: 'user_ancy',
);

Future<void> _pumpNote(WidgetTester tester, V3View view) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [v3HomeHeaderProvider.overrideWithValue(_header)],
      child: MaterialApp(
        home: Scaffold(
          body: V3PartnerShareNote(
            view: view,
            kinds: const [ShareKind.spends, ShareKind.savings, ShareKind.habits],
            header: const Text('Money'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _record(WidgetTester tester, ShareKind kind, bool on) async {
  await tester.runAsync(
    () => PartnerShareStates.record('user_ancy', kind, on, DateTime.now()),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('the note', () {
    testWidgets('an older phone (no stored state): no line', (tester) async {
      await _pumpNote(tester, V3View.together);
      expect(find.textContaining('isn’t sharing'), findsNothing);
    });

    testWidgets('appears when the partner turns a switch off and goes when '
        'it is on again', (tester) async {
      await _pumpNote(tester, V3View.together);
      await _record(tester, ShareKind.spends, false);
      expect(
        find.text('Ancy isn’t sharing spends. Together leaves them out.'),
        findsOneWidget,
      );
      await _record(tester, ShareKind.habits, false);
      expect(
        find.text('Ancy isn’t sharing habits. Together leaves them out.'),
        findsOneWidget,
      );
      await _record(tester, ShareKind.spends, true);
      await _record(tester, ShareKind.habits, true);
      expect(find.textContaining('isn’t sharing'), findsNothing);
    });

    testWidgets('only in Together; mood never has a line', (tester) async {
      await _record(tester, ShareKind.mood, false);
      await _record(tester, ShareKind.savings, false);
      await _pumpNote(tester, V3View.viewer);
      expect(find.textContaining('isn’t sharing'), findsNothing);
      await _pumpNote(tester, V3View.together);
      expect(find.textContaining('isn’t sharing'), findsOneWidget);
      expect(find.textContaining('sharing mood'), findsNothing);
    });

    testWidgets('quiet: graphite 15 Medium, no red, no banner', (tester) async {
      await _record(tester, ShareKind.savings, false);
      await _pumpNote(tester, V3View.together);
      final t = tester.widget<Text>(
        find.byKey(V3PartnerShareNote.lineKey(ShareKind.savings)),
      );
      expect(t.style!.color, const Color(0xFF5F5F5F));
      expect(t.style!.fontWeight, FontWeight.w500);
      expect(find.byType(Material), findsWidgets); // only the page's own
      expect(find.byType(Card), findsNothing);
    });

    testWidgets('Habits Together: read with the view result, and at 200 '
        'percent on 320 x 568 it wraps, never clips', (tester) async {
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...habitsOverrides(),
              v3PartnerShareStatesProvider.overrideWith(
                (ref) => Stream.value({ShareKind.habits: false}),
              ),
            ],
            child: MaterialApp(
              theme: buildV3GoldenTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(2),
                ),
                child: child!,
              ),
              home: const V3HabitsPage(
                hasBottomNav: false,
                initialWho: V3View.together,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(tester.takeException(), isNull);
      final line = find.byKey(V3PartnerShareNote.lineKey(ShareKind.habits));
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).maxLines, isNull);
      expect(
        find.bySemanticsLabel(RegExp('Ancy isn’t sharing habits')),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });
}
