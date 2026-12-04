// V3.8k: the Joining flow on fixtures. Welcome, invite, the screen on
// Ancy's phone and "Ancy is in"; the five states (waiting for the invite,
// bad or expired invite, no connection, joined, declined); 200% text, 320
// wide, reading order; and "The Nest" nowhere in the app.
import 'dart:io';

import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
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

Future<void> _typeCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(V3JoinScreen.codeFieldKey), code);
  await tester.pumpAndSettle();
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('first open (486:35319)', () {
    testWidgets('the frame words and the two ways in', (tester) async {
      final script = JoinScript();
      await _pump(tester, const V3WelcomeScreen(), script);
      expect(find.text('Welcome to Cove'), findsOneWidget);
      expect(
        find.text('Money and time, for the two of you. One calm home.'),
        findsOneWidget,
      );
      expect(find.byKey(V3WelcomeScreen.startKey), findsOneWidget);
      expect(find.text('Start our home'), findsOneWidget);
      expect(find.text('I have an invite'), findsOneWidget);
      expect(find.byKey(V3WelcomeScreen.signOutKey), findsOneWidget);
    });
  });

  group('invite (486:35379)', () {
    testWidgets('QR and the 6-digit code; a request shows the two words; '
        'Let them in opens "Ancy is in" (joined)', (tester) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      expect(find.text('HOME'), findsOneWidget);
      expect(find.text('Bring Ancy in'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.qrKey), findsOneWidget);
      expect(find.text('482 913'), findsOneWidget);
      expect(find.text('Valid for 10 minutes'), findsOneWidget);

      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      expect(find.text('Ancy wants to join Our home.'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.wordsKey), findsOneWidget);

      await tester.tap(find.byKey(V3InviteScreen.letInKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('approve:req_1'));
      expect(find.byKey(V3JoinedScreen.pageKey), findsOneWidget);
      expect(find.text('Ancy is in'), findsOneWidget);
      expect(find.text('AT HOME, BOTH OF YOU'), findsOneWidget);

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
    testWidgets('end to end with a code: accept, wait for the words, joined',
        (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      expect(script.calls, ['preview:$kJoinCode']);
      expect(find.text('SABA INVITED YOU'), findsOneWidget);
      expect(find.text('Join Home'), findsOneWidget);
      expect(find.text('Join Saba'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);

      // Waiting for the invite.
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pump();
      expect(script.calls.last, 'joinCode:$kJoinCode');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Joined: into the home, as v2 did.
      script.approval.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(_firstKey), findsOneWidget);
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
      expect(find.text('Join Saba'), findsNothing);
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
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pumpAndSettle();
      expect(
        find.text('Join request was cancelled or expired.'),
        findsOneWidget,
      );
      expect(find.byKey(V3JoinScreen.codeFieldKey), findsOneWidget);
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
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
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
      expect(find.text(kJoinNoConnection), findsOneWidget);
    });

    testWidgets('Not now goes back without joining', (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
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

  group('200% text, 320 wide, reading order', () {
    for (final size in const [Size(320, 852), Size(393, 852)]) {
      testWidgets('accept at ${size.width.toInt()} wide and 2x text', (
        tester,
      ) async {
        final script = JoinScript();
        await _pump(
          tester,
          const V3JoinScreen(initialShowManualInput: true),
          script,
          size: size,
          textScale: 2,
        );
        await _typeCode(tester, kJoinCode);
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
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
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
      expect(at('SABA INVITED YOU'), lessThan(at('Join Home')));
      expect(at('Join Home'), lessThan(at('You’ll both see')));
      expect(at('You’ll both see'), lessThan(at('Join Saba')));
      expect(at('Join Saba'), lessThan(at('Not now')));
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

  group('V3.9f (d27): no join link is promised', () {
    final claim = RegExp(
      r'\blinks?\b|7 days|seven days|one use|one-use|only once',
      caseSensitive: false,
    );
    List<String> shown(WidgetTester tester) => [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        t.data ?? t.textSpan?.toPlainText() ?? '',
    ].where(claim.hasMatch).toList();

    testWidgets('every Joining state', (tester) async {
      final seen = <String>[];
      var script = JoinScript();
      await _pump(tester, const V3WelcomeScreen(), script);
      seen.addAll(shown(tester));

      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      seen.addAll(shown(tester));
      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      seen.addAll(shown(tester));
      await tester.tap(find.byKey(V3InviteScreen.letInKey));
      await tester.pumpAndSettle();
      seen.addAll(shown(tester)); // "Ancy is in"

      script = JoinScript()
        ..codeError = const SocketException('Failed host lookup');
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script);
      seen.addAll(shown(tester));

      for (final error in <Object?>[
        null,
        StateError('Join request was cancelled or expired.'),
        StateError('Join request was declined by the home owner.'),
      ]) {
        script = JoinScript()..joinError = error;
        await _pump(
          tester,
          const V3JoinScreen(initialShowManualInput: true),
          script,
        );
        seen.addAll(shown(tester));
        await _typeCode(tester, kJoinCode);
        seen.addAll(shown(tester));
        await tester.tap(find.byKey(V3JoinScreen.joinKey));
        await tester.pump();
        seen.addAll(shown(tester));
        if (error != null) {
          await tester.pumpAndSettle();
          seen.addAll(shown(tester));
        } else {
          script.approval.complete();
          await tester.pumpAndSettle();
        }
      }
      script = JoinScript()
        ..previewError = StateError('Invalid or expired 6-digit code.');
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script,
      );
      await _typeCode(tester, kJoinCode);
      seen.addAll(shown(tester));
      expect(seen, isEmpty);
    });

    test('no string in Joining, the invite rows or Home day one', () {
      final files = [
        ...Directory('lib/v3/joining').listSync().whereType<File>(),
        File('lib/v3/home/widgets/home_day_one_body.dart'),
        File('lib/v3/more/profile/v3_profile_page.dart'),
      ];
      final literal = RegExp(r"'[^'\n]*'" '|' r'"[^"\n]*"');
      final hits = <String>[];
      for (final f in files) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].trimLeft();
          if (code.startsWith('//')) continue;
          for (final m in literal.allMatches(code)) {
            if (claim.hasMatch(m.group(0)!)) hits.add('${f.path}:${i + 1}');
          }
        }
      }
      expect(hits, isEmpty);
    });
  });
}
