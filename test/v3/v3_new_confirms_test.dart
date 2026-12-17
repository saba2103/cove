// V3.14b (change 49, change 57): the twelve confirms carry the words of their
// frames; Yes does it, No and the dim do nothing; Delete everything stays at
// 40% until DELETE is typed; the NO-FRAME Delete confirms share one shape.
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe;
import 'package:cove/v3/accounts/v3_account_pickers.dart';
import 'package:cove/v3/bills/v3_bill_pickers.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart' show CommitmentKind;
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/savings/v3_saving_pickers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _dim = Offset(4, 4);

Future<List<Object?>> _host(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open, {
  Size size = const Size(393, 852),
}) async {
  final results = <Object?>[];
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async => results.add(await open(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return results;
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The confirm opens as a pop-up with [words] (prose or rich text); No and a
/// tap on the dim answer false; Yes answers true.
Future<void> _expectConfirm(
  WidgetTester tester, {
  required Future<bool> Function(BuildContext context) show,
  required List<String> words,
  required Key yesKey,
  required Key noKey,
}) async {
  final results = await _host(tester, show);
  await _open(tester);
  expect(find.byType(V3ConfirmPopup), findsOneWidget);
  expect(find.byType(V3Sheet), findsNothing);
  for (final w in words) {
    expect(find.text(w, findRichText: true), findsOneWidget, reason: w);
  }
  await tester.tap(find.byKey(noKey));
  await tester.pumpAndSettle();
  expect(find.byType(V3Popup), findsNothing);
  await _open(tester);
  await tester.tapAt(_dim);
  await tester.pumpAndSettle();
  expect(find.byType(V3Popup), findsNothing);
  await _open(tester);
  await tester.tap(find.byKey(yesKey));
  await tester.pumpAndSettle();
  expect(results, [false, false, true]);
}

void main() {
  group('The confirms of change 49 carry their frame words', () {
    testWidgets('Stop this bill? (692:20359)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopBillConfirmSheet.show(
          context: c,
          kind: CommitmentKind.bill,
          name: 'Rent',
        ),
        words: const [
          'STOP THIS BILL?',
          'Rent',
          'No reminders from next month. Payments already made stay in '
              'History.',
          'Stop bill',
          'Keep it',
        ],
        yesKey: V3StopBillConfirmSheet.confirmButtonKey,
        noKey: V3StopBillConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Cancel this subscription? (692:20377)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopBillConfirmSheet.show(
          context: c,
          kind: CommitmentKind.subscription,
          name: 'Netflix',
        ),
        words: const [
          'CANCEL THIS SUBSCRIPTION?',
          'Netflix',
          'Cove stops counting it from next month. Cancel it with Netflix '
              'too.',
          'Cancel it',
          'Keep it',
        ],
        yesKey: V3StopBillConfirmSheet.confirmButtonKey,
        noKey: V3StopBillConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Stop the monthly put-in? with its two rows (692:30491)', (
      tester,
    ) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopSipConfirmSheet.show(
          c,
          name: 'Emergency fund',
          rows: const [
            V3ConfirmRow('Stops', '₹15,000 a month'),
            V3ConfirmRow('Stays in it', '₹1,80,000'),
          ],
        ),
        words: const [
          'STOP THE MONTHLY PUT-IN?',
          'Emergency fund',
          'Stops',
          '₹15,000 a month',
          'Stays in it',
          '₹1,80,000',
          'The goal date moves out. Start it again any time.',
          'Stop it',
          'Keep it',
        ],
        yesKey: V3StopSipConfirmSheet.confirmButtonKey,
        noKey: V3StopSipConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Close this goal? takes the real amount (692:30517)', (
      tester,
    ) async {
      await _expectConfirm(
        tester,
        show: (c) => V3CloseGoalConfirmSheet.show(
          c,
          goalName: 'Goa trip',
          amount: '₹12,500',
        ),
        words: const [
          'CLOSE THIS GOAL?',
          'Goa trip',
          '₹12,500 stays in Savings.',
          'Close goal',
          'Keep going',
        ],
        yesKey: V3CloseGoalConfirmSheet.confirmKey,
        noKey: V3CloseGoalConfirmSheet.keepKey,
      );
    });

    testWidgets('Delete this document? says no Undo (692:44595)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3DeletePaperSheet.show(
          c,
          name: 'Car insurance',
          body: V3DeletePaperSheet.sharedLine,
        ),
        words: const [
          'DELETE THIS DOCUMENT?',
          'Car insurance',
          'The file goes too, for both of you. You can’t undo this.',
          'Delete',
          'Keep it',
        ],
        yesKey: V3DeletePaperSheet.deleteKey,
        noKey: V3DeletePaperSheet.keepKey,
      );
    });

    testWidgets('Cancel this plan? (692:37739)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3CancelPlanConfirmSheet.show(
          c,
          planTitle: 'Movie night',
          partnerName: 'Ancy',
        ),
        words: const [
          'CANCEL THIS PLAN?',
          'Movie night',
          'It leaves both calendars, and Ancy gets told.',
          'Cancel plan',
          'Keep it',
        ],
        yesKey: V3CancelPlanConfirmSheet.confirmKey,
        noKey: V3CancelPlanConfirmSheet.keepKey,
      );
    });

    testWidgets('Stop this routine? (692:39582)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) =>
            V3StopRoutineConfirmSheet.show(c, routineName: 'Water the plants'),
        words: const [
          'STOP THIS ROUTINE?',
          'Water the plants',
          'Nobody gets reminded anymore. Its history stays.',
          'Stop routine',
          'Keep it',
        ],
        yesKey: V3StopRoutineConfirmSheet.confirmKey,
        noKey: V3StopRoutineConfirmSheet.keepKey,
      );
    });

    testWidgets('Stop this habit? takes the real streak (692:41254)', (
      tester,
    ) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopHabitConfirmSheet.show(
          c,
          habitName: 'Morning walk',
          streak: 9,
        ),
        words: const [
          'STOP THIS HABIT?',
          'Morning walk',
          'The 9-day streak ends. It moves to Stopped habits, and you can '
              'start it again.',
          'Stop habit',
          'Keep it',
        ],
        yesKey: V3StopHabitConfirmSheet.confirmKey,
        noKey: V3StopHabitConfirmSheet.keepKey,
      );
    });

    testWidgets('Sign out? (692:13488, PROPOSED 3: with Google)', (
      tester,
    ) async {
      await _expectConfirm(
        tester,
        show: (c) => V3ProfileConfirmSheet.show(
          c,
          question: 'Sign out?',
          name: 'Saba',
          line: V3SignOutSheet.lineFor('Ancy'),
          confirmLabel: 'Sign out',
        ),
        words: const [
          'SIGN OUT?',
          'Saba',
          'Your Cove stays on Ancy’s phone. Sign back in with Google.',
          'Sign out',
          'Stay',
        ],
        yesKey: V3ProfileConfirmSheet.confirmKey,
        noKey: V3ProfileConfirmSheet.keepKey,
      );
      expect(V3SignOutSheet.lineFor(''), 'Sign back in with Google.');
    });

    testWidgets('Leave this Cove? (692:13506) keeps what leaving does', (
      tester,
    ) async {
      await _expectConfirm(
        tester,
        show: (c) => V3ProfileConfirmSheet.show(
          c,
          question: 'Leave this Cove?',
          name: 'You and Ancy',
          line: V3LeaveHomeSheet.lineFor('Ancy'),
          confirmLabel: 'Leave',
        ),
        words: const [
          'LEAVE THIS COVE?',
          'You and Ancy',
          'You stop sharing. This removes the key and access to this home '
              'from this phone. Ancy keeps the home.',
          'Leave',
          'Stay',
        ],
        yesKey: V3ProfileConfirmSheet.confirmKey,
        noKey: V3ProfileConfirmSheet.keepKey,
      );
    });
  });

  group('Delete everything? (692:13524)', () {
    testWidgets('a pop-up; the burnt button stays at 40% until DELETE is '
        'typed; Keep it all and the dim wipe nothing', (tester) async {
      var wiped = 0;
      final sheet = V3DeleteEverythingSheet(
        onDelete: (_) async => wiped++,
        hasOpenLink: (_) async => false,
        cancelLink: (_) async => InviteLinkBeforeWipe.none,
      );
      await _host(
        tester,
        (c) => V3Popup.show<void>(context: c, builder: (_) => sheet),
      );
      await _open(tester);
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text('DELETE EVERYTHING?'), findsOneWidget);
      expect(find.text('Every spend, bill, plan and document'), findsOneWidget);
      expect(find.text('TYPE DELETE TO CONFIRM'), findsOneWidget);
      expect(find.text('Keep it all'), findsOneWidget);
      expect(find.text('This cannot be undone.'), findsOneWidget);

      V3Button yes() => tester.widget<V3Button>(
        find.byKey(V3DeleteEverythingSheet.deleteKey),
      );
      expect(yes().onPressed, isNull);
      expect(yes().disabledOpacity, 0.4);
      final faded = tester.widget<Opacity>(
        find.ancestor(
          of: find.text('Delete everything'),
          matching: find.byType(Opacity),
        ).first,
      );
      expect(faded.opacity, 0.4);

      await tester.enterText(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
        'DELET',
      );
      await tester.pump();
      expect(yes().onPressed, isNull);

      await tester.tap(find.byKey(V3DeleteEverythingSheet.keepKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3Popup), findsNothing);
      await _open(tester);
      await tester.tapAt(_dim);
      await tester.pumpAndSettle();
      expect(find.byType(V3Popup), findsNothing);
      expect(wiped, 0);

      await _open(tester);
      await tester.enterText(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
        'DELETE',
      );
      await tester.pump();
      expect(yes().onPressed, isNotNull);
      expect(
        find.ancestor(
          of: find.text('Delete everything'),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.pumpAndSettle();
      expect(wiped, 1);
      expect(find.byType(V3Popup), findsNothing);
    });

    testWidgets('200 percent on 320 x 568: the card scrolls, nothing is cut', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => V3Popup.show<void>(
                      context: context,
                      builder: (_) => V3DeleteEverythingSheet(
                        onDelete: (_) async {},
                        hasOpenLink: (_) async => false,
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(V3DeleteEverythingSheet.keepKey),
        100,
        scrollable: find
            .descendant(
              of: find.byType(V3Popup),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(V3DeleteEverythingSheet.keepKey).hitTestable(),
          findsOneWidget);
    });
  });

  group('Delete this … with no frame (PROPOSED 2)', () {
    for (final kind in V3DeleteKind.values) {
      testWidgets('Delete this ${kind.noun}?: caps question, name, one line, '
          'Delete / Keep it, its own keys', (tester) async {
        await _expectConfirm(
          tester,
          show: (c) => V3DeleteConfirm.ask(c, kind: kind, name: 'Thing'),
          words: [
            'DELETE THIS ${kind.noun.toUpperCase()}?',
            'Thing',
            'Removes Thing from ${kind.place}.',
            'Delete',
            'Keep it',
          ],
          yesKey: kind.yesKey,
          noKey: kind.noKey,
        );
      });
    }

    testWidgets('a card asks "Delete this card?"', (tester) async {
      await _host(
        tester,
        (c) => V3DeleteAccountConfirmSheet.show(
          context: c,
          displayLabel: 'HDFC ··4521',
          isCard: true,
        ),
      );
      await _open(tester);
      expect(find.text('DELETE THIS CARD?'), findsOneWidget);
      expect(find.text('DELETE THIS ACCOUNT?'), findsNothing);
    });
  });

  group('The ink links above Delete (change 49)', () {
    testWidgets('V3ConfirmLink is ink SemiBold with no bin; V3DeleteLink is '
        'burnt with the bin', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                V3ConfirmLink(label: 'Stop this bill', onPressed: () {}),
                V3DeleteLink(label: 'Delete this bill', onPressed: () {}),
              ],
            ),
          ),
        ),
      );
      final ink = tester.widget<Text>(find.text('Stop this bill')).style!;
      final burnt = tester.widget<Text>(find.text('Delete this bill')).style!;
      expect(ink.color, V3Colors.ink);
      expect(ink.fontWeight, FontWeight.w600);
      expect(burnt.color, V3Colors.burnt);
      expect(
        find.descendant(
          of: find.byType(V3ConfirmLink),
          matching: find.byType(V3Icon),
        ),
        findsNothing,
      );
      expect(
        tester.getSize(find.byType(V3ConfirmLink)).height,
        greaterThanOrEqualTo(44),
      );
    });
  });
}
