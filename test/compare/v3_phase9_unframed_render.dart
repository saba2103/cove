// V3.9j item 5: 393-wide renders of the Phase 9 screens built without a
// design. Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run by hand:
//   flutter test --update-goldens test/compare/v3_phase9_unframed_render.dart
// Writes PNGs (light, 393 x 852, 1x, fixture data) to
// build/compare/V3.9j/unframed/.
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/changelog/changelog_screen.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;

const String kOut = '../../build/compare/V3.9j/unframed';
const Size kSize = Size(393, 852);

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

class _Settings extends V3CategorySettingsNotifier {
  @override
  V3CategorySettings build() {
    setV3CustomCategorySwatches({'books': V3CategorySwatch.fuel});
    return const V3CategorySettings(
      custom: [V3CustomCategory(name: 'Books', swatch: V3CategorySwatch.fuel)],
      hidden: {'pets'},
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  List<Override> overrides, {
  Size size = kSize,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: page),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('$kOut/$name.png'),
);

Future<List<Override>> _todo(WidgetTester tester) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await tester.runAsync(() => V3MoreFixture.today().insertInto(db));
  return [
    appDatabaseProvider.overrideWithValue(db),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    authProvider.overrideWith(_FixedAuth.new),
    v3HomeHeaderProvider.overrideWithValue(
      const V3HomeHeaderData(
        viewer: V3AvatarPerson(name: 'Saba'),
        partner: V3AvatarPerson(name: 'Ancy'),
        currentUserId: V3MoreFixture.youId,
        partnerUserId: V3MoreFixture.ancyId,
      ),
    ),
    homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
    coveEmitActionProvider.overrideWithValue(({
      required String eventType,
      required Map<String, dynamic> payload,
      String? targetHomeId,
    }) async {
      await LocalStateStoreImpl(db).applyEvent(
        homeId: V3MoreFixture.homeId,
        eventType: eventType,
        payload: payload,
        timestamp: V3MoreFixture.now.toUtc(),
        authorId: V3MoreFixture.youId,
      );
    }),
  ];
}

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues(<String, Object>{
      V3ShellFlagNotifier.prefKey: true,
    });
    V3ShellFlagNotifier.cachedInitialValue = true;
    V3CategorySettingsNotifier.resetTestState();
  });
  tearDown(V3ShellFlagNotifier.resetTestState);

  testWidgets('old cove switch: About, then the confirm sheet', (tester) async {
    await _pump(tester, const V3ProfilePage(), profileOverrides(),
        size: const Size(393, 2600));
    await tester.tap(find.text('About Cove'));
    await tester.pumpAndSettle();
    await _shot('v3_9f_about');
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.byKey(ChangelogScreen.versionKey));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    await _shot('v3_9f_old_cove_confirm');
  });

  testWidgets('profile: Home row invite by code, Categories row', (tester) async {
    await _pump(tester, const V3ProfilePage(), profileOverrides(),
        size: const Size(393, 2600));
    await _shot('v3_9f_profile');
  });

  testWidgets('to-do list menu with Archived, the archived page', (
    tester,
  ) async {
    final o = await _todo(tester);
    await _pump(tester, const V3TodoPage(initialListId: 'list_goa'), o);
    await tester.tap(find.byKey(V3TodoPage.listMenuKey));
    await tester.pumpAndSettle();
    await _shot('v3_9f_list_menu');
    await tester.tap(
      find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archive)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3TodoPage.listMenuKey));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archived)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(V3TodoArchivedPage.pageKey), findsOneWidget);
    await _shot('v3_9f_archived_lists');
    await tester.tap(find.byKey(V3TodoArchivedPage.bringBackKey('list_goa')));
    await tester.pumpAndSettle();
    await _shot('v3_9f_archived_lists_empty');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('categories page and New category sheet', (tester) async {
    final f = V3SpendFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(tester, const V3CategoriesPage(), [
        ...f.providerOverrides(customCategories: const ['Shopping']),
        v3CategorySettingsProvider.overrideWith(_Settings.new),
      ]);
      await _shot('v3_9g_categories');
      await tester.scrollUntilVisible(
        find.byKey(V3CategoriesPage.addKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(V3CategoriesPage.addKey));
      await tester.pumpAndSettle();
      await _shot('v3_9g_new_category_sheet');
    });
  });
}
