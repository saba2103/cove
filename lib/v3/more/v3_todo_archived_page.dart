import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/lists/list_controller.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart' show HomeNowWidgetRef;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart';
import '../widgets/v3_widgets.dart';
import 'todo_data.dart';
import 'todo_providers.dart';

/// Archived lists (V3.19h; frames `692:46215` with rows and `692:46241`
/// empty, change 68; prototype `wave9.js` `dv_archived`, `wave10.js`
/// `SCREENS.dv_archived0`). Opens from "Archived lists" in the list menu.
///
/// - "Archived lists" with "2 lists" under it, the "Archived" section with
///   the count, one row per list: name, "12 done · archived 15 Nov 2025" and
///   Bring back; the line "Archived lists keep everything on them. Bring one
///   back any time."
/// - Empty: the day-one build, "None yet" under the title, and See your
///   lists.
class V3TodoArchivedPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/todo/archived';
  static const ValueKey<String> pageKey = ValueKey('v3_todo_archived_page');
  static const ValueKey<String> emptyKey = ValueKey('v3_todo_archived_empty');
  static const ValueKey<String> seeListsKey = ValueKey(
    'v3_todo_archived_see_lists',
  );
  static ValueKey<String> bringBackKey(String listId) =>
      ValueKey('v3_todo_bring_back_$listId');
  static ValueKey<String> rowKey(String listId) =>
      ValueKey('v3_todo_archived_row_$listId');

  static const String title = 'Archived lists';
  static const String footLine =
      'Archived lists keep everything on them. Bring one back any time.';
  static const String emptyHeadline = 'Nothing archived yet';
  static const String emptyLine =
      'Done with a list? Archive it from its menu. It waits here with '
      'everything on it, and comes back any time.';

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

  Future<void> _bringBack(BuildContext context, V3ArchivedTodoList a) async {
    final lists = ref.read(listControllerProvider);
    final host = V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;
    await lists.setListArchived(listId: a.list.id, archived: false);
    host?.show(
      CoveToastEntry(
        message: '${a.list.name} is back',
        undoLabel: 'Undo',
        onUndo: () =>
            unawaited(lists.setListArchived(listId: a.list.id, archived: true)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final archived = ref.watch(v3TodoArchivedListsProvider).value ?? const [];
    final today = ref.homeNow();
    final monoMeta = V3Text.monoSmall.copyWith(
      color: V3Colors.graphite,
      fontWeight: FontWeight.w400,
    );
    final page = V3Scaffold(
      key: V3TodoArchivedPage.pageKey,
      hasBottomNav: false,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      headerGap: V3Space.lg,
      header: V3PageHeader(
        title: V3TodoArchivedPage.title,
        subtitle: archived.isEmpty
            ? 'None yet'
            : todoArchivedCountTitle(archived.length),
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: Builder(
        builder: (context) {
          if (archived.isEmpty) {
            return V3EmptyPage(
              key: V3TodoArchivedPage.emptyKey,
              picture: V3Art.todo,
              headline: V3TodoArchivedPage.emptyHeadline,
              line: V3TodoArchivedPage.emptyLine,
              // The frame's example row (change 68), decoration only.
              ghost: const V3GhostRow(
                title: 'Diwali 2025',
                line: '12 done · archived 15 Nov 2025',
                trailing: 'Bring back',
              ),
              action: V3Button.secondary(
                key: V3TodoArchivedPage.seeListsKey,
                label: 'See your lists',
                expand: true,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              V3Section(label: 'Archived', readout: '${archived.length}'),
              for (var i = 0; i < archived.length; i++)
                V3Row(
                  key: V3TodoArchivedPage.rowKey(archived[i].list.id),
                  title: archived[i].list.name,
                  subLineWidget: V3InlineMonoText(
                    text: todoArchivedLine(
                      archived[i].done,
                      archived[i].archivedAt,
                      today,
                    ),
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                    monoStyle: monoMeta,
                  ),
                  showSeparator: true,
                  trailing: V3Button.quiet(
                    key: V3TodoArchivedPage.bringBackKey(archived[i].list.id),
                    label: 'Bring back',
                    size: V3ButtonSize.small,
                    semanticLabel: 'Bring back ${archived[i].list.name}',
                    onPressed: () => _bringBack(context, archived[i]),
                  ),
                ),
              const SizedBox(height: V3Space.gridGap),
              Text(
                V3TodoArchivedPage.footLine,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ],
          );
        },
      ),
    );
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: false, child: page);
  }
}
