// V3.8k: the Joining flow on fixtures. Welcome, invite, the screen on
// Ancy's phone and "Ancy is in"; the five states (waiting for the invite,
// bad or expired invite, no connection, joined, declined); 200% text, 320
// wide, reading order; and "The Nest" nowhere in the app.
import 'dart:io';

import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/more/mood/mood_data.dart' show MoodJustMeCopy;
import 'package:cove/v3/widgets/v3_keypad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

/// A first route under the page so "into the home" (pop to first) is seen.
const ValueKey<String> _firstKey = ValueKey<String>('first_route');

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  JoinScript script, {
  Size size = const Size(393, 852),
  double textScale = 1,
  String? partner = 'Ancy',
  bool settle = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: joiningOverrides(script, partner: partner),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            key: _firstKey,
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: (_) => page),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// V3.20c: Type the code (692:47939): the pad, then Join, which asks to
/// join at once.
Future<void> _typeCode(WidgetTester tester, String code) async {
  for (final d in code.split('')) {
    await tester.tap(find.byKey(V3Keypad.digitKey(int.parse(d))));
    await tester.pump();
  }
  await tester.tap(find.byKey(V3JoinScreen.continueKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    JoinTryLimit.instance.resetForTest();
  });

  group('first open (692:47637)', () {
    testWidgets('the frame words and the two ways in', (tester) async {
      final script = JoinScript();
      await _pump(tester, const V3WelcomeScreen(), script);
      expect(find.text('Welcome to'), findsOneWidget);
      expect(find.text('A shared diary for the two of you.'), findsOneWidget);
      expect(find.byKey(V3WelcomeScreen.startKey), findsOneWidget);
      expect(find.text('Start your shared diary'), findsOneWidget);
      expect(find.text('I have an invite'), findsOneWidget);
      expect(find.byKey(V3WelcomeScreen.signOutKey), findsOneWidget);
    });
  });

  group('invite (486:35379)', () {
    testWidgets('QR and the 6-digit code; a request shows the two words; '
        'Let them in opens "Ancy is in" (joined)', (tester) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      expect(find.text('YOUR PARTNER'), findsOneWidget);
      expect(find.text('Invite your partner'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.qrKey), findsOneWidget);
      expect(find.text('482 913'), findsOneWidget);
      expect(find.text('A new code every 10 seconds.'), findsOneWidget);

      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      expect(find.text('Ancy is joining'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.wordsKey), findsOneWidget);

      await tester.tap(find.byKey(V3InviteScreen.letInKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('approve:req_1'));
      expect(find.byKey(V3JoinedScreen.pageKey), findsOneWidget);
      expect(find.text('Ancy is in'), findsOneWidget);
      // 692:47575 (V3.20d): the frame's words win over Phase 8's.
      expect(find.text('ON COVE, BOTH OF YOU'), findsOneWidget);
      expect(find.textContaining('AT HOME'), findsNothing);

      await tester.tap(find.byKey(V3JoinedScreen.laterKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_firstKey), findsOneWidget);
      expect(find.byKey(V3JoinedScreen.pageKey), findsNothing);
    });

    testWidgets('Not them declines the request', (tester) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3InviteScreen.notThemKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('decline:req_1'));
    });

    testWidgets('no connection: a plain line and Try again', (tester) async {
      final script = JoinScript()
        ..codeError = const SocketException('Failed host lookup');
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      expect(find.text(kJoinNoConnection), findsOneWidget);
      script.codeError = null;
      await tester.tap(find.byKey(V3InviteScreen.retryKey));
      await tester.pumpAndSettle();
      expect(find.text('482 913'), findsOneWidget);
    });
  });

  group("on Ancy's phone (486:35448)", () {
    testWidgets('end to end with a typed code: Join asks at once, waits for '
        'the words, joined', (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      // V3.20c: Join claims the code while it lives (no accept page).
      expect(script.calls, ['preview:$kJoinCode', 'joinCode:$kJoinCode']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // The waiting page is the join page for a typed code (V3.20d).
      expect(find.text('Join Saba on Cove'), findsOneWidget);

      // Joined: into the home, with the joiner's About you on top (V3.20d).
      script.approval.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
      expect(find.text('JOINING SABA'), findsOneWidget);
      expect(find.byKey(V3JoinScreen.pageKey), findsNothing);
    });

    testWidgets('an expired invite: the reason, and no join request', (
      tester,
    ) async {
      final script = JoinScript()
        ..previewError = StateError(
          'Invalid or expired 6-digit code. Please check your partner\'s screen.',
        );
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      expect(find.byKey(V3JoinScreen.problemKey), findsOneWidget);
      expect(
        find.text(
          'Invalid or expired 6-digit code. Please check your partner\'s screen.',
        ),
        findsOneWidget,
      );
      expect(script.calls.where((c) => c.startsWith('joinCode')), isEmpty);
      expect(find.text('Join Saba on Cove'), findsNothing);
    });

    testWidgets('expired while waiting: back to the code with the reason', (
      tester,
    ) async {
      final script = JoinScript()
        ..joinError = StateError('Join request was cancelled or expired.');
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      await tester.pumpAndSettle();
      expect(
        find.text('Join request was cancelled or expired.'),
        findsOneWidget,
      );
      expect(find.byKey(V3JoinScreen.typeCodePageKey), findsOneWidget);
    });

    testWidgets('declined by the inviter', (tester) async {
      final script = JoinScript()
        ..joinError = StateError('Join request was declined by the home owner.');
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      await tester.pumpAndSettle();
      expect(
        find.text('Join request was declined by the home owner.'),
        findsOneWidget,
      );
    });

    testWidgets('no connection', (tester) async {
      final script = JoinScript()
        ..previewError = StateError('Authentication service is not connected.');
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      // V3.20c: No connection, in 692:47462's card.
      expect(find.byKey(V3JoinScreen.noConnectionKey), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      await tester.tap(find.byKey(V3JoinScreen.typeTheCodeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3JoinScreen.typeCodePageKey), findsOneWidget);
    });

    testWidgets('Not now goes back without joining', (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await tester.tap(find.byKey(V3Keypad.digitKey(4)));
      await tester.pump();
      await tester.tap(find.byKey(V3JoinScreen.notNowKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_firstKey), findsOneWidget);
      expect(script.calls.where((c) => c.startsWith('join')), isEmpty);
    });
  });

  test('the problems sort into the five states', () {
    expect(
      joinProblemOf(StateError('Pairing code has expired. Please request a new code.')).kind,
      JoinProblem.badOrExpired,
    );
    expect(
      joinProblemOf(const FormatException('Invalid Cove pairing QR code: x')).kind,
      JoinProblem.badOrExpired,
    );
    expect(
      joinProblemOf(const SocketException('x')).kind,
      JoinProblem.noConnection,
    );
    expect(
      joinProblemOf(StateError('Join request was declined by the home owner.')).kind,
      JoinProblem.declined,
    );
  });

  group('Join Saba on Cove (692:47511, V3.20d): a link, a QR, a typed code',
      () {
    const line =
        'You’ll both see money and time. Mood is shared unless Just me is on. '
        'You pick who sees each document.';

    void accept(WidgetTester tester) {
      expect(find.text('SABA INVITED YOU'), findsOneWidget);
      // The title and the button.
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(V3JoinScreen.joinKey),
          matching: find.text('Join Saba on Cove'),
        ),
        findsOneWidget,
      );
      expect(find.text(line), findsOneWidget);
      // Phase 19 words: Mood is shared by default (PROPOSED 9).
      expect(find.textContaining('stay yours until'), findsNothing);
      expect(find.textContaining('Join Home'), findsNothing);
      // The joiner's own name is not asked here.
      expect(find.byType(TextField), findsNothing);
    }

    testWidgets('from a link', (tester) async {
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        JoinScript(),
      );
      accept(tester);
    });

    testWidgets('from a QR', (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(debugScanned: kJoinCode),
        script,
      );
      expect(script.calls, ['preview:$kJoinCode']);
      accept(tester);
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pump();
      expect(script.calls.last, 'joinCode:$kJoinCode');
    });

    testWidgets('from a typed code: the waiting page carries the title', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        JoinScript(),
      );
      await _typeCode(tester, kJoinCode);
      expect(find.text('Join Saba on Cove'), findsOneWidget);
      expect(find.textContaining('Join Home'), findsNothing);
    });

    test('the Mood words are read from the app (V3.19g)', () {
      expect(line, contains(MoodJustMeCopy.joinLine));
      expect(MoodJustMeCopy.joinLine, contains(MoodJustMeCopy.title));
    });
  });

  group('200% text, 320 wide, reading order', () {
    for (final size in const [Size(320, 852), Size(393, 852)]) {
      testWidgets('accept at ${size.width.toInt()} wide and 2x text', (
        tester,
      ) async {
        final script = JoinScript();
        // V3.20c: the accept page comes from a QR or a link now.
        await _pump(
          tester,
          const V3JoinScreen(inviteToken: kLinkToken),
          script,
          size: size,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        // Stacked buttons at 2x: Join above Not now.
        final join = tester.getTopLeft(find.byKey(V3JoinScreen.joinKey));
        final notNow = tester.getTopLeft(find.byKey(V3JoinScreen.notNowKey));
        expect(join.dy, lessThan(notNow.dy));
      });
    }

    testWidgets('screen reader reads eyebrow, title, line, then buttons', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      final order = <String>[];
      void walk(SemanticsNode n) {
        if (n.label.isNotEmpty) order.add(n.label);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          walk(c);
        }
      }

      // ignore: deprecated_member_use
      walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
      int at(String s) => order.indexWhere((l) => l.contains(s));
      final title = order.indexOf('Join Saba on Cove');
      final button = order.lastIndexOf('Join Saba on Cove');
      expect(at('SABA INVITED YOU'), lessThan(title));
      expect(title, lessThan(at('You’ll both see')));
      expect(at('You’ll both see'), lessThan(button));
      expect(button, lessThan(at('Not now')));
      expect(at('Not now'), lessThan(at('Cove never reads')));
      handle.dispose();
    });
  });

  test('"The Nest" is nowhere in the app', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      final word = RegExp('the ${'nest'}', caseSensitive: false);
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains(word)) {
          hits.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(hits, isEmpty);
  });

  // V3.10h replaces the V3.9f guard ("no join link is promised"): the link
  // exists now, so every claim about it, or about the code, must be true.
  group('V3.10h (d27): what the screens say about the link and code is true',
      () {
    test('the link lasts 7 days; the code 10 minutes', () {
      expect(InviteLink.lifetime, const Duration(days: 7));
      final sql = File(
        'supabase/migrations/20261206000000_v3_invite_links.sql',
      ).readAsStringSync();
      expect(sql, contains("now() + interval '7 days'"));
      expect(sql, contains("now() + interval '10 minutes'"));
      final controller = File(
        'lib/features/home/home_controller.dart',
      ).readAsStringSync();
      expect(controller, contains('const Duration(minutes: 10)'));
    });

    test('every claim string in lib/ is one of the true ones', () {
      final duration = RegExp(
        r'\b(7|seven) days\b|only once|works once|one use|one-use|'
        r'\b(10|ten) minutes\b|valid for',
        caseSensitive: false,
      );
      final subject = RegExp(r'link|code|invite|valid', caseSensitive: false);
      bool claim(String s) => duration.hasMatch(s) && subject.hasMatch(s);
      const allowed = <String>{
        "'The link works for 7 days, and only once.'",
        "'Valid for 10 minutes'",
        "'A link works once. Ask for a new link, or type the 6-digit code instead.'",
        "'A link works for 7 days. Ask for a new link, or type the 6-digit code instead.'",
        // V3.20c (PROPOSED 9): the code lasts 30 seconds; the link 7 days.
        "'Join once you’re back online. Your invite link works for 7 days.'",
      };
      final literal = RegExp(r"'[^'\n]*'" '|' r'"[^"\n]*"');
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].trimLeft();
          if (code.startsWith('//')) continue;
          for (final m in literal.allMatches(code)) {
            final s = m.group(0)!;
            if (claim(s) && !allowed.contains(s)) {
              hits.add('${f.path}:${i + 1} $s');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });
}
