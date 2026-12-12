// V3.20b: Invite your partner (692:47890; changes 11, 13, 41, 50, 58, 60).
// The page on the 4-column grid, both ways, Share, Copy and Later, 200%
// text at 320 by 568, every caller opening the one page, and the name-free
// copy guard (no "Nest", no "Bring <name> in", no he or she for the partner).
import 'dart:io';

import 'package:cove/features/home/home_controller.dart'
    show homeControllerProvider;
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/home/v3_home_actions.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import 'joining_harness.dart';

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => 'home_saba';
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  JoinScript? script,
  Size size = const Size(393, 852),
  double textScale = 1,
  List<Override> extra = const [],
  bool push = true,
  bool joining = true,
}) async {
  final js = script ?? JoinScript();
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...extra,
        if (joining)
          ...joiningOverrides(js)
        else
          homeControllerProvider.overrideWith(
            (ref) => FakeHomeController(ref, js),
          ),
        activeHomeIdProvider.overrideWith(_Home.new),
      ],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: push
            ? Builder(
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
              )
            : page,
      ),
    ),
  );
  if (push) {
    await tester.tap(find.text('open'));
  }
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
}

Finder _inline(String text) => find.byWidgetPredicate(
  (w) => w is V3InlineMonoText && w.text == text,
);

const _togetherLine =
    'Your partner scans the QR, or types the 6 digits on their phone.';
const _apartLine =
    'Your partner taps it and joins from anywhere. Works once, for 7 days.';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  group('the page (692:47890)', () {
    testWidgets('the words, name-free, and the sizes the frame sets', (
      tester,
    ) async {
      await _pump(
        tester,
        V3InviteScreen(payload: kJoinPayload),
        size: const Size(393, 1100),
      );
      expect(find.text('YOUR PARTNER'), findsOneWidget);
      expect(find.text('Invite your partner'), findsOneWidget);
      expect(
        find.text('Cove works best with both of you. Two ways in.'),
        findsOneWidget,
      );
      expect(find.text('01'), findsOneWidget);
      expect(find.text('Together? Scan the QR or type the code'), findsOneWidget);
      expect(_inline(_togetherLine), findsOneWidget);
      expect(_inline('A new code every 10 seconds.'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      expect(find.text('Apart? Send the link'), findsOneWidget);
      expect(_inline(_apartLine), findsOneWidget);
      expect(find.text('Share the link'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      // Name-free: the partner in the harness is Ancy; it never shows.
      expect(find.textContaining('Ancy'), findsNothing);
      expect(find.textContaining('Bring'), findsNothing);
      expect(find.textContaining('Nest'), findsNothing);

      double size(Key k) => tester.widget<Text>(find.byKey(k)).style!.fontSize!;
      expect(size(V3InviteScreen.labelKey), 12);
      expect(size(V3InviteScreen.titleKey), 34);
      expect(size(V3InviteScreen.lineKey), 16);
      final wayTitle = tester
          .widget<Text>(find.text('Apart? Send the link'))
          .style!;
      expect(wayTitle.fontSize, 20);
      expect(wayTitle.fontSize! * wayTitle.height!, closeTo(24, 0.01));
      expect(tester.widget<Text>(find.text('01')).style!.fontSize, 15);
      expect(tester.widget<Text>(find.text('01')).style!.fontFamily,
          'SpaceMonoCove');
      expect(
        tester.widget<V3InlineMonoText>(_inline(_apartLine)).proseStyle.fontSize,
        14,
      );
      // The line under the title is one line at 393.
      expect(tester.getSize(find.byKey(V3InviteScreen.lineKey)).height,
          lessThan(20));
    });

    testWidgets('the grid: rules, columns and gaps from the render', (
      tester,
    ) async {
      await _pump(
        tester,
        V3InviteScreen(payload: kJoinPayload),
        size: const Size(393, 1100),
      );
      Rect r(Finder f) => tester.getRect(f);
      final line = r(find.byKey(V3InviteScreen.lineKey));
      final way1 = r(find.byKey(V3InviteScreen.wayTogetherKey));
      final way2 = r(find.byKey(V3InviteScreen.wayApartKey));
      // Left-aligned on the 20 margin; 01 and 02 hang in column 1.
      expect(r(find.byKey(V3InviteScreen.labelKey)).left, 20);
      expect(r(find.text('01')).left, 20);
      expect(r(find.text('02')).left, 20);
      // Column 2 starts 79 + 12 in.
      expect(r(find.text('Apart? Send the link')).left, 111);
      expect(r(find.byKey(V3InviteScreen.qrKey)).left, 111);
      // The first rule 36 under the line; 32 between the ways.
      expect(way1.top - line.bottom, 36);
      expect(way2.top - way1.bottom, 32);
      // Each rule 14 above its content (1 px rule).
      expect(r(find.text('Apart? Send the link')).top - way2.top, 1 + 14);
      // QR 168, 20 under the line; the code 24 under it; the note 4 under.
      final qr = r(find.byKey(V3InviteScreen.qrKey));
      expect(qr.size, const Size(168, 168));
      expect(qr.top - r(_inline(_togetherLine)).bottom, 20);
      final code = r(find.byKey(V3InviteScreen.codeKey));
      expect(code.top - qr.bottom, 24);
      expect(
        r(_inline('A new code every 10 seconds.')).top - code.bottom,
        4,
      );
      // The link row: 6 above, 8 below, over a 0.6 mid line.
      final row = tester.widget<DecoratedBox>(
        find.byKey(V3InviteScreen.linkRowKey),
      );
      final border = (row.decoration as BoxDecoration).border! as Border;
      expect(border.bottom.width, 0.6);
      expect(border.bottom.color, const Color(0xFF9A9A96));
      final link = r(find.byKey(V3InviteScreen.linkTextKey));
      final rowRect = r(find.byKey(V3InviteScreen.linkRowKey));
      expect(link.top - rowRect.top, 6);
      expect(rowRect.bottom - link.bottom, 8);
      // The copy icon is 18, alone, on the right edge.
      final icon = find.byWidgetPredicate(
        (w) => w is V3Icon && w.icon == V3IconKey.copy,
      );
      expect(tester.getSize(icon), const Size(18, 18));
      expect(r(icon).right, 373);
      // Share: burnt, full width.
      final share = r(find.byKey(V3InviteScreen.shareLinkKey));
      expect(share.width, 353);
      // Later sits centred under it.
      expect(r(find.byKey(V3InviteScreen.doneKey)).center.dx, 196.5);
    });

    testWidgets('the QR is the usual square-module QR in ink, no logo', (
      tester,
    ) async {
      await _pump(tester, V3InviteScreen(payload: kJoinPayload));
      final qr = tester.widget<QrImageView>(
        find.byKey(V3InviteScreen.qrKey),
      );
      expect(qr.embeddedImage, isNull);
      expect(qr.eyeStyle.eyeShape, QrEyeShape.square);
      expect(qr.dataModuleStyle.dataModuleShape, QrDataModuleShape.square);
      expect(qr.eyeStyle.color, const Color(0xFF111111));
    });

    testWidgets('the code reads as digits', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload));
      // V3.20c: read once, with what it does.
      expect(
        find.bySemanticsLabel('Code 4 8 2 9 1 3, changes every 10 seconds'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('before a link is made the row shows the address with no '
        'token', (tester) async {
      await _pump(tester, V3InviteScreen(payload: kJoinPayload));
      expect(find.text(InviteLink.shortHead()), findsOneWidget);
    });
  });

  group('Share, Copy and Later', () {
    testWidgets('Copy (the icon alone, "Copy the link") copies and says '
        '"Link copied"', (tester) async {
      String? clip;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clip = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      final handle = tester.ensureSemantics();
      final script = JoinScript();
      await _pump(tester, V3InviteScreen(payload: kJoinPayload), script: script);
      expect(find.bySemanticsLabel('Copy the link'), findsOneWidget);
      expect(find.text('Copy'), findsNothing);
      await _tapVisible(tester, V3InviteScreen.copyLinkKey);
      await tester.pump();
      await tester.pump();
      expect(clip, InviteLink.urlFor(kLinkToken));
      expect(find.text('Link copied'), findsOneWidget);
      expect(find.text(InviteLink.shortFor(kLinkToken)), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      handle.dispose();
    });

    testWidgets('Share opens the share sheet with the link', (tester) async {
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
      await _pump(tester, V3InviteScreen(payload: kJoinPayload));
      await _tapVisible(tester, V3InviteScreen.shareLinkKey);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(shared, [InviteLink.urlFor(kLinkToken)]);
    });

    testWidgets('Later goes back from anywhere', (tester) async {
      await _pump(tester, V3InviteScreen(payload: kJoinPayload));
      await _tapVisible(tester, V3InviteScreen.doneKey);
      await tester.pumpAndSettle();
      expect(find.byType(V3InviteScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets("Later from sign-up runs its onDone (Home's day one)", (
      tester,
    ) async {
      var done = 0;
      await _pump(
        tester,
        V3InviteScreen(payload: kJoinPayload, onDone: () => done++),
      );
      await _tapVisible(tester, V3InviteScreen.doneKey);
      await tester.pumpAndSettle();
      expect(done, 1);
    });
  });

  group('200% text on 320 by 568', () {
    testWidgets('scrolls, the QR keeps 168, the link never clips the icon', (
      tester,
    ) async {
      await _pump(
        tester,
        V3InviteScreen(payload: kJoinPayload),
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(V3InviteScreen.qrKey)),
          const Size(168, 168));
      await _tapVisible(tester, V3InviteScreen.copyLinkKey);
      await tester.pump();
      await tester.pump();
      final icon = tester.getRect(find.byWidgetPredicate(
        (w) => w is V3Icon && w.icon == V3IconKey.copy,
      ));
      expect(icon.right, lessThanOrEqualTo(300));
      expect(icon.width, 18);
      final link = tester.getRect(find.byKey(V3InviteScreen.linkTextKey));
      expect(link.right, lessThanOrEqualTo(icon.left));
      // Let "Link copied" go first; it sits over the bottom.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Link copied'), findsNothing);
      await tester.ensureVisible(find.byKey(V3InviteScreen.doneKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3InviteScreen.doneKey).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('one screen: every caller opens it', () {
    testWidgets("Home's day one and Pair a new phone open the invite page", (
      tester,
    ) async {
      for (final open in [openV3PairingInvite, openV3PairNewPhoneSheet]) {
        await _pump(
          tester,
          Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => open(context, ref),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
          push: false,
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(find.byType(V3InviteScreen), findsOneWidget);
        expect(find.text('Invite your partner'), findsOneWidget);
      }
    });

    // V3.20e: "Pair a new phone" left Profile; More settings › Pair a
    // device opens the same page.
    for (final row in [V3ProfileRow.home]) {
      testWidgets("Profile's ${row.name} row opens the invite page", (
        tester,
      ) async {
        await _pump(
          tester,
          const V3ToastHost(autoDismiss: false, child: V3ProfilePage()),
          extra: profileOverrides(),
          size: const Size(393, 2400),
          push: false,
          joining: false,
        );
        await _tapVisible(tester, V3ProfilePage.rowKey(row));
        await tester.pumpAndSettle();
        expect(find.byType(V3InviteScreen), findsOneWidget);
      });
    }

    testWidgets('More settings › Pair a device opens the invite page', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3ToastHost(autoDismiss: false, child: V3MoreSettingsPage()),
        extra: profileOverrides(),
        size: const Size(393, 2400),
        push: false,
        joining: false,
      );
      await _tapVisible(
        tester,
        V3MoreSettingsPage.rowKey(V3MoreSettingsRow.pairDevice),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V3InviteScreen), findsOneWidget);
    });
  });

  group('name-free copy guard (changes 11, 13, 41)', () {
    // Strings in lib/ that must not come back. "Bring in what you have"
    // (Savings) and "Bring back" (To-do) are not about the partner.
    final banned = <RegExp>[
      RegExp(r'\bNest\b'),
      RegExp(r'THE NEST'),
      RegExp(r'Bring (your partner|\$\w+|\$\{[^}]*\}|[A-Z][a-z]+) in\b'),
      RegExp(r'\b([Hh]e|[Ss]he|[Hh]er|[Hh]is|[Hh]im|[Hh]ers)\b'),
    ];
    final stringLit = RegExp(
      "'(?:[^'\\\\\\n]|\\\\.)*'" '|"(?:[^"\\\\\\n]|\\\\.)*"',
    );

    test('no string in lib/ names The Nest, brings a name in, or uses a '
        'pronoun for the partner', () {
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('.g.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trimLeft();
          if (line.startsWith('//') || line.startsWith('import ') ||
              line.startsWith('export ') || line.startsWith('part ')) {
            continue;
          }
          final code = line.split(RegExp(r'\s//\s')).first;
          for (final m in stringLit.allMatches(code)) {
            final s = m.group(0)!;
            for (final b in banned) {
              if (b.hasMatch(s)) hits.add('${f.path}:${i + 1}: $s');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });
}
