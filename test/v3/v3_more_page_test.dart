import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// The frame's day (Wed 21 Oct 2026, placeholder) for both fixtures.
final DateTime _now = V3MoreFixture.now;

/// Today's viewer entry, removed for the frame's "How was today?" state.
const String _todayEntryId = 'mood_${V3MoreFixture.youId}_2026-10-21';

/// Overrides for the More page: account fixture streams plus the More
/// fixture's rows through the real count providers.
List<Override> _overrides({
  required V3AccountFixture accounts,
  V3MoreFixture? more,
  bool keepTodayEntry = true,
  bool loading = false,
  bool showUnshipped = true,
  V3DocumentsAccess access = V3DocumentsAccess.available,
}) {
  final m = more ?? V3MoreFixture.dayOne();
  return <Override>[
    ...accounts.providerOverrides(),
    v3MoreShowUnshippedProvider.overrideWithValue(showUnshipped),
    v3DocumentsAccessProvider.overrideWithValue(access),
    activeHomeAllListItemsProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalListItem>>()
          : AsyncData<List<LocalListItem>>(m.items),
    ),
    v3MoreMoodEntriesProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalMoodEntry>>()
          : AsyncData<List<LocalMoodEntry>>([
              for (final e in m.moodEntries)
                if (keepTodayEntry || e.id != _todayEntryId) e,
            ]),
    ),
    v3MorePapersProvider.overrideWithValue(
      loading
          ? const AsyncLoading<List<LocalPaper>>()
          : AsyncData<List<LocalPaper>>(m.papers),
    ),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  Widget home = const V3MorePage(),
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _lineOf(WidgetTester tester, V3MoreDoor door) {
  final card = tester.widget<V3MoreDoorCard>(
    find.byKey(V3MorePage.doorKey(door)),
  );
  return card.line ?? '';
}

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: V3MoreFixture.youId, email: 'you@example.com'),
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3MoreStatementLaterNotifier.resetTestState();
  });

  group('Counts from the records (V3.8b item 1)', () {
    test('the database streams give the fixture counts', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final fixture = V3MoreFixture.today();
      await fixture.insertInto(db);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeHomeIdProvider.overrideWith(_FixedHomeId.new),
          authProvider.overrideWith(_FixedAuth.new),
          homeClockNowProvider.overrideWithValue(_now),
        ],
      );
      addTearDown(container.dispose);

      container.listen(activeHomeAllListItemsProvider, (_, _) {});
      container.listen(v3MoreMoodEntriesProvider, (_, _) {});
      container.listen(v3MorePapersProvider, (_, _) {});
      await container.read(activeHomeAllListItemsProvider.future);
      await container.read(v3MoreMoodEntriesProvider.future);
      await container.read(v3MorePapersProvider.future);

      final open = fixture.items.where((i) => !i.isCompleted).length;
      expect(container.read(v3MoreOpenTodosProvider).value, open);
      expect(container.read(v3MoreMoodCheckedInTodayProvider).value, isTrue);
      final counts = container.read(v3MorePaperCountsProvider).value!;
      expect(counts.papers, fixture.papers.length);
      // Due: ends on or before 20 Nov 2026 (30 days), expired included.
      final due = fixture.papers
          .where(
            (p) => p.endsOn != null && p.endsOn!.compareTo('2026-11-20') <= 0,
          )
          .length;
      expect(counts.due, due);
      expect(due, greaterThan(0));
    });

    test('Mood says "Checked in" once today\'s check-in is saved '
        '(Saba, 4 Dec 2026)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final base = V3MoreFixture.today();
      await base.insertInto(db);
      await (db.delete(db.localMoodEntries)
            ..where((t) => t.id.equals(_todayEntryId)))
          .go();

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeHomeIdProvider.overrideWith(_FixedHomeId.new),
          authProvider.overrideWith(_FixedAuth.new),
          homeClockNowProvider.overrideWithValue(_now),
        ],
      );
      addTearDown(container.dispose);
      container.listen(v3MoreMoodEntriesProvider, (_, _) {});
      await container.read(v3MoreMoodEntriesProvider.future);
      expect(container.read(v3MoreMoodCheckedInTodayProvider).value, isFalse);

      final writer = MoreWriter(
        db: db,
        dispatch: ({required eventType, required payload, homeId}) async {},
      );
      final entry = base.moodEntries.firstWhere((e) => e.id == _todayEntryId);
      await writer.saveMoodEntry(entry.copyWith(isShared: false));
      await pumpEventQueue();
      expect(container.read(v3MoreMoodCheckedInTodayProvider).value, isTrue);
    });

    testWidgets('the cards show real counts, never the frame figures', (
      tester,
    ) async {
      final more = V3MoreFixture.today();
      final accounts = V3AccountFixtures.today();
      await _pump(tester, _overrides(accounts: accounts, more: more));

      final open = more.items.where((i) => !i.isCompleted).length;
      expect(_lineOf(tester, V3MoreDoor.todo), '$open open');
      expect(_lineOf(tester, V3MoreDoor.mood), 'Checked in');
      expect(
        _lineOf(tester, V3MoreDoor.documents),
        startsWith('${more.papers.length} documents · '),
      );
      final overview = accounts.accounts.where((a) => a.closedAt == null);
      final cards = overview.where((a) => a.kind == 'card').length;
      final banks = overview.where((a) => a.kind == 'bank').length;
      expect(
        _lineOf(tester, V3MoreDoor.accounts),
        '$cards ${cards == 1 ? 'card' : 'cards'} · '
        '$banks ${banks == 1 ? 'account' : 'accounts'}',
      );
      expect(find.textContaining(', privacy, reminders'), findsOneWidget);
      expect(find.textContaining('The Nest'), findsNothing);
    });

    testWidgets('Mood asks "How was today?" until today has an entry', (
      tester,
    ) async {
      await _pump(
        tester,
        _overrides(
          accounts: V3AccountFixtures.today(),
          more: V3MoreFixture.today(),
          keepTodayEntry: false,
        ),
      );
      expect(_lineOf(tester, V3MoreDoor.mood), 'How was today?');
    });

    testWidgets('nothing yet (day one)', (tester) async {
      await _pump(tester, _overrides(accounts: V3AccountFixtures.dayOne()));
      // V3.19i, 692:46500: each card says what to add first.
      expect(_lineOf(tester, V3MoreDoor.todo), 'Nothing on the list yet');
      expect(_lineOf(tester, V3MoreDoor.mood), 'Check in tonight');
      expect(_lineOf(tester, V3MoreDoor.documents), 'Add your first document');
      expect(
        _lineOf(tester, V3MoreDoor.accounts),
        'Add a card or an account',
      );
      expect(find.byKey(V3MorePage.statementCardKey), findsNothing);
    });

    // V3.21s: the longest new singular at 320 wide and 200% text.
    testWidgets('nothing yet at 320 wide and 200% text: "Add your first '
        'document" fits', (tester) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.dayOne()),
        size: const Size(320, 1800),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(_lineOf(tester, V3MoreDoor.documents), 'Add your first document');
      expect(find.textContaining('paper'), findsNothing);
    });

    testWidgets('partly filled: cards with data show their count, the rest '
        'say what to add first', (tester) async {
      final today = V3MoreFixture.today();
      final partly = V3MoreFixture(
        lists: today.lists,
        items: today.items,
        moodEntries: const [],
        goodThings: const [],
        moodAttachments: const [],
        folders: today.folders,
        papers: today.papers,
        paperVersions: today.paperVersions,
        paperFiles: today.paperFiles,
      );
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.dayOne(), more: partly),
      );
      expect(_lineOf(tester, V3MoreDoor.todo), isNot('Nothing on the list yet'));
      expect(_lineOf(tester, V3MoreDoor.mood), 'Check in tonight');
      expect(_lineOf(tester, V3MoreDoor.documents), isNot('Add your first document'));
      expect(
        _lineOf(tester, V3MoreDoor.accounts),
        'Add a card or an account',
      );
    });

    testWidgets('full: no card says what to add first; accounts count '
        '"6 cards · 4 accounts"', (tester) async {
      await _pump(
        tester,
        _overrides(
          accounts: V3AccountFixtures.passbooks(),
          more: V3MoreFixture.today(),
        ),
      );
      for (final d in V3MoreDoor.values) {
        expect(
          [
            'Nothing on the list yet',
            'Check in tonight',
            'Add your first document',
            'Add a card or an account',
          ],
          isNot(contains(_lineOf(tester, d))),
        );
      }
      expect(_lineOf(tester, V3MoreDoor.accounts), '6 cards · 4 accounts');
    });

    testWidgets('loading shows the cards without a line', (tester) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.today(), loading: true),
      );
      expect(_lineOf(tester, V3MoreDoor.todo), isEmpty);
      expect(_lineOf(tester, V3MoreDoor.mood), isEmpty);
      expect(_lineOf(tester, V3MoreDoor.documents), isEmpty);
      expect(find.byKey(V3MorePage.profileRowKey), findsOneWidget);
    });

    testWidgets('offline: the page reads only this phone, so counts stay', (
      tester,
    ) async {
      // No relay, no partner, no sync engine in the overrides: every line
      // still comes from the local records.
      final more = V3MoreFixture.today();
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.today(), more: more),
      );
      expect(
        _lineOf(tester, V3MoreDoor.todo),
        '${more.items.where((i) => !i.isCompleted).length} open',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Documents says when it cannot open on this device', (
      tester,
    ) async {
      await _pump(
        tester,
        _overrides(
          accounts: V3AccountFixtures.today(),
          access: V3DocumentsAccess.noScreenLock,
        ),
      );
      expect(
        _lineOf(tester, V3MoreDoor.documents),
        'Set a screen lock on this phone to keep documents safe.',
      );
      await _pump(
        tester,
        _overrides(
          accounts: V3AccountFixtures.today(),
          access: V3DocumentsAccess.web,
        ),
      );
      expect(
        _lineOf(tester, V3MoreDoor.documents),
        'Available in the Cove Android app',
      );
    });
  });

  group('Statement check nudge', () {
    testWidgets('shows while a statement waits and "Later" hides it', (
      tester,
    ) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementIn()),
      );
      expect(find.byKey(V3MorePage.statementCardKey), findsOneWidget);
      expect(find.text('HDFC Regalia’s statement is in.'), findsOneWidget);
      expect(find.text('STATEMENT CHECK'), findsOneWidget);

      await tester.tap(find.byKey(V3MorePage.laterKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MorePage.statementCardKey), findsNothing);

      // Put off for that statement only: a new page still keeps it hidden.
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementIn()),
      );
      expect(find.byKey(V3MorePage.statementCardKey), findsNothing);
    });

    testWidgets('"Later" shows a small Undo toast; Undo brings it back '
        '(Saba, 4 Dec 2026)', (tester) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementIn()),
      );
      await tester.tap(find.byKey(V3MorePage.laterKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MorePage.statementCardKey), findsNothing);
      expect(find.text(V3MorePage.laterToastMessage), findsOneWidget);
      expect(V3MorePage.laterToastMessage, 'Hidden for this statement');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MorePage.statementCardKey), findsOneWidget);

      // Undo is kept: a new page shows the card too.
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementIn()),
      );
      expect(find.byKey(V3MorePage.statementCardKey), findsOneWidget);
    });

    testWidgets('a checked statement shows no nudge', (tester) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementNotIn()),
      );
      expect(find.byKey(V3MorePage.statementCardKey), findsNothing);
    });

    testWidgets('"Check it" opens the Phase 5 sheet', (tester) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.statementIn()),
      );
      await tester.tap(find.byKey(V3MorePage.checkItKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3StatementCheckSheet), findsOneWidget);
    });
  });

  group('Navigation and back (V3.8b items 2 and 4)', () {
    testWidgets('Documents opens the Documents page behind its lock; back returns', (
      tester,
    ) async {
      await _pump(tester, _overrides(accounts: V3AccountFixtures.today()));
      await tester.tap(find.byKey(V3MorePage.doorKey(V3MoreDoor.documents)));
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsNothing);
      expect(find.byType(V3MorePage), findsOneWidget);
    });

    testWidgets('To-do lists opens the To-do page; back returns', (
      tester,
    ) async {
      await _pump(tester, _overrides(accounts: V3AccountFixtures.today()));
      await tester.tap(find.byKey(V3MorePage.doorKey(V3MoreDoor.todo)));
      await tester.pumpAndSettle();
      expect(find.byType(V3TodoPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3TodoPage), findsNothing);
      expect(find.byType(V3MorePage), findsOneWidget);
    });

    testWidgets('Accounts and cards opens the Phase 5 page; back returns', (
      tester,
    ) async {
      await _pump(tester, _overrides(accounts: V3AccountFixtures.today()));
      await tester.tap(find.byKey(V3MorePage.doorKey(V3MoreDoor.accounts)));
      await tester.pumpAndSettle();
      expect(find.byType(V3AccountsAndCardsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3AccountsAndCardsPage), findsNothing);
      expect(find.byType(V3MorePage), findsOneWidget);
    });

    testWidgets('the photo and the row open Profile and settings', (
      tester,
    ) async {
      var opened = 0;
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.today()),
        home: V3MorePage(onOpenProfile: () => opened++),
      );
      await tester.tap(find.byKey(V3MorePage.profileButtonKey));
      await tester.tap(find.byKey(V3MorePage.profileRowKey));
      expect(opened, 2);
    });

    testWidgets('release builds hide cards whose page has not shipped', (
      tester,
    ) async {
      await _pump(
        tester,
        _overrides(accounts: V3AccountFixtures.today(), showUnshipped: false),
      );
      for (final door in V3MoreDoor.values) {
        expect(
          find.byKey(V3MorePage.doorKey(door)),
          V3MorePage.shippedDoors.contains(door)
              ? findsOneWidget
              : findsNothing,
        );
      }
    });
  });

  group('Text at 200 percent', () {
    for (final width in [393.0, 320.0]) {
      testWidgets('no overflow at $width wide', (tester) async {
        await _pump(
          tester,
          _overrides(
            accounts: V3AccountFixtures.statementIn(),
            more: V3MoreFixture.today(),
          ),
          size: Size(width, 852),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Accounts & cards'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(V3MorePage.profileRowKey),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(V3MorePage.profileRowKey), findsOneWidget);
      });
    }
  });
}
