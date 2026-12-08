import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/home/v3_home_actions.dart' show openV3Goal;
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'item_sheet_harness.dart' show itemSheetHostPageKey;
import 'saving_sheet_harness.dart';

/// V3.14e: goals, holdings, SIPs and one-time savings as item sheets, view
/// then edit. Save, Delete and Undo of a SIP and a one-time saving run
/// against SQLite in v3_saving_edit_delete_test.
class _Repo extends Fake implements SavingsRepository {
  final List<String> calls = [];
  int undos = 0;

  SavingMutationResult _ok(String id) =>
      SavingMutationResult(id: id, onUndo: () async => undos++);

  @override
  Future<SavingMutationResult> editGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? name,
    num? targetAmount,
    String? targetMonth,
    bool clearTargetMonth = false,
    SavingPutInBy? putInBy,
    bool? isEmergencyFund,
    String? startedOn,
    String? note,
    bool clearNote = false,
    DateTime? nowOverride,
  }) async {
    calls.add('editGoal:$id:$name');
    return _ok(id);
  }

  @override
  Future<GoalDeleteResult> deleteGoal({
    required String id,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    calls.add('deleteGoal:$id');
    return GoalDeleteResult(
      outcome: GoalDeleteOutcome.deleted,
      goalId: id,
      onUndo: () async => undos++,
    );
  }

  @override
  Future<SavingMutationResult> closeGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? reachedOn,
    String? usedOn,
    DateTime? closedAt,
    bool closeGoalNow = true,
    num? reachedPutInAmount,
    DateTime? nowOverride,
  }) async {
    calls.add('closeGoal:$id');
    return _ok(id);
  }

  @override
  Future<SavingMutationResult> stopSip({
    required String subscriptionId,
    String? homeId,
    String? actorId,
    DateTime? stoppedAtOverride,
    DateTime? nowOverride,
  }) async {
    calls.add('stopSip:$subscriptionId');
    return _ok(subscriptionId);
  }

  @override
  Future<SavingTypedValuesResult> recordTypedValues({
    String? homeId,
    String? actorId,
    required String asOn,
    required List<TypedKindValueInput> items,
    DateTime? nowOverride,
  }) async {
    for (final i in items) {
      calls.add('worth:${i.kindKey}:${i.worth}');
    }
    return SavingTypedValuesResult(
      valueIds: const ['v'],
      asOn: asOn,
      onUndo: () async => undos++,
    );
  }

  @override
  Future<SavingMutationResult> editOneTimeSaving({
    required String id,
    String? homeId,
    String? actorId,
    String? kindKey,
    String? heldWith,
    num? amount,
    String? onDate,
    String? accountRef,
    bool clearAccountRef = false,
    String? goalRef,
    bool clearGoalRef = false,
    SavingPutInBy? putInBy,
    String? maturesOn,
    bool clearMaturesOn = false,
    String? note,
    bool clearNote = false,
    DateTime? nowOverride,
  }) async {
    calls.add('editEntry:$id:${heldWith ?? ''}:${putInBy?.wireValue ?? ''}');
    return _ok(id);
  }

  @override
  Future<SavingMutationResult> editSip({
    required String subscriptionId,
    String? homeId,
    String? actorId,
    String? name,
    String? kindKey,
    String? heldWith,
    num? amount,
    int? dueDay,
    SavingHowItGoesIn? howItGoesIn,
    String? accountRef,
    bool clearAccountRef = false,
    SavingPutInBy? whoPutsIn,
    String? startsOn,
    int? remindDaysBefore,
    bool clearRemindDaysBefore = false,
    String? goalRef,
    bool clearGoalRef = false,
    String? fundName,
    String? folio,
    bool clearFolio = false,
    DateTime? nowOverride,
  }) async {
    calls.add('editSip:$subscriptionId:${heldWith ?? ''}:'
        '${whoPutsIn?.wireValue ?? ''}');
    return _ok(subscriptionId);
  }
}

const _gift = V3SavingsFixture.giftGoalId;

Future<void> _pump(
  WidgetTester tester, {
  required V3SavingsFixture fixture,
  required Widget home,
  Size size = const Size(393, 852),
  double textScale = 1.0,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [...fixture.providerOverrides(), ...extra],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// A plain page with a button that runs [open] from its own context: the
/// page an item is opened from (PROPOSED 1).
class _From extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('from_page');
  final void Function(BuildContext context) open;
  const _From(this.open);

  @override
  Widget build(BuildContext context) => V3ToastHost(
        child: Scaffold(
          key: pageKey,
          backgroundColor: V3Colors.bg,
          body: Center(
            child: Builder(
              builder: (c) => TextButton(
                onPressed: () => open(c),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  group('V3.14e — guards', () {
    test('no route pushes V3GoalPage or V3SavingKindPage; the files are gone',
        () {
      expect(File('lib/v3/savings/v3_goal_page.dart').existsSync(), isFalse);
      expect(
        File('lib/v3/savings/v3_saving_kind_page.dart').existsSync(),
        isFalse,
      );
      final hits = <String>[];
      final word = RegExp(r'\b(V3GoalPage|V3SavingKindPage)\b');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (word.hasMatch(lines[i])) hits.add('${f.path}:${i + 1}');
        }
      }
      expect(hits, isEmpty);
    });

    test('V3GoalView and V3HoldingView are built only in their item sheets',
        () {
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('v3_goal_view.dart') ||
            f.path.endsWith('v3_holding_view.dart')) {
          continue;
        }
        if (RegExp(r'\b(V3GoalView|V3HoldingView)\(')
            .hasMatch(f.readAsStringSync())) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty);
    });
  });

  group('V3.14e — the goal sheet', () {
    testWidgets('tall, read only; the pencil makes the same sheet Edit goal; '
        'Cancel, Discard this? and Android back', (tester) async {
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: goalSheetHost(_gift),
      );
      final sheet = tester.getRect(find.byKey(V3ItemSheet.sheetKey));
      expect(sheet.top, closeTo(V3Size.sheetTopClearance, 0.5));
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('Edit anytime'), findsNothing);
      expect(find.byKey(V3GoalSheet.deleteButtonKey), findsNothing);
      // The page under the sheet is still drawn.
      expect(find.byKey(itemSheetHostPageKey), findsOneWidget);

      await _tap(tester, find.byKey(V3GoalView.editKey));
      expect(find.byType(V3Sheet), findsOneWidget, reason: 'no second sheet');
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit goal',
      );
      expect(find.text('What you’ve saved so far stays.'), findsOneWidget);
      expect(find.byKey(V3GoalSheet.saveButtonKey), findsNothing);
      expect(find.byKey(V3GoalSheet.titleKey), findsNothing);

      // Untouched: Cancel lands on the view, no confirm.
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.text('DISCARD THIS?'), findsNothing);
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);

      // Changed: Cancel asks; Android back asks; Discard lands on the view.
      await _tap(tester, find.byKey(V3GoalView.editKey));
      await tester.enterText(find.byKey(V3GoalSheet.nameInputKey), 'Gift');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.byKey(V3GoalSheet.sheetKey), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);

      // Android back from the view closes the sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
    });

    testWidgets('Save lands on the view with "Saved changes"', (tester) async {
      final repo = _Repo();
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: goalSheetHost(_gift),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      await _tap(tester, find.byKey(V3GoalView.editKey));
      await tester.enterText(find.byKey(V3GoalSheet.nameInputKey), 'Gift');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(repo.calls, ['editGoal:$_gift:Gift']);
      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(repo.undos, 1);
    });

    testWidgets('Stop the ₹… a month and Close this goal ask, then land on '
        'the view', (tester) async {
      final repo = _Repo();
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: goalSheetHost(_gift),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      await _tap(tester, find.byKey(V3GoalView.editKey));
      await _tap(tester, find.byKey(V3GoalSheet.stopPutInLinkKey));
      expect(find.byKey(V3StopSipConfirmSheet.sheetKey), findsOneWidget);
      await _tap(tester, find.byKey(V3StopSipConfirmSheet.confirmButtonKey));
      expect(repo.calls.single, startsWith('stopSip:'));
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      expect(find.text('SIP stopped'), findsOneWidget);

      await _tap(tester, find.byKey(V3GoalView.editKey));
      await _tap(tester, find.byKey(V3GoalSheet.closeGoalLinkKey));
      expect(find.text('CLOSE THIS GOAL?'), findsOneWidget);
      await _tap(tester, find.byKey(V3CloseGoalConfirmSheet.confirmKey));
      expect(repo.calls.last, 'closeGoal:$_gift');
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
    });

    testWidgets('Delete this goal asks, closes the sheet, and Undo restores',
        (tester) async {
      final repo = _Repo();
      await _pump(
        tester,
        fixture: V3SavingsFixtures.goalsOnly(),
        home: goalSheetHost(_gift),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      await _tap(tester, find.byKey(V3GoalView.editKey));
      await _tap(tester, find.byKey(V3GoalSheet.deleteButtonKey));
      expect(find.text('DELETE THIS GOAL?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DeleteSavingConfirmSheet.keepButtonKey));
      expect(repo.calls, isEmpty);
      await _tap(tester, find.byKey(V3GoalSheet.deleteButtonKey));
      await _tap(
        tester,
        find.byKey(V3DeleteSavingConfirmSheet.confirmButtonKey),
      );
      expect(repo.calls, ['deleteGoal:$_gift']);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(find.text('Goal deleted'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(repo.undos, 1);
    });

    testWidgets('Home\'s Goals widget opens the goal over Home, with no page '
        'pushed (PROPOSED 1)', (tester) async {
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: _From((c) => openV3Goal(c, _gift)),
      );
      await _tap(tester, find.text('open'));
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      expect(find.byKey(_From.pageKey), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.closeKey));
      expect(find.byKey(V3GoalView.pageKey), findsNothing);
      expect(find.byKey(_From.pageKey), findsOneWidget);
    });

    testWidgets('Savings opens a goal and a holding over Savings; the totals '
        'do not change', (tester) async {
      final fixture = V3SavingsFixtures.today();
      await _pump(
        tester,
        fixture: fixture,
        home: const V3SavingsPage(),
        size: const Size(393, 1400),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(V3SavingsPage)),
      );
      final before = container.read(v3PortfolioSummaryProvider);
      final ctx = tester.element(find.byType(V3SavingsPage));
      await withClock(Clock.fixed(fixture.now), () async {
        V3GoalItem.open(ctx, _gift);
        await tester.pumpAndSettle();
      });
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      expect(find.byType(V3SavingsPage), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.closeKey));
      await withClock(Clock.fixed(fixture.now), () async {
        V3HoldingItem.open(ctx, 'mutual_funds');
        await tester.pumpAndSettle();
      });
      expect(find.byKey(V3HoldingView.pageKey), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.closeKey));
      final after = container.read(v3PortfolioSummaryProvider);
      expect(after.putInPaise, before.putInPaise);
      expect(after.worthNowPaise, before.worthNowPaise);
    });

    testWidgets('200% text on 320 x 568: the view scrolls to its last link, '
        'the form to Close this goal', (tester) async {
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: goalSheetHost(_gift),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3GoalView.closeLinkKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3GoalView.editKey));
      await tester.ensureVisible(find.byKey(V3GoalSheet.closeGoalLinkKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final cancel = tester.getSize(find.byKey(V3ItemSheet.cancelKey));
      expect(cancel.height, greaterThanOrEqualTo(44));
    });
  });

  group('V3.14e — the holding sheet', () {
    testWidgets('tall, read only; the pencil makes it Edit Mutual funds; Save '
        'writes the worth and lands on the view', (tester) async {
      final repo = _Repo();
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: holdingSheetHost('mutual_funds', name: 'Mutual funds'),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.byKey(V3HoldingView.pageKey), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      await _tap(tester, find.byKey(V3HoldingView.editKey));
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit Mutual funds',
      );
      expect(find.text('Changes count from today. Past months stay.'),
          findsOneWidget);
      expect(find.text('Set amounts'), findsNothing, reason: 'decision n13');

      // Untouched: Cancel, no confirm.
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.text('DISCARD THIS?'), findsNothing);

      await _tap(tester, find.byKey(V3HoldingView.editKey));
      await tester.enterText(
        find.byKey(V3EditHoldingForm.worthInputKey),
        '250000',
      );
      await tester.pumpAndSettle();
      // V3.15h: the holding has a real split, so it opens on Both with the
      // two amounts; You moves it all to you.
      expect(find.byKey(V3WhoPutInKeys.amounts), findsOneWidget);
      await _tap(
        tester,
        find.byKey(V3EditHoldingForm.whoChipKey(SavingPutInBy.you)),
      );
      expect(find.byKey(V3EditHoldingForm.halfEachLineKey), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(repo.calls, contains('worth:mutual_funds:250000.0'));
      expect(
        repo.calls.where((c) => c.startsWith('editSip:') && c.endsWith(':you')),
        isNotEmpty,
      );
      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3HoldingView.pageKey), findsOneWidget);
    });

    testWidgets('a changed Edit Mutual funds asks Discard this? on Android '
        'back',
        (tester) async {
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: holdingSheetHost('mutual_funds', name: 'Mutual funds'),
      );
      await _tap(tester, find.byKey(V3HoldingView.editKey));
      await tester.enterText(
        find.byKey(V3EditHoldingForm.heldWithInputKey),
        'Zerodha',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);
    });

    testWidgets('a SIP row opens the SIP in place with ‹ back; its pencil is '
        'Edit SIP in the same sheet', (tester) async {
      await _pump(
        tester,
        fixture: V3SavingsFixtures.today(),
        home: holdingSheetHost('mutual_funds', name: 'Mutual funds'),
        size: const Size(393, 1400),
      );
      final row = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('v3_kind_coming_up_'));
      await _tap(tester, row.first);
      expect(find.byKey(V3SavingDetailSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.backKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.backKey),
          matching: find.text('Mutual funds'),
        ),
        findsOneWidget,
        reason: '‹ Mutual funds',
      );
      await _tap(tester, find.byKey(V3SavingDetailSheet.editButtonKey));
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit SIP',
      );
      expect(find.text('Changes count from the next instalment.'),
          findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      await _tap(tester, find.byKey(V3ItemSheet.backKey));
      expect(find.byKey(V3HoldingView.pageKey), findsOneWidget);
    });
  });
}
