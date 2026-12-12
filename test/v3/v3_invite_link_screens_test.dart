// V3.10h: the invite link on screen. Saba's invite page (Share the link,
// Copy link, cancel, a new link, the request through the link), Ancy's
// phone opening a link (valid, used, expired, cancelled, unknown, no
// connection), a phone already in a home, signed out, the web landing page,
// the router, 200% text at 320 wide, and the screen reader.
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/auth/auth_gate.dart' show InviteLinkRouter;
import 'package:cove/sync/db/app_database.dart' show LocalHome;
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/joining/invite_link_inbox.dart';
import 'package:cove/v3/joining/v3_invite_link_screens.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/widgets/v3_keypad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const ValueKey<String> _firstKey = ValueKey<String>('first_route');

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  JoinScript script, {
  Size size = const Size(393, 852),
  double textScale = 1,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [...joiningOverrides(script), ...extra],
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
  await tester.pumpAndSettle();
}

String? _clipboard;

void _mockClipboard() {
  _clipboard = null;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          _clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
}

const Size _tall = Size(393, 1400);

const _usedWords = 'This link was already used';
const _expiredWords = 'This link has expired';
const _cancelledWords = 'This link was cancelled';
const _unknownWords = 'This link does not work';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    _mockClipboard();
  });

  group("Saba's invite page (486:35379)", () {
    testWidgets('the frame lines (692:47890): two ways, name-free, the '
        'link 7 days and once', (tester) async {
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), JoinScript());
      expect(find.text('YOUR PARTNER'), findsOneWidget);
      expect(find.text('Invite your partner'), findsOneWidget);
      expect(
        find.text('Cove works best with both of you. Two ways in.'),
        findsOneWidget,
      );
      expect(find.textContaining('Ancy'), findsNothing);
      expect(find.text('Share the link'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      expect(find.bySemanticsLabel('Copy the link'), findsOneWidget);
      // The code and QR as before.
      expect(find.byKey(V3InviteScreen.qrKey), findsOneWidget);
      expect(find.text('482 913'), findsOneWidget);
    });

    testWidgets('Copy link makes one link and copies the whole link', (
      tester,
    ) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      expect(script.calls.where((c) => c == 'createLink'), isEmpty);
      await tester.tap(find.byKey(V3InviteScreen.copyLinkKey));
      await tester.pump();
      expect(script.calls.where((c) => c == 'createLink'), hasLength(1));
      expect(_clipboard, InviteLink.urlFor(kLinkToken));
      expect(find.text('Link copied'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.linkTextKey), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      // The same link again, not a new one.
      await tester.tap(find.byKey(V3InviteScreen.copyLinkKey));
      await tester.pump();
      expect(script.calls.where((c) => c == 'createLink'), hasLength(1));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Share the link opens the share sheet with the link only', (
      tester,
    ) async {
      final shared = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('cove/share'), (
            call,
          ) async {
            shared.add(call.arguments);
            return true;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('cove/share'), null),
      );
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      await tester.tap(find.byKey(V3InviteScreen.shareLinkKey));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(script.calls, contains('createLink'));
      expect(shared, [InviteLink.urlFor(kLinkToken)]);
      expect(_clipboard, isNull);
    });

    testWidgets('Cancel the link ends it and says so', (tester) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      await tester.tap(find.byKey(V3InviteScreen.copyLinkKey));
      await tester.pump();
      script.linkRows.add(linkRow());
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(V3InviteScreen.cancelLinkKey));
      await tester.pump();
      expect(script.calls, contains('cancelLink'));
      expect(find.text('Link cancelled. It no longer works.'), findsOneWidget);
      // The row goes back to the address with no token.
      expect(find.text(InviteLink.shortHead()), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a link made earlier still works: said, with Cancel', (
      tester,
    ) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      script.linkRows.add(linkRow());
      await tester.pump();
      await tester.pump();
      expect(
        find.text('A link you made earlier still works. A new link ends it.'),
        findsOneWidget,
      );
      expect(find.byKey(V3InviteScreen.cancelLinkKey), findsOneWidget);
    });

    testWidgets('a request through the link shows the two words here; '
        'Let them in approves it', (tester) async {
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      script.linkRows.add(linkRow(status: 'used', redeemedCode: kLinkCode));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'The link was opened. When your partner asks to join, the two words show here.',
        ),
        findsOneWidget,
      );
      script.linkRequests.add([joinRequest().copyWith(code: kLinkCode)]);
      await tester.pumpAndSettle();
      expect(find.text('Ancy is joining'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.wordsKey), findsOneWidget);
      await tester.tap(find.byKey(V3InviteScreen.letInKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('approve:req_1'));
      expect(find.text('Ancy is in'), findsOneWidget);
    });

    testWidgets('no connection while making a link: the plain line', (
      tester,
    ) async {
      final script = JoinScript()
        ..linkCreateError = const SocketException('Failed host lookup');
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      await tester.tap(find.byKey(V3InviteScreen.copyLinkKey));
      await tester.pump();
      expect(find.text(kJoinNoConnectionForTest), findsOneWidget);
      expect(_clipboard, isNull);
    });
  });

  group("Ancy's phone opens the link", () {
    testWidgets('valid: who invited, then Join spends the link and runs the '
        'code join (waiting for the words), then into the home', (
      tester,
    ) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      expect(script.calls, ['previewLink']);
      expect(find.text('SABA INVITED YOU'), findsOneWidget);
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pump();
      expect(script.calls, ['previewLink', 'redeemLink', 'joinCode:$kLinkCode']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      script.approval.complete();
      await tester.pumpAndSettle();
      // Into the home, with the joiner's About you on top (V3.20d).
      expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
      expect(find.byKey(V3JoinScreen.pageKey), findsNothing);
    });

    testWidgets('Not now: back, and the link is not spent', (tester) async {
      final script = JoinScript();
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      await tester.tap(find.byKey(V3JoinScreen.notNowKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_firstKey), findsOneWidget);
      expect(script.calls, ['previewLink']);
    });

    for (final (state, title) in const [
      (InviteLinkState.used, _usedWords),
      (InviteLinkState.expired, _expiredWords),
      (InviteLinkState.cancelled, _cancelledWords),
      (InviteLinkState.unknown, _unknownWords),
    ]) {
      testWidgets('${state.name}: says so, and offers the code', (
        tester,
      ) async {
        final script = JoinScript()
          ..linkPreviewError = InviteLinkException(state);
        await _pump(
          tester,
          const V3JoinScreen(inviteToken: kLinkToken),
          script,
        );
        expect(find.byKey(V3JoinScreen.linkStateKey), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(find.text(InviteLinkWords.of(state).line), findsOneWidget);
        expect(script.calls, ['previewLink']);
        await tester.tap(find.byKey(V3JoinScreen.linkCodeKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3JoinScreen.typeCodePageKey), findsOneWidget);
        // And the code joins (V3.20c: Join on Type the code asks at once).
        for (final d in kJoinCode.split('')) {
          await tester.tap(find.byKey(V3Keypad.digitKey(int.parse(d))));
          await tester.pump();
        }
        await tester.tap(find.byKey(V3JoinScreen.continueKey));
        await tester.pump();
        expect(script.calls, contains('joinCode:$kJoinCode'));
      });
    }

    testWidgets('used between opening and Join: the used screen', (
      tester,
    ) async {
      final script = JoinScript()
        ..linkRedeemError = const InviteLinkException(InviteLinkState.used);
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pumpAndSettle();
      expect(find.text(_usedWords), findsOneWidget);
      expect(script.calls.where((c) => c.startsWith('joinCode')), isEmpty);
    });

    testWidgets('no connection: the plain line, and Try again', (
      tester,
    ) async {
      final script = JoinScript()
        ..linkPreviewError = const SocketException('Failed host lookup');
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      expect(find.text(kJoinNoConnectionForTest), findsOneWidget);
      script.linkPreviewError = null;
      await tester.tap(find.byKey(V3JoinScreen.linkRetryKey));
      await tester.pumpAndSettle();
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
    });

    testWidgets('declined after the link: back to the code with the reason', (
      tester,
    ) async {
      final script = JoinScript()
        ..joinError = StateError('Join request was declined by the home owner.');
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      await tester.tap(find.byKey(V3JoinScreen.joinKey));
      await tester.pumpAndSettle();
      expect(
        find.text('Join request was declined by the home owner.'),
        findsOneWidget,
      );
      expect(find.byKey(V3JoinScreen.typeCodePageKey), findsOneWidget);
    });
  });

  group('other states', () {
    testWidgets('a phone already in a home: says so; nothing is looked up', (
      tester,
    ) async {
      final script = JoinScript();
      await _pump(tester, const V3InviteAlreadyHomeScreen(), script);
      expect(find.text('This phone is already in a home'), findsOneWidget);
      expect(script.calls, isEmpty);
      await tester.tap(find.byKey(V3InviteAlreadyHomeScreen.doneKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_firstKey), findsOneWidget);
    });

    testWidgets('signed out: Sign in opens the sign-in; Not now drops the link',
        (tester) async {
      final script = JoinScript();
      late ProviderContainer container;
      await _pump(
        tester,
        Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return const V3InviteSignedOutScreen();
          },
        ),
        script,
      );
      expect(find.text('Sign in to join'), findsOneWidget);
      container.read(pendingInviteTokenProvider.notifier).set(kLinkToken);
      await tester.tap(find.byKey(V3InviteSignedOutScreen.notNowKey));
      await tester.pump();
      expect(container.read(pendingInviteTokenProvider), isNull);
    });

    testWidgets('the web landing page: Open in Cove, Get Cove, the code on a '
        'computer; it never looks the link up', (tester) async {
      final script = JoinScript();
      var here = false;
      await _pump(
        tester,
        V3InviteLandingPage(token: kLinkToken, onUseHere: () => here = true),
        script,
      );
      expect(find.text('You have an invite'), findsOneWidget);
      expect(find.text('Open in Cove'), findsOneWidget);
      expect(find.textContaining('Get Cove'), findsOneWidget);
      expect(find.textContaining('6-digit code'), findsOneWidget);
      await tester.tap(find.byKey(V3InviteLandingPage.webKey));
      expect(here, isTrue);
      expect(script.calls, isEmpty);
    });

    test('the web build reads /join#token once at start', () {
      WebInviteLaunch.capture(Uri.parse('https://x.test/join#$kLinkToken'));
      expect(WebInviteLaunch.current!.token, kLinkToken);
    });
  });

  group('the router (Cove opened with a link)', () {
    Future<ProviderContainer> pumpRouter(
      WidgetTester tester,
      List<LocalHome> homes,
    ) async {
      await loadV3GoldenAssets(tester);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...joiningOverrides(JoinScript()),
            authProvider.overrideWith(_SignedIn.new),
            userHomesProvider.overrideWith((ref) => Stream.value(homes)),
          ],
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            home: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const InviteLinkRouter(
                  child: Scaffold(key: _firstKey),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container.read(pendingInviteTokenProvider.notifier).set(kLinkToken);
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('no home yet: the join opens with the link', (tester) async {
      final c = await pumpRouter(tester, const []);
      expect(find.byType(V3JoinScreen), findsOneWidget);
      expect(find.text('SABA INVITED YOU'), findsOneWidget);
      expect(c.read(pendingInviteTokenProvider), isNull);
    });

    testWidgets('already in a home: says so, home untouched', (tester) async {
      final c = await pumpRouter(tester, [
        LocalHome(
          id: 'home_mine',
          name: 'Mine',
          currency: 'INR',
          createdAt: DateTime.utc(2026),
          createdBy: 'ancy',
        ),
      ]);
      expect(find.byType(V3InviteAlreadyHomeScreen), findsOneWidget);
      expect(find.byType(V3JoinScreen), findsNothing);
      expect(c.read(pendingInviteTokenProvider), isNull);
    });
  });

  group('200% text at 320 wide, and the screen reader', () {
    final screens = <String, (Widget, JoinScript Function())>{
      'invite': (V3InviteScreen(payload: kJoinPayload), JoinScript.new),
      'used': (
        const V3JoinScreen(inviteToken: kLinkToken),
        () => JoinScript()
          ..linkPreviewError = const InviteLinkException(InviteLinkState.used),
      ),
      'expired': (
        const V3JoinScreen(inviteToken: kLinkToken),
        () => JoinScript()
          ..linkPreviewError =
              const InviteLinkException(InviteLinkState.expired),
      ),
      'no connection': (
        const V3JoinScreen(inviteToken: kLinkToken),
        () => JoinScript()
          ..linkPreviewError = const SocketException('Failed host lookup'),
      ),
      'already home': (const V3InviteAlreadyHomeScreen(), JoinScript.new),
      'signed out': (const V3InviteSignedOutScreen(), JoinScript.new),
      'landing': (
        V3InviteLandingPage(token: kLinkToken, onUseHere: () {}),
        JoinScript.new,
      ),
    };
    for (final e in screens.entries) {
      testWidgets('${e.key} at 2x, 320 wide: nothing cut or overflowing', (
        tester,
      ) async {
        await _pump(
          tester,
          e.value.$1,
          e.value.$2(),
          size: const Size(320, 568),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the link is read as "Invite link ready", never the token', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script, size: _tall);
      await tester.tap(find.byKey(V3InviteScreen.copyLinkKey));
      await tester.pump();
      final labels = <String>[];
      void walk(SemanticsNode n) {
        labels.add(n.label);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          walk(c);
        }
      }

      // ignore: deprecated_member_use
      walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
      expect(labels.any((l) => l.contains('Invite link ready')), isTrue);
      expect(labels.any((l) => l.contains(kLinkToken.substring(0, 4))), isFalse);
      int at(String s) => labels.indexWhere((l) => l.contains(s));
      // Title, way 01, way 02 (link, Copy the link), then Share and Later.
      expect(at('Invite your partner'), lessThan(at('Together?')));
      expect(at('Together?'), lessThan(at('Invite link ready')));
      expect(at('Invite link ready'), lessThan(at('Copy the link')));
      expect(at('Copy the link'), lessThan(at('Share the link')));
      expect(at('Share the link'), lessThan(at('Later')));
      await tester.pump(const Duration(seconds: 3));
      handle.dispose();
    });

    testWidgets('a link state reads title, line, then the buttons', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final script = JoinScript()
        ..linkPreviewError = const InviteLinkException(InviteLinkState.used);
      await _pump(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
        script,
      );
      final labels = <String>[];
      void walk(SemanticsNode n) {
        if (n.label.isNotEmpty) labels.add(n.label);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          walk(c);
        }
      }

      // ignore: deprecated_member_use
      walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
      int at(String s) => labels.indexWhere((l) => l.contains(s));
      expect(at(_usedWords), greaterThanOrEqualTo(0));
      expect(at(_usedWords), lessThan(at('A link works once')));
      expect(at('A link works once'), lessThan(at('Enter 6-digit code')));
      expect(at('Enter 6-digit code'), lessThan(at('Not now')));
      handle.dispose();
    });
  });
}

/// The joining line for no connection (join_problem.dart).
const String kJoinNoConnectionForTest =
    "Can't reach Cove. Check your connection and try again.";

class _SignedIn extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData(
    CoveUser(id: 'ancy', email: 'a@cove.local', displayName: 'Ancy'),
  );
  @override
  Future<void> signInWithGoogle() async {}
  @override
  void signInWithDemoUser([String name = '', String email = '']) {}
  @override
  Future<void> signOut() async {}
}
