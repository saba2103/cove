import 'dart:ui' show CheckedState;

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/todo_data.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart'
    show kDoubleTapTimeout, kLongPressTimeout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
final DateTime _now = V3MoreFixture.now;

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncData<CoveUser?>(CoveUser(id: _you, email: 'you@example.com'));
}

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: _you,
  partnerUserId: _ancy,
);

/// A live page over an in-memory database; every write goes through the real
/// projection (`LocalStateStoreImpl`), authored by "you".
class _Harness {
  final AppDatabase db;
  final List<({String type, Map<String, dynamic> payload})> events = [];
  _Harness(this.db);

  static Future<_Harness> create({V3MoreFixture? fixture}) async {
    final db = AppDatabase(NativeDatabase.memory());
    await (fixture ?? V3MoreFixture.today()).insertInto(db);
    return _Harness(db);
  }

  List<Override> get overrides => [
    appDatabaseProvider.overrideWithValue(db),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    authProvider.overrideWith(_FixedAuth.new),
    v3HomeHeaderProvider.overrideWithValue(_header),
    homeClockNowProvider.overrideWithValue(_now),
    coveEmitActionProvider.overrideWithValue(({
      required String eventType,
      required Map<String, dynamic> payload,
      String? targetHomeId,
    }) async {
      events.add((type: eventType, payload: payload));
      await LocalStateStoreImpl(db).applyEvent(
        homeId: _home,
        eventType: eventType,
        payload: payload,
        timestamp: _now.toUtc(),
        authorId: _you,
      );
    }),
  ];

  Future<LocalListItem?> item(String id) => (db.select(
    db.localListItems,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Harness h, {
  Widget page = const V3TodoPage(),
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final scope = ProviderScope(
    overrides: h.overrides,
    child: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await tester.pumpWidget(scope);
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(V3TodoPage)));
}

Finder _rowText(String itemId, String text) => find.descendant(
  of: find.byKey(V3TodoPage.rowKey(itemId)),
  matching: find.text(text),
);

V3Chip _chip(WidgetTester tester, String listId) => tester.widget<V3Chip>(
  find.descendant(
    of: find.byKey(V3TodoPage.chipKey(listId)),
    matching: find.byType(V3Chip),
  ),
);

/// Taps the name sheet's button once the text field's tap window has passed.
Future<void> _save(WidgetTester tester) async {
  await tester.pump(kDoubleTapTimeout);
  await tester.tap(find.byKey(V3TodoListNameSheet.saveKey));
  await tester.pumpAndSettle();
}

Future<void> _undo(WidgetTester tester) async {
  await tester.tap(find.text('Undo'));
  await tester.pumpAndSettle();
}

/// A widget test that unmounts the page and lets drift close its streams.
void _testPage(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('Maths (V3.8c)', () {
    LocalListItem it(String id, {String by = _you, bool done = false}) =>
        LocalListItem(
          id: id,
          homeId: _home,
          listId: 'l',
          title: id,
          isCompleted: done,
          createdAt: DateTime(2026),
          createdBy: by,
        );

    test('the count line names who added the open ones', () {
      expect(
        todoCountLine(
          openItems: [
            it('a'),
            it('b', by: _ancy),
          ],
          viewerId: _you,
          partnerName: 'Ancy',
        ),
        '2 open · added by both of you',
      );
      expect(
        todoCountLine(
          openItems: [it('a')],
          viewerId: _you,
          partnerName: 'Ancy',
        ),
        '1 open · added by you',
      );
      expect(
        todoCountLine(
          openItems: [it('a', by: _ancy)],
          viewerId: _you,
          partnerName: 'Ancy',
        ),
        '1 open · added by Ancy',
      );
      expect(todoCountLine(openItems: [it('a')], viewerId: _you), '1 open');
      expect(todoCountLine(openItems: const [], viewerId: _you), 'All done');
    });

    test('the progress line shows only once one is done', () {
      expect(todoProgressLine(0, 4), isNull);
      expect(todoProgressLine(2, 4), '2 of 4 done');
    });

    test('moving and renumbering', () {
      expect(moveTodoId(['a', 'b', 'c'], 0, 2), ['b', 'c', 'a']);
      expect(moveTodoId(['a', 'b', 'c'], 2, 0), ['c', 'a', 'b']);
      expect(changedSortOrders(['c', 'a', 'b'], {'a': 0, 'b': 1, 'c': 2}), {
        'c': 0,
        'a': 1,
        'b': 2,
      });
      expect(changedSortOrders(['a', 'b'], {'a': 0, 'b': 1}), isEmpty);
      expect(nextSortOrder([null, 3, 1]), 4);
      expect(nextSortOrder(const []), 0);
    });

    test('the estimate line and the owner', () {
      final base = it('a');
      expect(todoSubLine(base), isNull);
      expect(
        todoSubLine(base.copyWith(estimateMinutes: const Value(5))),
        '5 min',
      );
      expect(
        todoSubLine(base.copyWith(estimateMinutes: const Value(60))),
        '1h',
      );
      List<V3AvatarPerson> p(String? owner) => todoOwnerPeople(
        owner: owner,
        viewerId: _you,
        partnerId: _ancy,
        viewer: _header.viewer,
        partner: _header.partner,
      );
      expect(p(null), isEmpty);
      expect(p(''), isEmpty);
      expect(p(_you).single.name, 'Saba');
      expect(p(_ancy).single.name, 'Ancy');
      expect(p('both'), hasLength(2));
    });
  });

  group('The page (frames 486:33064, 486:33108)', () {
    _testPage('counts per list and the count line are real', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      expect(find.text('4 open · added by both of you'), findsOneWidget);
      expect(_chip(tester, 'list_general').count, 1);
      expect(_chip(tester, 'list_groceries').count, 1);
      expect(_chip(tester, 'list_goa').count, 2);
      expect(find.byKey(V3TodoPage.newListChipKey), findsOneWidget);
      // General is first and selected.
      expect(_chip(tester, 'list_general').selected, isTrue);
      expect(find.text('Add to General'), findsOneWidget);
    });

    _testPage('estimate shown; owner only when set', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      expect(_rowText('todo_gas', '5 min'), findsOneWidget);
      expect(find.byKey(V3TodoPage.ownerKey('todo_gas')), findsOneWidget);

      await tester.tap(find.byKey(V3TodoPage.chipKey('list_groceries')));
      await tester.pumpAndSettle();
      expect(_rowText('todo_atta', '15 min'), findsOneWidget);
      expect(find.byKey(V3TodoPage.ownerKey('todo_atta')), findsNothing);
    });

    _testPage('the progress line: "N of M done" once one is done', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));
      expect(find.text('2 of 4 done'), findsOneWidget);
      expect(find.byKey(V3TodoPage.progressKey), findsOneWidget);

      await tester.tap(find.byKey(V3TodoPage.chipKey('list_groceries')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.progressKey), findsNothing);
    });

    _testPage('add: type, press enter, it adds and stays ready', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      await tester.tap(find.byKey(V3TodoPage.addFieldKey));
      await tester.enterText(find.byKey(V3TodoPage.addFieldKey), 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Added Milk'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(V3TodoPage.addFieldKey),
      );
      expect(field.controller!.text, isEmpty);
      expect(field.focusNode!.hasFocus, isTrue);
      final added = h.events.lastWhere((e) => e.type == 'list_item_added');
      expect(added.payload['list_id'], 'list_general');
      expect(added.payload['sort_order'], 2); // after Gas (0) and parcel (1)
      expect(_chip(tester, 'list_general').count, 2);

      await tester.enterText(find.byKey(V3TodoPage.addFieldKey), 'Eggs');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_chip(tester, 'list_general').count, 3);
    });

    _testPage('tick moves to Done and records who and when; Undo', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      await tester.tap(find.byKey(V3TodoPage.tickKey('todo_gas')));
      await tester.pumpAndSettle();
      final ticked = await h.item('todo_gas');
      expect(ticked!.isCompleted, isTrue);
      expect(ticked.completedBy, _you);
      expect(ticked.completedAt, isNotNull);
      expect(find.text('Ticked off Gas cylinder'), findsOneWidget);
      expect(find.text('2'), findsWidgets); // Done 2
      expect(find.byKey(V3TodoPage.allDoneHereKey), findsOneWidget);
      // Done keeps the strikethrough.
      final title = tester.widget<Text>(_rowText('todo_gas', 'Gas cylinder'));
      expect(title.style!.decoration, TextDecoration.lineThrough);

      await _undo(tester);
      final back = await h.item('todo_gas');
      expect(back!.isCompleted, isFalse);
      expect(back.completedBy, isNull);
    });

    _testPage('untick moves it back; Undo ticks it again', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      await tester.tap(find.byKey(V3TodoPage.tickKey('todo_parcel')));
      await tester.pumpAndSettle();
      expect((await h.item('todo_parcel'))!.isCompleted, isFalse);
      expect(find.text('Unticked Return the Myntra parcel'), findsOneWidget);
      expect(find.byKey(V3TodoPage.doneSectionKey), findsNothing);

      await _undo(tester);
      expect((await h.item('todo_parcel'))!.isCompleted, isTrue);
    });

    _testPage('long-press and drag reorders items and keeps sortOrder', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));

      final from = tester.getCenter(find.text('Swimwear'));
      final to = tester.getCenter(find.text('Power bank'));
      final g = await tester.startGesture(from);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      for (var i = 0; i < 8; i++) {
        await g.moveBy(Offset(0, (to.dy - from.dy + 30) / 8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pumpAndSettle();

      expect((await h.item('todo_powerbank'))!.sortOrder, 0);
      expect((await h.item('todo_swimwear'))!.sortOrder, 1);
      expect(
        tester.getTopLeft(find.text('Power bank')).dy,
        lessThan(tester.getTopLeft(find.text('Swimwear')).dy),
      );
    });

    _testPage('reordering lists sets their sortOrder', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      final c = await _pump(tester, h);
      await c
          .read(listControllerProvider)
          .reorderLists(
            orderedIds: ['list_goa', 'list_general', 'list_groceries'],
          );
      await tester.pumpAndSettle();
      final lists = await h.db.select(h.db.localLists).get();
      expect(
        {for (final l in lists) l.id: l.sortOrder},
        {'list_goa': 0, 'list_general': 1, 'list_groceries': 2},
      );
      expect(
        tester.getTopLeft(find.byKey(V3TodoPage.chipKey('list_goa'))).dx,
        lessThan(
          tester.getTopLeft(find.byKey(V3TodoPage.chipKey('list_general'))).dx,
        ),
      );
    });

    _testPage('item sheet: estimate saved and shown, move, delete with Undo', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      // V3.14j: a to-do opens as an item sheet: the view first (read only,
      // no Delete), the pencil turns the same sheet into the form.
      await tester.tap(find.text('Gas cylinder'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoItem.viewKey), findsOneWidget);
      expect(find.text('TO-DO · ADDED BY YOU'), findsOneWidget);
      expect(find.byKey(V3TodoItemSheet.deleteKey), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(V3TodoItem.editKey));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit to-do',
      );
      // V3.19h: Takes and Who are rows that open the Phase 14 pickers.
      await tester.tap(find.byKey(V3TodoItemSheet.takesKey));
      await tester.pumpAndSettle();
      expect(find.text('HOW LONG IT TAKES'), findsOneWidget);
      await tester.tap(find.byKey(V3PickerChipGrid.chipKey('15 min')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoItemSheet.whoKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3FaceTiles.tileKey(V3WhoPick.both)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await tester.pumpAndSettle();
      // Save lands on the view, with the new values.
      expect(find.byKey(V3TodoItem.viewKey), findsOneWidget);
      expect(find.text('Saved changes'), findsOneWidget);
      final saved = await h.item('todo_gas');
      expect(saved!.estimateMinutes, 15);
      expect(saved.owner, 'both');
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();
      expect(_rowText('todo_gas', '15 min'), findsOneWidget);

      // Takes 2 h and a move to another list (the List picker).
      await tester.tap(find.text('Gas cylinder'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoItem.editKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoItemSheet.takesKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3PickerChipGrid.chipKey('2 h')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3TodoItemSheet.listKey));
      await tester.tap(find.byKey(V3TodoItemSheet.listKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3PickerRows.rowKey('Goa packing')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await tester.pumpAndSettle();
      final moved = await h.item('todo_gas');
      expect(moved!.estimateMinutes, 120);
      expect(moved.listId, 'list_goa');
      expect(moved.sortOrder, 4);
      expect(find.text('Moved to Goa packing'), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();

      // Delete (rule 6, change 34): at the end of Edit, asks once, then
      // hidden at once and Undo brings it back.
      await tester.tap(find.byKey(V3TodoPage.chipKey('list_goa')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gas cylinder'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoItem.editKey));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3TodoItemSheet.deleteKey));
      await tester.tap(find.byKey(V3TodoItemSheet.deleteKey));
      await tester.pumpAndSettle();
      expect(find.text('DELETE THIS TO-DO?'), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteKind.todo.yesKey));
      await tester.pumpAndSettle();
      expect(find.text('Gas cylinder deleted'), findsOneWidget);
      expect(find.byKey(V3TodoPage.rowKey('todo_gas')), findsNothing);
      await _undo(tester);
      expect(find.byKey(V3TodoPage.rowKey('todo_gas')), findsOneWidget);
    });

    _testPage('new list, rename, archive with Undo', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      await tester.ensureVisible(find.byKey(V3TodoPage.newListChipKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoPage.newListChipKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), 'House');
      await _save(tester);
      expect(find.text('Add to House'), findsOneWidget);
      final house = (await h.db.select(h.db.localLists).get()).firstWhere(
        (l) => l.name == 'House',
      );
      expect(house.sortOrder, 3);

      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.rename)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), 'Home');
      await _save(tester);
      expect(find.text('Add to Home'), findsOneWidget);

      // Archive Goa packing: the list hides, its items stay; Undo.
      await tester.tap(find.byKey(V3TodoPage.chipKey('list_goa')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archive)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Goa packing archived. Find it under Archived lists'),
        findsOneWidget,
      );
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsNothing);
      expect(await h.item('todo_swimwear'), isNotNull);
      expect(h.events.last.type, 'list_updated');
      await _undo(tester);
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsOneWidget);
    });

    _testPage('delete a list: says what happens to its items, Undo, then it '
        'goes', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));

      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      // V3.14a: the list menu is a pop-up.
      expect(find.byType(V3TodoListMenuSheet), findsOneWidget);
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.delete)),
      );
      await tester.pumpAndSettle();
      // V3.14a: a pop-up with the words of frame 692:46201.
      expect(find.byKey(V3TodoDeleteListSheet.popupKey), findsOneWidget);
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text('DELETE THIS LIST?'), findsOneWidget);
      expect(find.text('Goa packing'), findsWidgets);
      expect(
        find.text('Its 2 open to-dos go too, for both of you.'),
        findsOneWidget,
      );
      expect(find.text('Delete list'), findsOneWidget);
      expect(find.text('Keep it'), findsOneWidget);
      await tester.tap(find.byKey(V3TodoDeleteListSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsNothing);
      await _undo(tester);
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsOneWidget);

      await tester.tap(find.byKey(V3TodoPage.chipKey('list_goa')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.delete)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoDeleteListSheet.confirmKey));
      await tester.pumpAndSettle();
      await tester.pump(PendingDeleteService.defaultToastDuration);
      await tester.pumpAndSettle();
      expect(await h.item('todo_swimwear'), isNull);
      expect(
        (await h.db.select(h.db.localLists).get()).map((l) => l.id),
        isNot(contains('list_goa')),
      );
    });
  });

  group('Day one (frame 486:36075)', () {
    _testPage('nothing to do, two start rows; Start a list', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      addTearDown(h.db.close);
      await _pump(tester, h);

      expect(find.byKey(V3TodoPage.dayOneKey), findsOneWidget);
      expect(find.text('Nothing to do. Nice.'), findsOneWidget);
      expect(find.text('Add a to-do'), findsOneWidget);
      expect(find.text('Start a list'), findsOneWidget);
      expect(find.byKey(V3TodoPage.plusKey), findsNothing);

      await tester.tap(find.byKey(V3TodoPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3TodoListNameSheet.fieldKey),
        'Groceries',
      );
      await _save(tester);
      expect(find.byKey(V3TodoPage.dayOneKey), findsNothing);
      expect(find.text('Add to Groceries'), findsOneWidget);
    });

    _testPage('V3.19i: an archived list counts as something', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      addTearDown(h.db.close);
      await h.db.into(h.db.localLists).insert(
        LocalList(
          id: 'list_diwali',
          homeId: V3MoreFixture.homeId,
          name: 'Diwali 2025',
          isArchived: true,
          createdAt: DateTime(2025, 10, 1),
          createdBy: V3MoreFixture.youId,
          sortOrder: 0,
        ),
      );
      await _pump(tester, h);
      expect(find.byKey(V3TodoPage.dayOneKey), findsNothing);
    });

    _testPage('V3.19i: one to-do makes day one vanish; deleting the last '
        'brings it back', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      addTearDown(h.db.close);
      await h.db.into(h.db.localLists).insert(
        LocalList(
          id: 'list_home',
          homeId: V3MoreFixture.homeId,
          name: 'Home',
          isArchived: false,
          createdAt: DateTime(2026, 10, 1),
          createdBy: V3MoreFixture.youId,
          sortOrder: 0,
        ),
      );
      await _pump(tester, h);
      expect(find.byKey(V3TodoPage.dayOneKey), findsOneWidget);
      await h.db.into(h.db.localListItems).insert(
        LocalListItem(
          id: 'todo_gas',
          homeId: V3MoreFixture.homeId,
          listId: 'list_home',
          title: 'Gas cylinder',
          isCompleted: false,
          createdAt: DateTime(2026, 10, 2),
          createdBy: V3MoreFixture.youId,
          sortOrder: 0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.dayOneKey), findsNothing);
      await (h.db.delete(
        h.db.localListItems,
      )..where((t) => t.id.equals('todo_gas'))).go();
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.dayOneKey), findsOneWidget);
    });

    _testPage('closing a typed new list asks "Discard this?"', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      addTearDown(h.db.close);
      await _pump(tester, h);
      await tester.tap(find.byKey(V3TodoPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();
      // V3.14a: the name is a pop-up; a tap on the dim asks once typed.
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), 'X');
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoListNameSheet.sheetKey), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoListNameSheet.sheetKey), findsNothing);
    });

    _testPage('an untouched new list closes silently (V3.14a)', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      addTearDown(h.db.close);
      await _pump(tester, h);
      await tester.tap(find.byKey(V3TodoPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3TodoListNameSheet.sheetKey), findsNothing);
    });
  });

  group('v2 data and links (V3.8c items 8, tests)', () {
    _testPage('a v2 database with real lists and items shows unchanged', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      // v2 rows: no sortOrder, no estimate, owners as v2 wrote them.
      final t0 = DateTime.utc(2026, 6, 1, 9);
      await db
          .into(db.localLists)
          .insert(
            LocalListsCompanion.insert(
              id: 'v2_grocery',
              homeId: _home,
              name: 'Grocery',
              createdAt: t0,
              createdBy: _you,
            ),
          );
      await db
          .into(db.localLists)
          .insert(
            LocalListsCompanion.insert(
              id: 'v2_travel',
              homeId: _home,
              name: 'Travel',
              createdAt: t0.add(const Duration(minutes: 1)),
              createdBy: _ancy,
            ),
          );
      Future<void> add(
        String id,
        String title,
        int min, {
        String? owner,
        bool done = false,
        String? notes,
      }) => db
          .into(db.localListItems)
          .insert(
            LocalListItemsCompanion.insert(
              id: id,
              homeId: _home,
              listId: 'v2_grocery',
              title: title,
              notes: Value(notes),
              owner: Value(owner),
              isCompleted: Value(done),
              createdAt: t0.add(Duration(minutes: min)),
              createdBy: _you,
            ),
          );
      await add('v2_c', 'Curd', 3);
      await add('v2_a', 'Onions, 2 kg', 1, owner: 'both', notes: 'Red ones');
      await add('v2_b', 'Bread', 2, owner: _ancy);
      await add('v2_d', 'Salt', 0, done: true);
      final h = _Harness(db);
      await _pump(tester, h);

      expect(_chip(tester, 'v2_grocery').count, 3);
      expect(_chip(tester, 'v2_travel').count, 0);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('Onions, 2 kg'), lessThan(y('Bread')));
      expect(y('Bread'), lessThan(y('Curd')));
      expect(find.byKey(V3TodoPage.subLineKey('v2_a')), findsNothing);
      expect(find.byKey(V3TodoPage.ownerKey('v2_a')), findsOneWidget);
      expect(find.byKey(V3TodoPage.ownerKey('v2_b')), findsOneWidget);
      expect(find.byKey(V3TodoPage.ownerKey('v2_c')), findsNothing);
      expect(find.text('Salt'), findsOneWidget);
      final rows = await db.select(db.localListItems).get();
      expect(rows.firstWhere((r) => r.id == 'v2_a').notes, 'Red ones');
      expect(h.events, isEmpty); // showing writes nothing
    });

    _testPage('a deep link or widget opens its list', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      final c = await _pump(tester, h);
      c.read(selectedListIdProvider.notifier).selectList('list_groceries');
      await tester.pumpAndSettle();
      expect(_chip(tester, 'list_groceries').selected, isTrue);
      expect(find.text('Add to Groceries'), findsOneWidget);
      expect(c.read(selectedListIdProvider), isNull);
    });
  });

  group('Access (V3.8c item 9)', () {
    _testPage('screen reader order: tick box, title, estimate, owner', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);

      final tick = tester.getSemantics(
        find.byKey(V3TodoPage.tickKey('todo_gas')),
      );
      expect(tick.label, 'Gas cylinder');
      expect(tick.flagsCollection.isChecked, CheckedState.isFalse);
      expect(find.bySemanticsLabel('Gas cylinder, 5 min, You'), findsOneWidget);
      // The tick box comes before the row's words when swiping through.
      final order = [
        for (final n in tester.semantics.simulatedAccessibilityTraversal())
          n.label,
      ];
      expect(
        order.indexOf('Gas cylinder'),
        lessThan(order.indexOf('Gas cylinder, 5 min, You')),
      );
      expect(order.indexOf('Gas cylinder'), greaterThanOrEqualTo(0));
      handle.dispose();
    });

    _testPage('tick targets are at least 44 by 44', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);
      final size = tester.getSize(find.byKey(V3TodoPage.tickKey('todo_gas')));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(
        tester.getSize(find.byKey(V3TodoPage.newListChipKey)).height,
        greaterThanOrEqualTo(44),
      );
    });

    for (final size in const [Size(393, 852), Size(320, 700)]) {
      _testPage('text at 200 percent, ${size.width.toInt()} wide', (
        tester,
      ) async {
        final h = await _Harness.create();
        addTearDown(h.db.close);
        await _pump(
          tester,
          h,
          page: const V3TodoPage(initialListId: 'list_goa'),
          size: size,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Swimwear'), findsOneWidget);
      });
    }

    _testPage('300 items build lazily and scroll to the end', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await V3MoreFixture.dayOne().insertInto(db);
      final t0 = DateTime.utc(2026, 1, 1);
      await db
          .into(db.localLists)
          .insert(
            LocalListsCompanion.insert(
              id: 'big',
              homeId: _home,
              name: 'Big',
              createdAt: t0,
              createdBy: _you,
            ),
          );
      await db.batch((b) {
        for (var i = 0; i < 300; i++) {
          b.insert(
            db.localListItems,
            LocalListItemsCompanion.insert(
              id: 'big_$i',
              homeId: _home,
              listId: 'big',
              title: 'Thing $i',
              createdAt: t0.add(Duration(minutes: i)),
              createdBy: _you,
              estimateMinutes: Value(i.isEven ? 5 : null),
              sortOrder: Value(i),
            ),
          );
        }
      });
      await _pump(tester, _Harness(db));
      // Lazily built: far rows are not in the tree yet.
      expect(find.text('Thing 299'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Thing 299'),
        2000,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Thing 299'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('V3.19h archived lists (frames 692:46215, 692:46241)', () {
    test('the row line and the count title', () {
      final today = DateTime(2026, 10, 21);
      expect(
        todoArchivedLine(12, DateTime(2025, 11, 15), today),
        '12 done · archived 15 Nov 2025',
      );
      expect(
        todoArchivedLine(31, DateTime(2026, 6, 2), today),
        '31 done · archived 2 Jun',
      );
      expect(todoArchivedLine(0, null, today), '0 done');
      expect(todoArchivedCountTitle(1), '1 list');
      expect(todoArchivedCountTitle(2), '2 lists');
    });

    Future<void> openArchived(WidgetTester tester) async {
      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archived)),
      );
      await tester.pumpAndSettle();
    }

    _testPage('archive keeps the to-dos and Undo; Archived lists shows the '
        'done count and date; Bring back with Undo', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));

      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      expect(find.text('GOA PACKING · 2 OPEN'), findsOneWidget);
      expect(find.text(V3TodoListMenuSheet.archiveLine), findsOneWidget);
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archive)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsNothing);

      // A restart's purge keeps the archived list and its to-dos.
      await h.db.purgeOrphanedAndArchivedListItems(_home);
      expect(await h.item('todo_swimwear'), isNotNull);

      await openArchived(tester);
      expect(find.byKey(V3TodoArchivedPage.pageKey), findsOneWidget);
      expect(find.text('Archived lists'), findsOneWidget);
      expect(find.text('1 list'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Goa packing'), findsOneWidget);
      expect(find.text('2 done · archived 21 Oct'), findsOneWidget);
      expect(find.text(V3TodoArchivedPage.footLine), findsOneWidget);
      expect(find.text('Restore'), findsNothing);

      await tester.tap(find.byKey(V3TodoArchivedPage.bringBackKey('list_goa')));
      await tester.pumpAndSettle();
      expect(find.text('Goa packing is back'), findsOneWidget);
      expect(find.byKey(V3TodoArchivedPage.emptyKey), findsOneWidget);
      expect(h.events.last.type, 'list_updated');
      expect(h.events.last.payload['is_archived'], isFalse);

      await _undo(tester);
      expect(find.text('Goa packing'), findsOneWidget);
      final undone = await (h.db.select(
        h.db.localLists,
      )..where((t) => t.id.equals('list_goa'))).getSingle();
      expect(undone.isArchived, isTrue);

      await tester.tap(find.byKey(V3TodoArchivedPage.bringBackKey('list_goa')));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoPage.chipKey('list_goa')), findsOneWidget);
      expect(await h.item('todo_swimwear'), isNotNull);
    });

    _testPage('empty: the day-one build, None yet, See your lists goes back', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);
      await openArchived(tester);
      expect(find.byKey(V3TodoArchivedPage.emptyKey), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(find.text('Nothing archived yet'), findsOneWidget);
      expect(find.text(V3TodoArchivedPage.emptyLine), findsOneWidget);
      expect(find.text('HOW IT SHOWS'), findsOneWidget);
      expect(find.text('Diwali 2025'), findsOneWidget);
      expect(find.text('Bring back'), findsOneWidget);
      expect(find.byType(V3Illustration), findsOneWidget);
      // The ghost is decoration: never tappable, not read.
      expect(
        find.descendant(
          of: find.byKey(V3EmptyPage.ghostKey),
          matching: find.byType(InkWell),
        ),
        findsNothing,
      );
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Diwali 2025'), findsNothing);
      handle.dispose();
      await tester.tap(find.byKey(V3TodoArchivedPage.seeListsKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TodoArchivedPage.pageKey), findsNothing);
      expect(find.byType(V3TodoPage), findsOneWidget);
    });
  });

  group('V3.19h list names, menu and delete', () {
    test('names: 1 to 40 characters, no duplicates in any case', () {
      expect(todoListNameProblem(''), V3TodoListNameProblem.empty);
      expect(todoListNameProblem('   '), V3TodoListNameProblem.empty);
      expect(todoListNameProblem('a' * 40), isNull);
      expect(todoListNameProblem('a' * 41), V3TodoListNameProblem.tooLong);
      expect(
        todoListNameProblem(' home ', otherNames: ['Home']),
        V3TodoListNameProblem.taken,
      );
      expect(todoListNameProblem('Diwali', otherNames: ['Home']), isNull);
    });

    test('the delete line counts open to-dos', () {
      String body(int open, int all, [String? p = 'Ancy']) =>
          V3TodoDeleteListSheet.bodyFor(
            openCount: open,
            itemCount: all,
            partnerName: p,
          );
      expect(body(2, 4), 'Its 2 open to-dos go too, for both of you.');
      expect(body(3, 3), 'Its 3 open to-dos go too, for both of you.');
      expect(body(1, 2), 'Its 1 open to-do goes too, for both of you.');
      expect(body(0, 2), 'Its to-dos go too, for both of you.');
      expect(body(0, 0), 'It has no to-dos.');
      expect(body(2, 2, null), 'Its 2 open to-dos go too.');
    });

    _testPage('New list: the frame words; empty and duplicate names refused', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h);
      await tester.ensureVisible(find.byKey(V3TodoPage.newListChipKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoPage.newListChipKey));
      await tester.pumpAndSettle();
      expect(find.text('NEW LIST'), findsOneWidget);
      expect(find.text('What’s the list for?'), findsOneWidget);
      expect(find.text('Groceries, Diwali, Goa trip'), findsOneWidget);
      expect(find.text(V3TodoListNameSheet.line), findsOneWidget);
      expect(find.text('Add list'), findsOneWidget);
      V3Button save() =>
          tester.widget<V3Button>(find.byKey(V3TodoListNameSheet.saveKey));
      expect(save().onPressed, isNull);
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), '   ');
      await tester.pump();
      expect(save().onPressed, isNull);
      await tester.enterText(
        find.byKey(V3TodoListNameSheet.fieldKey),
        'goa PACKING',
      );
      await tester.pump();
      expect(find.byKey(V3TodoListNameSheet.takenKey), findsOneWidget);
      expect(find.text(V3TodoListNameSheet.taken), findsOneWidget);
      expect(save().onPressed, isNull);
      await tester.enterText(
        find.byKey(V3TodoListNameSheet.fieldKey),
        'x' * 50,
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(V3TodoListNameSheet.fieldKey),
      );
      expect(field.controller!.text.length, kTodoListNameMax);
      await tester.enterText(
        find.byKey(V3TodoListNameSheet.fieldKey),
        'Diwali',
      );
      await _save(tester);
      expect(find.text('Add to Diwali'), findsOneWidget);
      expect(h.events.last.type, 'list_created');
      expect(h.events.last.payload['name'], 'Diwali');
    });

    _testPage('Rename list: Save; a duplicate is refused', (tester) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));
      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.rename)),
      );
      await tester.pumpAndSettle();
      expect(find.text('RENAME LIST'), findsOneWidget);
      expect(find.text(V3TodoListNameSheet.line), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      await tester.enterText(
        find.byKey(V3TodoListNameSheet.fieldKey),
        'General',
      );
      await tester.pump();
      expect(find.text(V3TodoListNameSheet.taken), findsOneWidget);
      expect(
        tester
            .widget<V3Button>(find.byKey(V3TodoListNameSheet.saveKey))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), '');
      await tester.pump();
      expect(
        tester
            .widget<V3Button>(find.byKey(V3TodoListNameSheet.saveKey))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), 'Goa');
      await _save(tester);
      expect(h.events.last.type, 'list_renamed');
      expect(h.events.last.payload['name'], 'Goa');
      expect(find.text('Add to Goa'), findsOneWidget);
    });

    _testPage('the menu: Delete list last, 48 high, read as destructive', (
      tester,
    ) async {
      final h = await _Harness.create();
      addTearDown(h.db.close);
      await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_goa'));
      await tester.tap(find.byKey(V3TodoPage.listMenuKey));
      await tester.pumpAndSettle();
      final tops = [
        for (final a in V3TodoListAction.values)
          tester.getTopLeft(find.byKey(V3TodoListMenuSheet.actionKey(a))).dy,
      ];
      expect(V3TodoListAction.values.last, V3TodoListAction.delete);
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]));
      }
      for (final a in V3TodoListAction.values) {
        expect(
          tester.getSize(find.byKey(V3TodoListMenuSheet.actionKey(a))).height,
          greaterThanOrEqualTo(48),
        );
      }
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Delete list, destructive'), findsOneWidget);
      handle.dispose();
    });

    for (final (open, all) in const [(0, 2), (3, 3)]) {
      _testPage('delete a list with $open open: says so, then its to-dos go', (
        tester,
      ) async {
        final h = await _Harness.create();
        addTearDown(h.db.close);
        final t0 = DateTime.utc(2026, 10, 1);
        await h.db
            .into(h.db.localLists)
            .insert(
              LocalListsCompanion.insert(
                id: 'list_x',
                homeId: _home,
                name: 'Diwali',
                createdAt: t0,
                createdBy: _you,
                sortOrder: const Value(9),
              ),
            );
        for (var i = 0; i < all; i++) {
          await h.db
              .into(h.db.localListItems)
              .insert(
                LocalListItemsCompanion.insert(
                  id: 'x_$i',
                  homeId: _home,
                  listId: 'list_x',
                  title: 'Thing $i',
                  createdAt: t0,
                  createdBy: _you,
                  isCompleted: Value(i >= open),
                ),
              );
        }
        await _pump(tester, h, page: const V3TodoPage(initialListId: 'list_x'));
        await tester.tap(find.byKey(V3TodoPage.listMenuKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.delete)),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            open == 0
                ? 'Its to-dos go too, for both of you.'
                : 'Its 3 open to-dos go too, for both of you.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3TodoDeleteListSheet.confirmKey));
        await tester.pumpAndSettle();
        await tester.pump(PendingDeleteService.defaultToastDuration);
        await tester.pumpAndSettle();
        final left = await (h.db.select(
          h.db.localListItems,
        )..where((t) => t.listId.equals('list_x'))).get();
        expect(left, isEmpty);
        expect(h.events.last.type, 'list_deleted');
        for (var i = 0; i < all; i++) {
          expect(await h.db.isTombstoned('x_$i'), isTrue);
        }
      });
    }

    test('two viewers: the other phone applies create, rename, archive, '
        'bring back and delete', () async {
      final other = AppDatabase(NativeDatabase.memory());
      addTearDown(other.close);
      await V3MoreFixture.today().insertInto(other);
      final store = LocalStateStoreImpl(other);
      var at = DateTime.utc(2026, 10, 21, 10);
      Future<void> apply(String type, Map<String, dynamic> p) {
        at = at.add(const Duration(minutes: 1));
        return store.applyEvent(
          homeId: _home,
          eventType: type,
          payload: p,
          timestamp: at,
          authorId: _ancy,
        );
      }

      Future<LocalList?> list(String id) => (other.select(
        other.localLists,
      )..where((t) => t.id.equals(id))).getSingleOrNull();

      await apply('list_created', {
        'id': 'l1',
        'home_id': _home,
        'name': 'Diwali',
      });
      expect((await list('l1'))!.name, 'Diwali');
      await apply('list_renamed', {
        'id': 'l1',
        'home_id': _home,
        'name': 'Diwali 2026',
      });
      expect((await list('l1'))!.name, 'Diwali 2026');

      await apply('list_updated', {
        'id': 'list_goa',
        'home_id': _home,
        'is_archived': true,
      });
      expect((await list('list_goa'))!.isArchived, isTrue);
      final archived = await other.watchArchivedListsDone(_home).first;
      expect(archived.single.$1.id, 'list_goa');
      expect(archived.single.$2, 2);
      final dates = await other.watchListArchivedAt(_home).first;
      expect(dates['list_goa']!.isAtSameMomentAs(at), isTrue);
      await apply('list_updated', {
        'id': 'list_goa',
        'home_id': _home,
        'is_archived': false,
      });
      expect((await list('list_goa'))!.isArchived, isFalse);

      await apply('list_deleted', {'id': 'list_goa', 'home_id': _home});
      await other.customSelect('SELECT 1').get();
      expect(await list('list_goa'), isNull);
      final items = await (other.select(
        other.localListItems,
      )..where((t) => t.listId.equals('list_goa'))).get();
      expect(items, isEmpty);
    });
  });

  group('V3.9f frame match (486:33108)', () {
    for (final (width, expected) in const [(393.0, 340.0), (320.0, 280.0)]) {
      _testPage('the Goa packing bar is ${expected.toInt()} wide at '
          '${width.toInt()}', (tester) async {
        final h = await _Harness.create();
        addTearDown(h.db.close);
        await _pump(
          tester,
          h,
          page: const V3TodoPage(initialListId: 'list_goa'),
          size: Size(width, 852),
        );
        final bar = find.descendant(
          of: find.byKey(V3TodoPage.progressKey),
          matching: find.byType(Row),
        );
        expect(tester.getSize(bar.first).width, expected);
        expect(tester.getTopLeft(bar.first).dx, 20);
        // Four segments of 82 with 4 between, as in the frame.
        if (width == 393) {
          final segs = find.descendant(
            of: bar.first,
            matching: find.byType(Container),
          );
          expect(tester.getSize(segs.first).width, 82);
        }
      });
    }
  });
}
