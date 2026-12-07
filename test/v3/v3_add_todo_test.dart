import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_add_picker_sheet.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/todo_widget.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/todo_providers.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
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
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: _you, email: 'you@example.com'),
  );
}

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: _you,
  partnerUserId: _ancy,
);

/// Writes go through the real projection over an in-memory database.
class _Harness {
  final AppDatabase db;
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
      await LocalStateStoreImpl(db).applyEvent(
        homeId: _home,
        eventType: eventType,
        payload: payload,
        timestamp: _now.toUtc(),
        authorId: _you,
      );
    }),
  ];

  Future<List<LocalListItem>> itemsTitled(String title) =>
      (db.select(db.localListItems)..where((t) => t.title.equals(title))).get();

  Future<List<LocalList>> listsNamed(String name) =>
      (db.select(db.localLists)..where((t) => t.name.equals(name))).get();
}

const _openPicker = ValueKey<String>('test_open_picker');
const _openSheet = ValueKey<String>('test_open_sheet');

Future<void> _pump(WidgetTester tester, _Harness h, Widget child) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(const Size(393, 852));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(393, 852),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A page with a button for the Add picker and one for the sheet on its own.
Widget _launcher() => Scaffold(
  body: Builder(
    builder: (context) => Column(
      children: [
        TextButton(
          key: _openPicker,
          onPressed: () => V3AddFlow.show(context),
          child: const Text('picker'),
        ),
        TextButton(
          key: _openSheet,
          onPressed: () => V3AddTodoSheet.show(context),
          child: const Text('sheet'),
        ),
      ],
    ),
  ),
);

bool _selected(WidgetTester tester, String listId) => tester
    .widget<V3Chip>(find.byKey(V3AddTodoSheet.chipKey(listId)))
    .selected;

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(V3AddTodoSheet.fieldKey), text);
  await tester.pump(kDoubleTapTimeout);
}

Future<void> _tapAdd(WidgetTester tester) async {
  await tester.tap(find.byKey(V3AddTodoSheet.addKey));
  await tester.pumpAndSettle();
}

void _testSheet(String name, Future<void> Function(WidgetTester) body) {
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

  group('Add a to-do (V3.8d)', () {
    _testSheet('the Add picker\'s To-do tile opens it; Add adds and closes', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openPicker));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AddType.todo.tileKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3AddTodoSheet), findsOneWidget);
      expect(find.text('What needs doing?'), findsOneWidget);
      expect(find.text('+ New list'), findsOneWidget);
      // Nothing remembered yet: the first list.
      expect(_selected(tester, 'list_general'), isTrue);

      await tester.tap(find.byKey(V3AddTodoSheet.chipKey('list_groceries')));
      await tester.pump();
      await _type(tester, 'Buy Lyla and Cabo’s food');
      await _tapAdd(tester);

      expect(find.byType(V3AddTodoSheet), findsNothing);
      expect(find.text('Added Buy Lyla and Cabo’s food'), findsOneWidget);
      final added = await h.itemsTitled('Buy Lyla and Cabo’s food');
      expect(added.single.listId, 'list_groceries');
      expect(added.single.isCompleted, isFalse);
    });

    _testSheet('the To-do page\'s + opens it on the selected list', (
      tester,
    ) async {
      final h = await _Harness.create();
      SharedPreferences.setMockInitialValues(<String, Object>{
        V3TodoLastListNotifier.prefsKey: 'list_general',
      });
      await _pump(tester, h, const V3TodoPage());
      await tester.tap(find.byKey(V3TodoPage.chipKey('list_goa')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3TodoPage.plusKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3AddTodoSheet), findsOneWidget);
      expect(_selected(tester, 'list_goa'), isTrue);
      expect(_selected(tester, 'list_general'), isFalse);

      await _type(tester, 'Hat');
      await _tapAdd(tester);
      expect((await h.itemsTitled('Hat')).single.listId, 'list_goa');
      expect(find.text('Added Hat'), findsOneWidget);
    });

    _testSheet('Home\'s To-do widget opens it, and reads the same lists', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(
        tester,
        h,
        Consumer(
          builder: (context, ref, _) => Scaffold(
            body: V3TodoWidget(data: ref.watch(v3TodoWidgetDataProvider)),
          ),
        ),
      );

      // Real open count across the lists, first items in list order.
      expect(find.text('4 OPEN', findRichText: true), findsOneWidget);
      expect(find.text('Gas cylinder'), findsOneWidget);
      expect(find.text('Atta, 5 kg'), findsOneWidget);
      expect(find.text('Swimwear'), findsNothing);

      await tester.tap(find.byKey(V3TodoWidget.addRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AddTodoSheet), findsOneWidget);
      expect(_selected(tester, 'list_general'), isTrue);

      await _type(tester, 'Descale the kettle');
      await _tapAdd(tester);
      expect(find.text('5 OPEN', findRichText: true), findsOneWidget);
    });

    _testSheet('the list chosen last is remembered on this phone', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AddTodoSheet.chipKey('list_goa')));
      await tester.pump();
      await _type(tester, 'Sunglasses');
      await _tapAdd(tester);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(V3TodoLastListNotifier.prefsKey), 'list_goa');

      // Opened again (any entry point but the page's +): Goa packing.
      await tester.tap(find.byKey(_openPicker));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AddType.todo.tileKey));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'list_goa'), isTrue);
    });

    _testSheet('a fresh start reads the remembered list from the phone', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        V3TodoLastListNotifier.prefsKey: 'list_groceries',
      });
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'list_groceries'), isTrue);
    });

    _testSheet('a sheet dismissed by mistake keeps what was typed', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      await _type(tester, 'Renew the gym pass');

      // Drag-handle tap, then system back: each asks first.
      for (final dismiss in <Future<void> Function()>[
        () => tester.tap(find.byKey(const ValueKey('v3_sheet_grabber'))),
        () async {
          await tester.binding.handlePopRoute();
        },
      ]) {
        await dismiss();
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddTodoSheet), findsOneWidget);
        expect(find.text('Renew the gym pass'), findsOneWidget);
      }
      expect(await h.itemsTitled('Renew the gym pass'), isEmpty);

      // Discard closes it and writes nothing.
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AddTodoSheet), findsNothing);
      expect(await h.itemsTitled('Renew the gym pass'), isEmpty);
    });

    _testSheet('an empty sheet closes at once; Add with nothing says so', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      // Untouched: closes at once.
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsNothing);
      expect(find.byType(V3AddTodoSheet), findsNothing);

      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      await _tapAdd(tester);
      expect(find.text('Type what needs doing'), findsOneWidget);
      expect(find.byType(V3AddTodoSheet), findsOneWidget);

      // V3.14a: a tap inside counts as a change, so closing now asks.
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AddTodoSheet), findsNothing);
    });

    _testSheet('"+ New list" asks for the name in place and selects it', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      await _type(tester, 'Paracetamol');

      await tester.tap(find.byKey(V3AddTodoSheet.newListKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddTodoSheet.newListFieldKey), findsOneWidget);
      expect(find.text('List name'), findsOneWidget);
      // Still the same sheet, and the to-do text is kept.
      expect(find.text('Paracetamol'), findsOneWidget);

      await tester.enterText(
        find.byKey(V3AddTodoSheet.newListFieldKey),
        'Pharmacy',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final made = (await h.listsNamed('Pharmacy')).single;
      expect(find.byKey(V3AddTodoSheet.newListFieldKey), findsNothing);
      expect(find.byKey(V3AddTodoSheet.newListKey), findsOneWidget);
      expect(_selected(tester, made.id), isTrue);
      expect(made.sortOrder, 3);

      await _tapAdd(tester);
      expect((await h.itemsTitled('Paracetamol')).single.listId, made.id);
    });

    _testSheet('no lists yet: General is chosen and made on the first add', (
      tester,
    ) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      await _pump(tester, h, _launcher());
      await tester.tap(find.byKey(_openSheet));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddTodoSheet.generalChipKey), findsOneWidget);

      await _type(tester, 'Gas cylinder');
      await _tapAdd(tester);
      final general = (await h.listsNamed('General')).single;
      expect((await h.itemsTitled('Gas cylinder')).single.listId, general.id);
    });
  });

  group('Fill the gaps reads the lists (V3.8d)', () {
    _testSheet('every to-do in a shown list, with its estimate and state', (
      tester,
    ) async {
      final h = await _Harness.create();
      late ProviderContainer container;
      await _pump(
        tester,
        h,
        Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            ref.watch(v3CalendarGapTodosProvider);
            return const SizedBox();
          },
        ),
      );
      final todos = {
        for (final t in container.read(v3CalendarGapTodosProvider)) t.id: t,
      };
      expect(todos['todo_gas']!.estimateMinutes, 5);
      expect(todos['todo_gas']!.isDone, isFalse);
      expect(todos['todo_atta']!.estimateMinutes, 15);
      expect(todos['todo_parcel']!.isDone, isTrue);
      expect(todos['todo_swimwear']!.estimateMinutes, isNull);
    });
  });
}
