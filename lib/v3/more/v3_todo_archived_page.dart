import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/lists/list_controller.dart';
import '../../sync/db/app_database.dart';
import '../documents/v3_documents_common.dart' show V3DocumentsTopBar;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'todo_providers.dart';

/// "3 to-dos", "1 to-do", "No to-dos".
String todoArchivedCountLine(int n) => switch (n) {
  0 => 'No to-dos',
  1 => '1 to-do',
  _ => '$n to-dos',
};

/// Archived to-do lists with Restore (`V3.9f`, PROPOSED d26). Opens from
/// "Archived" at the foot of the list menu.
// NO-FRAME: Archived lists page (To-do › list menu › Archived); built from
// the settings pages (top bar, page title, V3Row) with a Restore button.
class V3TodoArchivedPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/todo/archived';
  static const ValueKey<String> pageKey = ValueKey('v3_todo_archived_page');
  static const ValueKey<String> emptyKey = ValueKey('v3_todo_archived_empty');
  static ValueKey<String> restoreKey(String listId) =>
      ValueKey('v3_todo_restore_$listId');

  const V3TodoArchivedPage({super.key});

  static Future<void> push(BuildContext context) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => const V3TodoArchivedPage(),
        ),
      );

  @override
  ConsumerState<V3TodoArchivedPage> createState() => _V3TodoArchivedPageState();
}

class _V3TodoArchivedPageState extends ConsumerState<V3TodoArchivedPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();

  Future<void> _restore(BuildContext context, LocalList list) async {
    final lists = ref.read(listControllerProvider);
    final host = V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;
    await lists.setListArchived(listId: list.id, archived: false);
    host?.show(
      CoveToastEntry(
        message: '${list.name} restored',
        undoLabel: 'Undo',
        onUndo: () => unawaited(
          lists.setListArchived(listId: list.id, archived: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final archived = ref.watch(v3TodoArchivedListsProvider).value ?? const [];
    final page = V3Scaffold(
      key: V3TodoArchivedPage.pageKey,
      hasBottomNav: false,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      headerGap: V3Space.lg,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const V3DocumentsTopBar(),
          const SizedBox(height: V3Space.gridGap),
          Semantics(
            header: true,
            child: Text(
              'Archived',
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
        ],
      ),
      body: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (archived.isEmpty)
              Text(
                'No archived lists.',
                key: V3TodoArchivedPage.emptyKey,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            for (var i = 0; i < archived.length; i++)
              V3Row(
                title: archived[i].$1.name,
                subLine: todoArchivedCountLine(archived[i].$2),
                showSeparator: i < archived.length - 1,
                trailing: V3Button.secondary(
                  key: V3TodoArchivedPage.restoreKey(archived[i].$1.id),
                  label: 'Restore',
                  size: V3ButtonSize.compact,
                  semanticLabel: 'Restore ${archived[i].$1.name}',
                  onPressed: () => _restore(context, archived[i].$1),
                ),
              ),
          ],
        ),
      ),
    );
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: false, child: page);
  }
}
