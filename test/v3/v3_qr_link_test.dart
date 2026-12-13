// V3.21j: the QR is a link any camera opens (PROPOSED 11). With a web origin
// set for the build the QR holds `<origin>/join#c=<code>`; with none it holds
// the six digits, as in V3.20c. Cove's scanner reads every form.
import 'dart:io';

import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/v3/joining/invite_link_inbox.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_invite_link_screens.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const _origin = 'https://cove.example.app';
const _wrong =
    'Invalid or expired 6-digit code. Please check your partner\'s screen.';

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  JoinScript script, {
  Size size = const Size(393, 852),
  double textScale = 1,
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
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push<void>(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

String _qrData(WidgetTester t) =>
    t.widget<V3InviteQrPayload>(find.byType(V3InviteQrPayload)).data;

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    JoinTryLimit.instance.resetForTest();
  });

  group('the QR payload', () {
    test('no origin: the six digits, exactly as V3.20c', () {
      expect(InviteQr.payloadFor(kJoinCode, origin: ''), kJoinCode);
      expect(InviteQr.payloadFor(kJoinCode, origin: '  '), kJoinCode);
    });

    test('an origin: <origin>/join#c=<code>, the code only after #', () {
      final p = InviteQr.payloadFor(kJoinCode, origin: _origin);
      expect(p, '$_origin/join#c=$kJoinCode');
      expect(InviteQr.payloadFor(kJoinCode, origin: '$_origin/'), p);
      // What a browser sends the web server: no code.
      final uri = Uri.parse(p);
      expect(uri.removeFragment().toString(), '$_origin/join');
      expect(uri.query, isEmpty);
    });

    test('Open in Cove is cove://join#c=<code>', () {
      expect(InviteQr.appLinkFor(kJoinCode), 'cove://join#c=$kJoinCode');
    });

    test('codeFrom reads both forms and nothing else', () {
      expect(
        InviteQr.codeFrom(Uri.parse('$_origin/join#c=$kJoinCode')),
        kJoinCode,
      );
      expect(
        InviteQr.codeFrom(Uri.parse('cove://join#c=$kJoinCode')),
        kJoinCode,
      );
      for (final bad in [
        '$_origin/join#c=48291',
        '$_origin/join#c=4829134',
        '$_origin/join#c=48291a',
        '$_origin/join#$kLinkToken',
        '$_origin/pair#c=$kJoinCode',
        'cove://pair#c=$kJoinCode',
        '$_origin/join?c=$kJoinCode',
      ]) {
        expect(InviteQr.codeFrom(Uri.parse(bad)), isNull, reason: bad);
      }
      // The two link forms never read as each other.
      expect(
        InviteLink.tokenFrom(Uri.parse('$_origin/join#c=$kJoinCode')),
        isNull,
      );
      expect(
        InviteLink.tokenFrom(Uri.parse('$_origin/join#$kLinkToken')),
        kLinkToken,
      );
    });
  });

  group('Invite your partner: what the QR holds', () {
    testWidgets('no origin: the code on screen', (t) async {
      await _pump(
        t,
        V3InviteScreen(payload: kJoinPayload, webOrigin: ''),
        JoinScript(),
      );
      expect(_qrData(t), kJoinCode);
    });

    testWidgets('an origin: the link, and it changes with the code', (t) async {
      final script = JoinScript()..nextCodes.addAll(['482913', '615204']);
      await _pump(
        t,
        V3InviteScreen(payload: kJoinPayload, webOrigin: _origin),
        script,
      );
      expect(_qrData(t), '$_origin/join#c=482913');
      await t.pump(const Duration(seconds: 10));
      await t.pump();
      expect(_qrData(t), '$_origin/join#c=615204');
    });

    for (final size in const [Size(320, 568), Size(393, 852)]) {
      testWidgets('200% text at ${size.width.toInt()}: the QR keeps its size', (
        t,
      ) async {
        await _pump(
          t,
          V3InviteScreen(payload: kJoinPayload, webOrigin: _origin),
          JoinScript(),
          size: size,
          textScale: 2,
        );
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byKey(V3InviteScreen.qrKey)),
          const Size.square(V3Size.inviteQr),
        );
      });
    }
  });

  group("Cove's scanner reads every form", () {
    testWidgets('the link form reads as its code: preview, then Join asks', (
      t,
    ) async {
      final script = JoinScript();
      await _pump(
        t,
        const V3JoinScreen(debugScanned: '$_origin/join#c=$kJoinCode'),
        script,
      );
      await t.pumpAndSettle();
      expect(script.calls, ['preview:$kJoinCode']);
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await t.tap(find.byKey(V3JoinScreen.joinKey));
      await t.pump();
      // The code join: the two words and the inviter's approval follow.
      expect(script.calls.last, 'joinCode:$kJoinCode');
    });

    testWidgets('cove://join#c=<code> (Open in Cove) reads the same', (
      t,
    ) async {
      final script = JoinScript();
      await _pump(t, const V3JoinScreen(inviteCode: kJoinCode), script);
      await t.pumpAndSettle();
      expect(script.calls, ['preview:$kJoinCode']);
    });

    testWidgets('the six digits', (t) async {
      final script = JoinScript();
      await _pump(t, const V3JoinScreen(debugScanned: kJoinCode), script);
      await t.pumpAndSettle();
      expect(script.calls, ['preview:$kJoinCode']);
    });

    for (final link in [
      'cove://join#$kLinkToken',
      '$_origin/join#$kLinkToken',
    ]) {
      testWidgets('the 7-day link: $link', (t) async {
        final script = JoinScript();
        await _pump(t, V3JoinScreen(debugScanned: link), script);
        await t.pumpAndSettle();
        // Looked up, not spent.
        expect(script.calls, ['previewLink']);
        expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      });
    }

    testWidgets('the old v2 payload', (t) async {
      final script = JoinScript();
      await _pump(
        t,
        V3JoinScreen(debugScanned: kJoinPayload.toQrString()),
        script,
      );
      await t.pumpAndSettle();
      expect(script.calls, isEmpty);
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await t.tap(find.byKey(V3JoinScreen.joinKey));
      await t.pump();
      expect(script.calls.last, 'joinQr');
    });

    testWidgets('an expired code from a scan says what a typed one says', (
      t,
    ) async {
      final script = JoinScript()..previewError = StateError(_wrong);
      await _pump(
        t,
        const V3JoinScreen(debugScanned: '$_origin/join#c=$kJoinCode'),
        script,
      );
      await t.pumpAndSettle();
      expect(find.text(_wrong), findsOneWidget);
      expect(script.calls.where((c) => c.startsWith('joinCode')), isEmpty);
      // The same words as the typed code.
      expect(joinProblemOf(StateError(_wrong)).kind, JoinProblem.badOrExpired);
    });

    testWidgets('a scanned code of the 10 seconds before joins on that code', (
      t,
    ) async {
      final script = JoinScript()..nextCodes.addAll(['482913', '615204']);
      await _pump(
        t,
        V3InviteScreen(payload: kJoinPayload, webOrigin: _origin),
        script,
      );
      final before = _qrData(t);
      await t.pump(const Duration(seconds: 10));
      await t.pump();
      expect(_qrData(t), isNot(before));
      final scanned = JoinScript();
      await _pump(t, V3JoinScreen(debugScanned: before), scanned);
      await t.pumpAndSettle();
      await t.tap(find.byKey(V3JoinScreen.joinKey));
      await t.pump();
      expect(scanned.calls, ['preview:482913', 'joinCode:482913']);
    });

    test(
      'the relay still takes the code of 10 seconds before (30 s life)',
      () async {
        final relay = InMemoryPairingRelay();
        final now = DateTime.now().toUtc();
        PairingCodeRecord row(String code, int age) => PairingCodeRecord(
          code: code,
          homeId: 'home_saba',
          inviterId: 'saba',
          expiresAt: now
              .subtract(Duration(seconds: age))
              .add(const Duration(seconds: 30)),
          status: 'open',
          createdAt: now.subtract(Duration(seconds: age)),
        );
        await relay.insertPairingCode(row('482913', 10));
        await relay.insertPairingCode(row('615204', 0));
        final code = InviteQr.codeFrom(Uri.parse('$_origin/join#c=482913'))!;
        final lookup = await relay.lookupPairingCode(
          code: code,
          callerUserId: 'ancy',
        );
        expect(lookup, isNotNull);
      },
    );
  });

  group('the web /join page with #c=<code>', () {
    tearDown(() => WebInviteLaunch.capture(Uri.parse('https://x.test/')));

    test('the launch address is read as a code, never as a token', () {
      WebInviteLaunch.capture(Uri.parse('https://x.test/join#c=$kJoinCode'));
      expect(WebInviteLaunch.current!.code, kJoinCode);
      expect(WebInviteLaunch.current!.token, isNull);
    });

    for (final size in const [Size(320, 568), Size(393, 852)]) {
      testWidgets(
        'Open in Cove and Get Cove at ${size.width.toInt()}, 200% text',
        (t) async {
          await _pump(
            t,
            V3InviteLandingPage(code: kJoinCode, onUseHere: () {}),
            JoinScript(),
            size: size,
            textScale: 2,
          );
          expect(t.takeException(), isNull);
          expect(find.text('Open in Cove'), findsOneWidget);
          expect(find.textContaining('Get Cove'), findsOneWidget);
          // The code is never shown on the page.
          expect(find.textContaining(kJoinCode), findsNothing);
          final page = t.widget<V3InviteLandingPage>(
            find.byType(V3InviteLandingPage),
          );
          expect(page.appLink, 'cove://join#c=$kJoinCode');
        },
      );
    }

    test('the landing page and the inbox make no network call', () {
      for (final f in [
        'lib/v3/joining/v3_invite_link_screens.dart',
        'lib/v3/joining/invite_link_inbox.dart',
      ]) {
        final src = File(f).readAsStringSync();
        expect(
          RegExp(
            r'package:http|Supabase|HttpClient|\.rpc\(|fetch\(',
          ).hasMatch(src),
          isFalse,
          reason: f,
        );
      }
    });
  });

  group('the Android App Link (manifest)', () {
    // The merge itself is checked by tool/check_app_links_manifest.sh (Gradle,
    // with no origin, an http origin and an https origin). This checks the
    // files it relies on.
    test('the main manifest has no https filter; cove://join stays', () {
      final main = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(main.contains('android:scheme="https"'), isFalse);
      expect(
        main.contains('android:scheme="cove" android:host="join"'),
        isTrue,
      );
    });

    test(
      'the https filter lives in its own manifest, host from the placeholder',
      () {
        final links = File(
          'android/app/src/appLinks/AndroidManifest.xml',
        ).readAsStringSync();
        expect(links, contains('android:autoVerify="true"'));
        expect(links, contains(r'android:host="${coveWebHost}"'));
        expect(links, contains('android:pathPrefix="/join"'));
      },
    );

    test(
      'Gradle adds it only for an https COVE_WEB_ORIGIN from dart-defines',
      () {
        final gradle = File('android/app/build.gradle.kts').readAsStringSync();
        expect(gradle, contains('findProperty("dart-defines")'));
        expect(gradle, contains('COVE_WEB_ORIGIN='));
        expect(gradle, contains('uri?.scheme == "https"'));
        expect(gradle, contains('if (coveWebHost != null)'));
        expect(gradle, contains('src/appLinks/AndroidManifest.xml'));
      },
    );
  });
}
