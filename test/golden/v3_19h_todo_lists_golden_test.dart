import 'package:clock/clock.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/todo_data.dart';
import 'package:cove/v3/more/todo_providers.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';
import 'v3_todo_page_golden_test.dart' show todoGoldenOverrides;

// V3.19h: To-do lists. New list 692:46154, Rename list 692:46171, List menu
// 692:46186, Delete this list (692:46201), A to-do's details 692:46267,
// Archived lists 692:46215 and its empty page 692:46241, at 393 and 320
// (320 by 568 at 200 percent for the a11y check).

const _sizes = [Size(393, 852), Size(320, 568)];
const _scales = [1.0, 2.0];

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

void main() {
  final m = V3MoreFixture.today();
  final overrides = todoGoldenOverrides(m);
  final clock = Clock.fixed(V3MoreFixture.now);

  Future<void> popup(
    WidgetTester tester,
    String name,
    void Function(BuildContext) open,
  ) => v3ScreenGoldenMatrix(
    tester,
    name,
    _Opener(open),
    widths: _sizes,
    textScales: _scales,
    overrides: overrides,
    clock: clock,
  );

  testWidgets('New list', (tester) async {
    await popup(
      tester,
      'v3_19h_new_list',
      (c) => V3TodoListNameSheet.show(c),
    );
  });

  testWidgets('Rename list', (tester) async {
    await popup(
      tester,
      'v3_19h_rename_list',
      (c) => V3TodoListNameSheet.show(c, initial: 'Home'),
    );
  });

  testWidgets('List menu', (tester) async {
    await popup(
      tester,
      'v3_19h_list_menu',
      (c) => V3TodoListMenuSheet.show(c, listName: 'Home', openCount: 2),
    );
  });

  testWidgets('Delete this list', (tester) async {
    await popup(
      tester,
      'v3_19h_delete_list',
      (c) => V3TodoDeleteListSheet.show(
        c,
        listName: 'Home',
        openCount: 2,
        itemCount: 4,
        partnerName: 'Ancy',
      ),
    );
  });

  testWidgets("A to-do's details", (tester) async {
    final item = m.items.firstWhere((i) => i.id == 'todo_gas');
    await popup(
      tester,
      'v3_19h_todo_details',
      (c) => V3ItemSheet.show(
        c,
        V3TodoItem.page(
          item: item.copyWith(
            notes: const Value('Book on the HP app, refill number 8821'),
          ),
          lists: m.lists,
          viewerId: V3MoreFixture.youId,
          partnerId: V3MoreFixture.ancyId,
          partnerName: 'Ancy',
          you: const V3AvatarPerson(name: 'Saba'),
          partner: const V3AvatarPerson(name: 'Ancy'),
          addedBy: 'you',
          today: V3MoreFixture.now,
          onSave: (_) async => null,
          onDelete: () async {},
        ),
        editFirst: true,
      ),
    );
  });

  final list = m.lists.first;
  final rows = [
    V3ArchivedTodoList(
      list: list.copyWith(id: 'a1', name: 'Diwali 2025'),
      done: 12,
      archivedAt: DateTime(2025, 11, 15),
    ),
    V3ArchivedTodoList(
      list: list.copyWith(id: 'a2', name: 'Moving house'),
      done: 31,
      archivedAt: DateTime(2026, 6, 2),
    ),
  ];
  for (final (name, data) in [
    ('v3_19h_archived_lists', rows),
    ('v3_19h_archived_lists_empty', const <V3ArchivedTodoList>[]),
  ]) {
    testWidgets(name, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        name,
        const V3TodoArchivedPage(),
        widths: _sizes,
        textScales: _scales,
        overrides: [
          ...overrides,
          v3TodoArchivedListsProvider.overrideWithValue(
            AsyncData<List<V3ArchivedTodoList>>(data),
          ),
        ],
        clock: clock,
      );
    });
  }
}
