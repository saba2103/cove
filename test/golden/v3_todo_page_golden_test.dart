import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: V3MoreFixture.youId, email: 'you@example.com'),
  );
}

List<Override> todoGoldenOverrides(V3MoreFixture m, {bool loading = false}) =>
    <Override>[
      authProvider.overrideWith(_FixedAuth.new),
      v3HomeHeaderProvider.overrideWithValue(
        const V3HomeHeaderData(
          viewer: V3AvatarPerson(name: 'Saba'),
          partner: V3AvatarPerson(name: 'Ancy'),
          currentUserId: V3MoreFixture.youId,
          partnerUserId: V3MoreFixture.ancyId,
        ),
      ),
      activeHomeListsProvider.overrideWithValue(
        loading
            ? const AsyncLoading<List<LocalList>>()
            : AsyncData<List<LocalList>>(m.lists),
      ),
      activeHomeAllListItemsProvider.overrideWithValue(
        loading
            ? const AsyncLoading<List<LocalListItem>>()
            : AsyncData<List<LocalListItem>>(m.items),
      ),
    ];

/// To-do page (`V3.8c`): one golden a frame at 393 and 320, 1x and 2x.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];
  final cases = <String, (Widget, V3MoreFixture Function(), bool)>{
    // 486:33064
    'v3_todo_general': (
      const V3TodoPage(),
      V3MoreFixture.today,
      false,
    ),
    // 486:33108
    'v3_todo_goa_packing': (
      const V3TodoPage(initialListId: 'list_goa'),
      V3MoreFixture.today,
      false,
    ),
    // 486:36075
    'v3_todo_day_one': (const V3TodoPage(), V3MoreFixture.dayOne, false),
    'v3_todo_loading': (const V3TodoPage(), V3MoreFixture.today, true),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      final (page, fixture, loading) = e.value;
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        page,
        widths: widths,
        overrides: todoGoldenOverrides(fixture(), loading: loading),
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }
}
