// V3.20c: the 10-second code, typing it, the two words, and no connection
// (692:47890, 692:47939, 692:47462; changes 42, 50, 56; PROPOSED 3 and 9).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/key_management/pairing_code_rotator.dart';
import 'package:cove/sync/key_management/pairing_crypto.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_code_widgets.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const _inviter = 'saba';
const _joiner = 'ancy';
final DateTime _t0 = DateTime.utc(2026, 12, 12, 9);

/// A rotation wired to the in-memory relay (the server's rules), with
/// codes from a counter so no native library is needed.
class _Rig {
  final InMemoryPairingRelay relay = InMemoryPairingRelay();
  bool offline = false;
  int _n = 0;
  late final PairingCodeRotator rotator;

  _Rig({int maxOpen = PairingCodeRotator.defaultMaxOpen}) {
    rotator = PairingCodeRotator(
      maxOpen: maxOpen,
      mint: () async {
        if (offline) throw const SocketException('Failed host lookup');
        final now = clock.now().toUtc();
        final r = PairingCodeRecord(
          code: '${100000 + (++_n) * 7919}',
          homeId: 'home_saba',
          inviterId: _inviter,
          expiresAt: now.add(PairingCodeRotator.defaultLifetime),
          status: 'open',
          createdAt: now,
        );
        await relay.insertPairingCode(r);
        return RotatingCode(
          code: r.code,
          shownAt: now,
          expiresAt: r.expiresAt,
        );
      },
      expire: (codes) async {
        for (final c in codes) {
          await relay.expirePairingCode(code: c, inviterId: _inviter);
        }
      },
    );
  }

  /// Open, unexpired rows on the "server".
  int get liveOnServer {
    final now = clock.now().toUtc();
    return relay.codes.values
        .where((c) => c.status == 'open' && !c.isExpiredAt(now))
        .length;
  }

  Future<PairingRequestRecord> join(String code, Uint8List key) =>
      relay.submitJoinRequest(
        code: code,
        joinerId: _joiner,
        joinerName: 'Ancy',
        joinerPublicKey: base64Encode(key),
      );
}

Uint8List _key(int seed) =>
    Uint8List.fromList(List<int>.generate(32, (i) => (i * 31 + seed) & 0xff));

void _run(void Function(FakeAsync a, _Rig rig) body, {int maxOpen = 4}) {
  fakeAsync((a) {
    withClock(a.getClock(_t0), () {
      final rig = _Rig(maxOpen: maxOpen);
      body(a, rig);
      rig.rotator.dispose();
    });
  }, initialTime: _t0);
}

// --- the widget rig -----------------------------------------------------------

Future<void> _pumpPage(
  WidgetTester tester,
  Widget page,
  JoinScript script, {
  Size size = const Size(393, 852),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: joiningOverrides(script),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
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
  await tester.pumpAndSettle();
}

String _shownCode(WidgetTester t) =>
    t.widget<Text>(find.byKey(V3InviteScreen.codeKey)).data!.replaceAll(' ', '');

Future<void> _tapDigits(WidgetTester t, String code) async {
  for (final d in code.split('')) {
    await t.tap(find.byKey(V3Keypad.digitKey(int.parse(d))));
    await t.pump();
  }
}

const _wrong = 'Invalid or expired 6-digit code. Please check your partner\'s screen.';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    JoinTryLimit.instance.resetForTest();
  });

  group('the rotation (fake clock, the server rules in memory)', () {
    test('a code changes at 10 s and dies at 30 s', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final first = rig.rotator.current!.code;
        a.elapse(const Duration(milliseconds: 9900));
        expect(rig.rotator.current!.code, first);
        a.elapse(const Duration(milliseconds: 200));
        final second = rig.rotator.current!.code;
        expect(second, isNot(first));
        // The first still works until its 30 seconds…
        a.elapse(const Duration(milliseconds: 19800));
        expect(rig.relay.codes[first]!.isExpiredAt(clock.now().toUtc()), isFalse);
        // …and is dead at 30.
        a.elapse(const Duration(milliseconds: 100));
        expect(rig.relay.codes[first]!.isExpiredAt(clock.now().toUtc()), isTrue);
        expect(rig.rotator.openCodes, isNot(contains(first)));
      });
    });

    test('closing the page cancels every open code', () {
      _run((a, rig) {
        rig.rotator.start();
        a.elapse(const Duration(seconds: 25));
        final made = rig.rotator.trackedCodes;
        expect(made.length, 3);
        unawaited(rig.rotator.stop());
        a.flushMicrotasks();
        for (final c in made) {
          expect(rig.relay.codes[c]!.status, 'expired');
        }
        expect(rig.liveOnServer, 0);
        // And no new code comes after.
        a.elapse(const Duration(seconds: 30));
        expect(rig.relay.codes.length, 3);
      });
    });

    test('never more than 4 open at once', () {
      _run((a, rig) {
        rig.rotator.start();
        for (var s = 0; s < 120; s++) {
          a.elapse(const Duration(seconds: 1));
          expect(rig.liveOnServer, lessThanOrEqualTo(4));
          expect(rig.rotator.openCodes.length, lessThanOrEqualTo(4));
        }
      });
      // With a tighter cap the oldest is ended, not left open.
      _run((a, rig) {
        rig.rotator.start();
        a.elapse(const Duration(seconds: 25));
        expect(rig.liveOnServer, 2);
        expect(rig.relay.codes.values.where((c) => c.status == 'expired'), hasLength(1));
      }, maxOpen: 2);
    });

    test('a code typed across the change still joins, on that code', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final typed = rig.rotator.current!.code;
        a.elapse(const Duration(seconds: 12)); // a new code is on screen
        expect(rig.rotator.current!.code, isNot(typed));
        PairingRequestRecord? req;
        rig.join(typed, _key(1)).then((r) => req = r);
        a.flushMicrotasks();
        expect(req, isNotNull);
        expect(req!.code, typed);
        expect(rig.rotator.openCodes, contains(typed));
      });
    });

    test('the same two words on both phones for a code used in its last second', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final typed = rig.rotator.current!.code;
        a.elapse(const Duration(seconds: 29));
        final current = rig.rotator.current!.code;
        expect(current, isNot(typed));
        final key = _key(7);
        // The joiner hashes the code it typed.
        final joinerWords = PairingCrypto.deriveVerificationWords(
          joinerPublicKey: key,
          code: typed,
        );
        PairingRequestRecord? req;
        rig.join(typed, key).then((r) => req = r);
        a.flushMicrotasks();
        // The inviter hashes the claimed code on the request, not the one
        // on screen now.
        expect(req!.verificationWords, joinerWords);
        expect(
          PairingCrypto.deriveVerificationWords(joinerPublicKey: key, code: current),
          isNot(joinerWords),
        );
        expect(joinerWords.shown, joinerWords.shown.toLowerCase());
      });
    });

    test('Not them closes the join and the code is dead', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final code = rig.rotator.current!.code;
        late PairingRequestRecord req;
        rig.join(code, _key(2)).then((r) => req = r);
        a.flushMicrotasks();
        rig.relay.declineRequest(requestId: req.id, actorUserId: _inviter);
        rig.rotator.kill(code);
        a.flushMicrotasks();
        expect(rig.relay.requests[req.id]!.status, 'declined');
        expect(rig.relay.codes[code]!.status, 'expired');
        Object? err;
        rig.join(code, _key(3)).then<void>((_) {}, onError: (Object e) { err = e; });
        a.flushMicrotasks();
        expect(err, isNotNull);
      });
    });

    test('a stolen old code fails', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final photo = rig.rotator.current!.code;
        a.elapse(const Duration(seconds: 31));
        Object? err;
        rig.join(photo, _key(4)).then<void>((_) {}, onError: (Object e) { err = e; });
        a.flushMicrotasks();
        expect(err.toString(), contains('expired'));
        expect(joinProblemOf(err!).kind, JoinProblem.badOrExpired);
      });
    });

    test('offline: the last stored code stays until it dies, then No connection, '
        'then a new code when the connection is back', () {
      _run((a, rig) {
        rig.rotator.start();
        a.flushMicrotasks();
        final last = rig.rotator.current!.code;
        rig.offline = true;
        for (var s = 1; s < 30; s++) {
          a.elapse(const Duration(seconds: 1));
          expect(rig.rotator.current?.code, last, reason: 'at $s s');
          expect(rig.rotator.offline, isFalse);
        }
        a.elapse(const Duration(seconds: 1));
        expect(rig.rotator.current, isNull);
        expect(rig.rotator.offline, isTrue);
        // Nothing unstored was ever shown.
        expect(rig.relay.codes.keys, [last]);
        rig.offline = false;
        a.elapse(PairingCodeRotator.defaultRetry);
        expect(rig.rotator.offline, isFalse);
        expect(rig.relay.codes.keys, contains(rig.rotator.current!.code));
      });
    });

    test('the server row stays keyless', () {
      _run((a, rig) {
        rig.rotator.start();
        a.elapse(const Duration(seconds: 35));
        unawaited(rig.rotator.stop());
        a.flushMicrotasks();
        for (final w in rig.relay.writeLog.where((w) => w.table == 'pairing_codes')) {
          expect(
            w.payload.keys.toSet(),
            anyOf(
              {'code', 'home_id', 'inviter_id', 'expires_at', 'status', 'created_at'},
              {'code', 'status'},
            ),
          );
        }
      });
    });
  });

  group('five wrong tries in a minute (memory only)', () {
    test('the fifth wrong try in a minute waits a minute', () {
      fakeAsync((a) {
        withClock(a.getClock(_t0), () {
          final l = JoinTryLimit.instance..resetForTest();
          for (var i = 0; i < 4; i++) {
            l.wrong();
            a.elapse(const Duration(seconds: 10));
          }
          expect(l.waiting, isFalse);
          l.wrong();
          expect(l.waiting, isTrue);
          a.elapse(const Duration(seconds: 59));
          expect(l.waiting, isTrue);
          a.elapse(const Duration(seconds: 1));
          expect(l.waiting, isFalse);
          // Wrong tries spread over more than a minute never wait.
          for (var i = 0; i < 10; i++) {
            l.wrong();
            a.elapse(const Duration(seconds: 16));
          }
          expect(l.waiting, isFalse);
        });
      }, initialTime: _t0);
    });

    test('the count is not written anywhere', () {
      final src = File('lib/v3/joining/join_problem.dart').readAsStringSync();
      final limit = src.substring(src.indexOf('class JoinTryLimit'));
      for (final store in [
        'SharedPreferences',
        'File(',
        'secure',
        'supabase',
        'debugPrint',
        'into(',
      ]) {
        expect(limit.contains(store), isFalse, reason: store);
      }
    });
  });

  group('Invite your partner: the code and its ring (692:47890)', () {
    testWidgets('a new code at 10 s; the QR carries it; the ring empties', (t) async {
      final script = JoinScript()..nextCodes.addAll(['482913', '615204', '730118']);
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), script);
      expect(_shownCode(t), '482913');
      expect(t.widget<Text>(find.byKey(V3InviteScreen.countdownKey)).data, '10s');
      expect(t.widget<V3CodeRing>(find.byKey(V3InviteScreen.ringKey)).fraction, 1.0);
      // The QR is the code, never the home key.
      final qr = t.widget<QrImageView>(find.byKey(V3InviteScreen.qrKey));
      expect(qr.toString(), isNot(contains(base64UrlEncode(kJoinPayload.symmetricKey))));
      await t.pump(const Duration(seconds: 9));
      expect(_shownCode(t), '482913');
      expect(t.widget<Text>(find.byKey(V3InviteScreen.countdownKey)).data, '1s');
      expect(t.widget<V3CodeRing>(find.byKey(V3InviteScreen.ringKey)).fraction, closeTo(0.1, 1e-9));
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(_shownCode(t), '615204');
      expect(t.widget<V3CodeRing>(find.byKey(V3InviteScreen.ringKey)).fraction, 1.0);
      expect(script.calls.where((c) => c == 'createPairingCode'), hasLength(2));
      // Closing the page ends every open code.
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(script.expired, containsAll(['482913', '615204']));
    });

    testWidgets('Reduce Motion: a still ring and "New code in 7"', (t) async {
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), JoinScript(), reduceMotion: true);
      await t.pump(const Duration(seconds: 3));
      expect(find.text('New code in 7'), findsOneWidget);
      final ring = t.widget<V3CodeRing>(find.byKey(V3InviteScreen.ringKey));
      expect(ring.still, isTrue);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    });

    testWidgets('screen readers hear the code once, not the seconds', (t) async {
      final handle = t.ensureSemantics();
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), JoinScript());
      expect(find.bySemanticsLabel('Code 4 8 2 9 1 3, changes every 10 seconds'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^\d+s$')), findsNothing);
      expect(find.bySemanticsLabel('A new code every 10 seconds.'), findsNothing);
      final node = t.getSemantics(find.byKey(V3InviteScreen.codeKey).first);
      expect(node.flagsCollection.isLiveRegion, isFalse);
      handle.dispose();
    });

    testWidgets('leaving the app ends the codes; coming back makes a new one', (t) async {
      final script = JoinScript()..nextCodes.addAll(['111111', '222222']);
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), script);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(script.expired, contains('111111'));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await t.pump();
      expect(_shownCode(t), '222222');
    });

    testWidgets('offline: the code stays until it dies, then No connection; no QR', (t) async {
      final script = JoinScript();
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), script);
      script.codeError = const SocketException('Failed host lookup');
      await t.pump(const Duration(seconds: 15));
      expect(_shownCode(t), '482913');
      await t.pump(const Duration(seconds: 15));
      await t.pump();
      expect(find.byKey(V3InviteScreen.codeKey), findsNothing);
      expect(find.byKey(V3InviteScreen.qrKey), findsNothing);
      expect(find.byKey(V3InviteScreen.offlineKey), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      // Back online: tried again on its own.
      script.codeError = null;
      await t.pump(PairingCodeRotator.defaultRetry);
      await t.pump();
      expect(find.byKey(V3InviteScreen.codeKey), findsOneWidget);
    });

    testWidgets('a request on an older code shows "Ancy is joining" and its words; '
        'Not them ends that code', (t) async {
      final script = JoinScript()..nextCodes.addAll(['482913', '615204']);
      await _pumpPage(t, V3InviteScreen(payload: kJoinPayload), script);
      await t.pump(const Duration(seconds: 10));
      await t.pump();
      expect(_shownCode(t), '615204');
      final req = joinRequest(); // on 482913
      script.requests.add([req]);
      await t.pumpAndSettle();
      expect(find.text('YOUR PARTNER'), findsOneWidget);
      expect(find.text('Ancy is joining'), findsOneWidget);
      expect(find.text('Check these two words match on both phones.'), findsOneWidget);
      expect(find.text('If they don’t match, tap Not them. Nobody joins.'), findsOneWidget);
      final words = PairingCrypto.deriveVerificationWords(
        joinerPublicKey: req.joinerPublicKeyBytes,
        code: kJoinCode,
      );
      expect(t.widget<Text>(find.byKey(V3InviteScreen.wordsKey)).data, words.shown);
      final made = script.calls.where((c) => c == 'createPairingCode').length;
      await t.pump(const Duration(seconds: 20));
      // Held while the words are checked.
      expect(script.calls.where((c) => c == 'createPairingCode').length, made);
      script.requests.add(const []);
      await t.tap(find.byKey(V3InviteScreen.notThemKey));
      await t.pumpAndSettle();
      expect(script.calls, contains('decline:req_1'));
      expect(script.expired, contains(kJoinCode));
    });
  });

  group('Type the code, on the partner\'s phone (692:47939)', () {
    Widget page() => const V3JoinScreen(initialShowManualInput: true);

    testWidgets('the frame words, six boxes read "digit 1 of 6", Join waits for six', (t) async {
      final handle = t.ensureSemantics();
      await _pumpPage(t, page(), JoinScript());
      expect(find.text('JOIN YOUR PARTNER'), findsOneWidget);
      expect(find.text('Type the code'), findsOneWidget);
      expect(find.text('Ran out? Your partner’s phone already shows a new one.'), findsOneWidget);
      expect(find.byKey(V3CodeBoxes.boxKey(0)), findsOneWidget);
      expect(find.bySemanticsLabel('digit 1 of 6'), findsOneWidget);
      expect(find.bySemanticsLabel('digit 6 of 6'), findsOneWidget);
      // 3 + 3: a wider gap in the middle.
      final g1 = t.getTopRight(find.byKey(V3CodeBoxes.boxKey(0))).dx;
      final g2 = t.getTopLeft(find.byKey(V3CodeBoxes.boxKey(1))).dx;
      final mid1 = t.getTopRight(find.byKey(V3CodeBoxes.boxKey(2))).dx;
      final mid2 = t.getTopLeft(find.byKey(V3CodeBoxes.boxKey(3))).dx;
      expect(g2 - g1, 8);
      expect(mid2 - mid1, 18);
      await _tapDigits(t, '48291');
      expect(t.widget<V3Button>(find.byKey(V3JoinScreen.continueKey)).onPressed, isNull);
      await _tapDigits(t, '3');
      expect(t.widget<V3Button>(find.byKey(V3JoinScreen.continueKey)).onPressed, isNotNull);
      handle.dispose();
    });

    testWidgets('a keyboard types, deletes and joins', (t) async {
      final script = JoinScript();
      await _pumpPage(t, page(), script);
      for (final k in [
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit8,
        LogicalKeyboardKey.digit9,
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit9,
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit3,
      ]) {
        await t.sendKeyEvent(k);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(script.calls, ['preview:482913', 'joinCode:482913']);
    });

    testWidgets('a wrong code uses the join-problem words; five in a minute wait a minute', (t) async {
      final script = JoinScript()..previewError = StateError(_wrong);
      await _pumpPage(t, page(), script);
      for (var i = 0; i < 4; i++) {
        await typeJoinCode(t, '111111');
        expect(find.text(_wrong), findsOneWidget);
      }
      await typeJoinCode(t, '111111');
      expect(find.text(kJoinTooManyTries), findsOneWidget);
      await _tapDigits(t, '482913');
      expect(t.widget<V3Button>(find.byKey(V3JoinScreen.continueKey)).onPressed, isNull);
      script.previewError = null;
      await t.pump(const Duration(minutes: 1));
      await t.pump();
      expect(find.text(kJoinTooManyTries), findsNothing);
      await t.tap(find.byKey(V3JoinScreen.continueKey));
      await t.pump();
      expect(script.calls.last, 'joinCode:482913');
    });

    // V3.21g: after five wrong tries the page says "Try again later." and
    // promises no minute; it still waits a minute in memory.
    for (final (label, size, scale) in [
      ('393 wide', const Size(393, 852), 1.0),
      ('320 wide at 200% text', const Size(320, 640), 2.0),
    ]) {
      testWidgets('V3.21g five wrong tries, $label: "Too many tries. Try '
          'again later."', (t) async {
        final script = JoinScript()..previewError = StateError(_wrong);
        await _pumpPage(t, page(), script, size: size, textScale: scale);
        // By keyboard: at 200% text the keypad runs below the fold.
        for (var i = 0; i < 5; i++) {
          for (var d = 0; d < 6; d++) {
            await t.sendKeyEvent(LogicalKeyboardKey.digit1);
          }
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
        }
        expect(kJoinTooManyTries, 'Too many tries. Try again later.');
        expect(find.text(kJoinTooManyTries), findsOneWidget);
        expect(find.textContaining('minute'), findsNothing);
        expect(t.takeException(), isNull);
        await t.pump(const Duration(minutes: 1));
        await t.pump();
        expect(find.text(kJoinTooManyTries), findsNothing);
      });
    }

    testWidgets('Join goes straight to waiting, naming the inviter', (t) async {
      await _pumpPage(t, page(), JoinScript());
      await typeJoinCode(t);
      expect(find.text('Ask Saba to check these words.'), findsOneWidget);
    });

    for (final size in const [Size(320, 568), Size(393, 852)]) {
      testWidgets('200 percent at ${size.width.toInt()}: one line or 3 + 3, Join reachable', (t) async {
        await _pumpPage(t, page(), JoinScript(), size: size, textScale: 2);
        expect(t.takeException(), isNull);
        final b0 = t.getRect(find.byKey(V3CodeBoxes.boxKey(0)));
        final b3 = t.getRect(find.byKey(V3CodeBoxes.boxKey(3)));
        final b5 = t.getRect(find.byKey(V3CodeBoxes.boxKey(5)));
        final oneLine = b0.top == b3.top;
        final wrapped = b3.top > b0.bottom && b3.left == b0.left;
        expect(oneLine || wrapped, isTrue);
        expect(b5.right, lessThanOrEqualTo(size.width));
        await t.ensureVisible(find.byKey(V3JoinScreen.continueKey));
        await t.pumpAndSettle();
        expect(find.byKey(V3JoinScreen.continueKey).hitTestable(), findsOneWidget);
      });
    }
  });

  group('No connection, camera unavailable (692:47462)', () {
    testWidgets('No connection with the changed line; Type the code goes back', (t) async {
      final script = JoinScript()
        ..previewError = const SocketException('Failed host lookup');
      await _pumpPage(t, const V3JoinScreen(initialShowManualInput: true), script);
      await typeJoinCode(t);
      await t.pumpAndSettle();
      expect(find.text('JOIN'), findsOneWidget);
      expect(find.text('Join your partner on Cove'), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      expect(find.text('Join once you’re back online. Your invite link works for 7 days.'), findsOneWidget);
      expect(find.textContaining('stays the same'), findsNothing);
      await t.tap(find.byKey(V3JoinScreen.typeTheCodeKey));
      await t.pumpAndSettle();
      expect(find.byKey(V3JoinScreen.typeCodePageKey), findsOneWidget);
    });
  });

  group('privacy: a code is never logged', () {
    test('no log, analytics or crash call in the pairing code paths prints a code', () {
      final files = [
        ...Directory('lib/sync/key_management').listSync().whereType<File>(),
        ...Directory('lib/v3/joining').listSync().whereType<File>(),
        File('lib/features/home/home_controller.dart'),
        File('lib/features/auth/auth_controller.dart'),
      ].where((f) => f.path.endsWith('.dart'));
      final logCall = RegExp(r'\b(debugPrint|print|log|developer\.log|logger\.\w+)\s*\(');
      final hits = <String>[];
      for (final f in files) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          if (l.trimLeft().startsWith('//')) continue;
          if (RegExp(r'Crashlytics|recordError|logEvent|Analytics').hasMatch(l)) {
            hits.add('${f.path}:${i + 1} $l');
          }
          if (!logCall.hasMatch(l)) continue;
          // The call and its next line (a wrapped argument).
          final call = l + (i + 1 < lines.length ? lines[i + 1] : '');
          if (RegExp(r'\$\{?(code|candidate|_digits|digits|raw|token|rawCode)\b').hasMatch(call)) {
            hits.add('${f.path}:${i + 1} $l');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no notification carries a code', () {
      final fn = Directory('supabase/functions')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.contains('notify'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      expect(fn.contains('pairing_codes'), isFalse);
      expect(RegExp(r'pairing.?code', caseSensitive: false).hasMatch(fn), isFalse);
    });
  });
}
