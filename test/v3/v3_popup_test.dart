// V3.14a: one pop-up surface, one confirm, and "Discard this?" (changes 49,
// 57, 59; Figma 692:19283).
import 'dart:async';

import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_button.dart';
import 'package:cove/v3/widgets/v3_discard_guard.dart';
import 'package:cove/v3/widgets/v3_popup.dart';
import 'package:cove/v3/widgets/v3_sheet.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> _pumpHost(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: V3ToastHost(
        autoDismiss: false,
        child: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    ),
  );
  return ctx;
}

const _rows = [
  V3ConfirmRow('Stops', '₹15,000 a month'),
  V3ConfirmRow('Stays in it', '₹1,80,000'),
];

Future<bool> _askStopSip(BuildContext ctx, {CoveToastEntry? undo}) =>
    V3ConfirmPopup.ask(
      ctx,
      question: 'Stop the monthly put-in?',
      title: 'Emergency fund',
      rows: _rows,
      line: 'The goal date moves out. Start it again any time.',
      yesLabel: 'Stop it',
      noLabel: 'Keep it',
      undoToast: undo,
    );

/// A plain form sheet guarded by [V3DiscardGuard].
class _Form extends StatefulWidget {
  const _Form();
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _guard = GlobalKey<V3DiscardGuardState>();
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => V3DiscardGuard(
    key: _guard,
    isChanged: () => _text.text.isNotEmpty,
    child: V3Sheet(
      onDismiss: () => _guard.currentState!.requestClose(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            key: const ValueKey('close'),
            onPressed: () => _guard.currentState!.requestClose(),
            child: const Text('Close'),
          ),
          TextField(key: const ValueKey('field'), controller: _text),
          TextButton(
            key: const ValueKey('chip'),
            onPressed: () {},
            child: const Text('A chip'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _openForm(WidgetTester tester, BuildContext ctx) async {
  unawaited(V3Sheet.show<void>(context: ctx, builder: (_) => const _Form()));
  await tester.pumpAndSettle();
  expect(find.byType(_Form), findsOneWidget);
}

void main() {
  setUp(V3Sheet.resetTestState);

  group('V3Popup surface', () {
    testWidgets('353 wide at 393, centred, radius 24, two shadows, ink dim at 42%', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      unawaited(V3Popup.show<void>(
        context: ctx,
        builder: (_) => const V3Popup(child: SizedBox(height: 120)),
      ));
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byKey(V3Popup.cardKey));
      expect(card.width, 353);
      expect(card.left, 20);
      expect(card.center.dy, closeTo(426, 1));
      // 24 above and below the content (Figma 692:19286).
      expect(card.height, 120 + 48);
      final deco = tester
          .widget<DecoratedBox>(find.byKey(V3Popup.cardKey))
          .decoration as ShapeDecoration;
      expect(deco.color, V3Colors.bg);
      expect(deco.shadows, V3Shadow.popup);
      expect(V3Shadow.popup.length, 2);
      expect(V3Shadow.popup[0].offset, const Offset(0, 2));
      expect(V3Shadow.popup[0].blurRadius, 6);
      expect(V3Shadow.popup[1].offset, const Offset(0, 20));
      expect(V3Shadow.popup[1].blurRadius, 48);
      expect(V3Radius.sheet, 24);
      final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
      expect(barrier.color, V3Colors.scrim);
      expect(V3Colors.scrim.a, closeTo(0.42, 0.005));
      expect(find.byKey(const ValueKey('v3_sheet_grabber')), findsNothing);
    });

    testWidgets('scales in from 96% and fades in over 260 ms', (tester) async {
      final ctx = await _pumpHost(tester);
      unawaited(V3Popup.show<void>(
        context: ctx,
        builder: (_) => const V3Popup(child: Text('Hi')),
      ));
      await tester.pump();
      final scale = find.ancestor(
        of: find.byKey(V3Popup.cardKey),
        matching: find.byType(ScaleTransition),
      );
      expect(tester.widget<ScaleTransition>(scale).scale.value, 0.96);
      await tester.pump(const Duration(milliseconds: 130));
      final mid = tester.widget<ScaleTransition>(scale).scale.value;
      expect(mid, greaterThan(0.96));
      expect(mid, lessThan(1));
      final fade = find.ancestor(
        of: find.byKey(V3Popup.cardKey),
        matching: find.byType(FadeTransition),
      );
      final opacity = tester.widget<FadeTransition>(fade.first).opacity.value;
      expect(opacity, greaterThan(0));
      expect(opacity, lessThan(1));
      await tester.pump(const Duration(milliseconds: 130));
      expect(tester.widget<ScaleTransition>(scale).scale.value, 1);
      expect(V3Motion.popup, const Duration(milliseconds: 260));
    });

    testWidgets('Reduce Motion gives a plain fade', (tester) async {
      final ctx = await _pumpHost(tester, reduceMotion: true);
      unawaited(V3Popup.show<void>(
        context: ctx,
        builder: (_) => const V3Popup(child: Text('Hi')),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.ancestor(
          of: find.byKey(V3Popup.cardKey),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      final fade = find.ancestor(
        of: find.byKey(V3Popup.cardKey),
        matching: find.byType(FadeTransition),
      );
      final opacity = tester.widget<FadeTransition>(fade.first).opacity.value;
      expect(opacity, greaterThan(0));
      expect(opacity, lessThan(1));
      await tester.pumpAndSettle();
      expect(find.text('Hi'), findsOneWidget);
    });

    testWidgets('a tap on the dim closes it the same as No', (tester) async {
      final ctx = await _pumpHost(tester);
      final res = _askStopSip(ctx);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(196, 40));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(await res, isFalse);
    });

    testWidgets('Android back closes it', (tester) async {
      final ctx = await _pumpHost(tester);
      final res = _askStopSip(ctx);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(await res, isFalse);
    });

    testWidgets('the keyboard lifts it', (tester) async {
      final ctx = await _pumpHost(tester);
      unawaited(V3Popup.show<void>(
        context: ctx,
        builder: (_) => const V3Popup(child: SizedBox(height: 200)),
      ));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byKey(V3Popup.cardKey));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byKey(V3Popup.cardKey));
      expect(after.center.dy, lessThan(before.center.dy));
      expect(after.bottom, lessThanOrEqualTo(852 - 300));
    });

    testWidgets('tracks itself: hasOpenModalSheet is true while it is open', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      expect(V3Sheet.hasOpenModalSheet, isFalse);
      unawaited(V3Popup.show<void>(
        context: ctx,
        builder: (_) => const V3Popup(child: Text('Hi')),
      ));
      await tester.pumpAndSettle();
      expect(V3Sheet.hasOpenModalSheet, isTrue);
      Navigator.of(ctx).pop();
      await tester.pumpAndSettle();
      expect(V3Sheet.hasOpenModalSheet, isFalse);
    });

    testWidgets('is a dialog named by its question; focus starts on Yes; the dim is no stop', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final ctx = await _pumpHost(tester);
      unawaited(_askStopSip(ctx));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byType(V3Popup)),
        matchesSemantics(
          label: 'Stop the monthly put-in?',
          scopesRoute: true,
          namesRoute: true,
        ),
      );
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.ancestor(
          of: find.byWidget(focused.widget),
          matching: find.byKey(V3ConfirmPopup.defaultYesKey),
        ),
        findsOneWidget,
      );
      // Enter on the focused Yes answers Yes.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      // The barrier carries no dismiss action for a screen reader.
      expect(V3PopupRoute<void>(
        builder: (_) => const SizedBox(),
        dismissible: true,
        label: 'x',
        reduceMotion: false,
      ).semanticsDismissible, isFalse);
      semantics.dispose();
    });

    testWidgets('200% text on 320 x 568: the card scrolls, nothing is cut', (
      tester,
    ) async {
      final ctx = await _pumpHost(
        tester,
        size: const Size(320, 568),
        textScale: 2,
      );
      unawaited(V3ConfirmPopup.ask(
        ctx,
        question: 'Delete everything?',
        title: 'Every spend, bill, plan and document',
        rows: _rows,
        line: 'For both of you, on both phones. This can’t be undone.',
        yesLabel: 'Delete everything',
        noLabel: 'Keep it all',
        requireTyped: 'DELETE',
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byKey(V3Popup.cardKey));
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(568));
      expect(card.width, 280);
      final no = find.byKey(V3ConfirmPopup.defaultNoKey);
      await tester.scrollUntilVisible(
        no,
        100,
        scrollable: find.descendant(
          of: find.byKey(V3Popup.cardKey),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(tester.getSize(no).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(no).width, greaterThanOrEqualTo(44));
    });
  });

  group('V3ConfirmPopup', () {
    testWidgets('without rows: caps question, name, line, Yes and No side by side', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      final res = V3DiscardPopup.ask(ctx);
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      expect(find.text('Your changes'), findsOneWidget);
      expect(find.text('What you typed goes. Nothing is saved.'), findsWidgets);
      final yes = tester.getRect(find.byKey(V3DiscardPopup.discardButtonKey));
      final no = tester.getRect(find.byKey(V3DiscardPopup.keepButtonKey));
      // Ahem in tests may wrap a label; the gap is what is fixed.
      expect(no.left - yes.right, 10);
      expect(yes.height, greaterThanOrEqualTo(54));
      // 8 under the question, 10 under the title (change 57).
      final q = tester.getRect(find.text('DISCARD THIS?'));
      final t = tester.getRect(find.text('Your changes'));
      expect(t.top - q.bottom, 8);
      expect(find.byType(V3ConfirmRow), findsNothing);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(await res, isTrue);
    });

    testWidgets('with rows: two quiet rows with a hairline under each', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      final res = _askStopSip(ctx);
      await tester.pumpAndSettle();
      expect(find.text('STOP THE MONTHLY PUT-IN?'), findsOneWidget);
      expect(find.text('Stops'), findsOneWidget);
      expect(find.text('Stays in it'), findsOneWidget);
      final rowBoxes = find.descendant(
        of: find.byType(V3ConfirmPopup),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).border is Border,
        ),
      );
      expect(rowBoxes, findsNWidgets(2));
      await tester.tap(find.byKey(V3ConfirmPopup.defaultNoKey));
      await tester.pumpAndSettle();
      expect(await res, isFalse);
    });

    testWidgets('requireTyped: Yes stays at 40% until DELETE is typed', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      final res = V3ConfirmPopup.ask(
        ctx,
        question: 'Delete everything?',
        title: 'Every spend, bill, plan and document',
        line: 'For both of you, on both phones. This can’t be undone.',
        yesLabel: 'Delete everything',
        noLabel: 'Keep it all',
        requireTyped: 'DELETE',
      );
      await tester.pumpAndSettle();
      V3Button yes() =>
          tester.widget<V3Button>(find.byKey(V3ConfirmPopup.defaultYesKey));
      expect(yes().onPressed, isNull);
      expect(yes().disabledOpacity, 0.4);
      expect(find.text('TYPE DELETE TO CONFIRM'), findsOneWidget);
      await tester.enterText(find.byKey(V3ConfirmPopup.defaultTypedKey), 'delet');
      await tester.pump();
      expect(yes().onPressed, isNull);
      await tester.enterText(find.byKey(V3ConfirmPopup.defaultTypedKey), 'delete');
      await tester.pump();
      expect(yes().onPressed, isNotNull);
      await tester.tap(find.byKey(V3ConfirmPopup.defaultYesKey));
      await tester.pumpAndSettle();
      expect(await res, isTrue);
    });

    testWidgets('undoToast: Yes shows the toast with Undo; No shows none', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      var undone = false;
      final entry = CoveToastEntry(
        message: 'Monthly put-in stopped',
        onUndo: () => undone = true,
      );
      final no = _askStopSip(ctx, undo: entry);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ConfirmPopup.defaultNoKey));
      await tester.pumpAndSettle();
      expect(await no, isFalse);
      expect(find.text('Monthly put-in stopped'), findsNothing);

      final yes = _askStopSip(ctx, undo: entry);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ConfirmPopup.defaultYesKey));
      await tester.pumpAndSettle();
      expect(await yes, isTrue);
      expect(find.text('Monthly put-in stopped'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undone, isTrue);
    });
  });

  group('Discard this? (V3DiscardGuard)', () {
    testWidgets('an untouched form closes silently', (tester) async {
      final ctx = await _pumpHost(tester);
      await _openForm(tester, ctx);
      await tester.tap(find.byKey(const ValueKey('close')));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(find.byType(_Form), findsNothing);
    });

    testWidgets('a tap inside asks; Keep editing keeps the form', (tester) async {
      final ctx = await _pumpHost(tester);
      await _openForm(tester, ctx);
      await tester.tap(find.byKey(const ValueKey('chip')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('close')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(find.byType(_Form), findsOneWidget);
    });

    testWidgets('typed text asks; Discard closes the form', (tester) async {
      final ctx = await _pumpHost(tester);
      await _openForm(tester, ctx);
      await tester.enterText(find.byKey(const ValueKey('field')), '620');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('close')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(_Form), findsNothing);
    });

    testWidgets('a tap on the dim and Android back ask too', (tester) async {
      final ctx = await _pumpHost(tester);
      await _openForm(tester, ctx);
      // Untouched: the dim closes it.
      await tester.tapAt(const Offset(196, 20));
      await tester.pumpAndSettle();
      expect(find.byType(_Form), findsNothing);

      await _openForm(tester, ctx);
      await tester.tap(find.byKey(const ValueKey('chip')));
      await tester.pump();
      await tester.tapAt(const Offset(196, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(_Form), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(_Form), findsNothing);
    });

    testWidgets('the grabber tap that closes is not itself a change', (
      tester,
    ) async {
      final ctx = await _pumpHost(tester);
      await _openForm(tester, ctx);
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(find.byType(_Form), findsNothing);
    });
  });
}
