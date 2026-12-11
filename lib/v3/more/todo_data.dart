import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../sync/db/app_database.dart';
import '../pickers/picker_maths.dart' show pickerDayMonth;
import '../time/habits/habits_data.dart' show formatDayMonth;
import '../time/time_format.dart' show formatDuration;
import '../widgets/v3_avatar_stack.dart' show V3AvatarPerson;

/// Read model and maths for the v3 To-do page (`V3.8c`, frames `486:33064`,
/// `486:33108`, `486:36075`). Pure: no providers, no writes.

/// The "Takes" choices in the item sheet, in minutes (Phase 8 decisions).
const List<int> kTodoEstimateChoices = [5, 15, 30, 45, 60];

/// Most minutes an estimate may hold (the sync layer refuses more).
const int kTodoEstimateMaxMinutes = 24 * 60;

int _byOrderThenAge(
  int aOrder,
  DateTime aAt,
  String aId,
  int bOrder,
  DateTime bAt,
  String bId,
) {
  final o = aOrder.compareTo(bOrder);
  if (o != 0) return o;
  final t = aAt.compareTo(bAt);
  if (t != 0) return t;
  return aId.compareTo(bId);
}

/// Lists by `sortOrder`, then age.
List<LocalList> orderTodoLists(Iterable<LocalList> lists) =>
    lists.toList()..sort(
      (a, b) => _byOrderThenAge(
        a.sortOrder ?? 0,
        a.createdAt,
        a.id,
        b.sortOrder ?? 0,
        b.createdAt,
        b.id,
      ),
    );

/// Open items by `sortOrder`, then age.
List<LocalListItem> orderOpenTodos(Iterable<LocalListItem> items) =>
    items.toList()..sort(
      (a, b) => _byOrderThenAge(
        a.sortOrder ?? 0,
        a.createdAt,
        a.id,
        b.sortOrder ?? 0,
        b.createdAt,
        b.id,
      ),
    );

/// Done items, the last one ticked first.
List<LocalListItem> orderDoneTodos(Iterable<LocalListItem> items) =>
    items.toList()..sort((a, b) {
      final at = a.completedAt, bt = b.completedAt;
      if (at != null && bt != null && at != bt) return bt.compareTo(at);
      if (at == null && bt != null) return 1;
      if (at != null && bt == null) return -1;
      return _byOrderThenAge(
        a.sortOrder ?? 0,
        a.createdAt,
        a.id,
        b.sortOrder ?? 0,
        b.createdAt,
        b.id,
      );
    });

/// One list as the page shows it.
@immutable
class V3TodoListView {
  final LocalList list;
  final List<LocalListItem> open;
  final List<LocalListItem> done;

  const V3TodoListView({
    required this.list,
    required this.open,
    required this.done,
  });

  int get openCount => open.length;
  int get total => open.length + done.length;
}

/// Groups [items] under [lists] (ordered), dropping items of lists not shown.
List<V3TodoListView> buildTodoListViews(
  Iterable<LocalList> lists,
  Iterable<LocalListItem> items,
) {
  final byList = <String, List<LocalListItem>>{};
  for (final i in items) {
    (byList[i.listId] ??= <LocalListItem>[]).add(i);
  }
  return [
    for (final l in orderTodoLists(lists))
      V3TodoListView(
        list: l,
        open: orderOpenTodos(
          (byList[l.id] ?? const []).where((i) => !i.isCompleted),
        ),
        done: orderDoneTodos(
          (byList[l.id] ?? const []).where((i) => i.isCompleted),
        ),
      ),
  ];
}

/// Whether [item] shows in a person's view of To-do (`V3.15f`, change 36):
/// the to-dos that person added or was given, the shared ones (`both`,
/// `either`) and the ones nobody owns. [personId] is that person's member
/// id; [isViewer] is `true` when the person holds the phone (so the old
/// `me` / `local_user` / `partner` owner words resolve).
bool todoInView(
  LocalListItem item, {
  required String personId,
  required bool isViewer,
}) {
  if (item.createdBy == personId) return true;
  final o = item.owner?.trim();
  if (o == null || o.isEmpty || o == 'both' || o == 'either') return true;
  if (o == personId) return true;
  return isViewer ? (o == 'me' || o == 'local_user') : o == 'partner';
}

/// The line under "To-do": "2 open · added by both of you".
///
/// Counts open to-dos in every shown list. "added by" names who added them:
/// you, the partner, or both of you; it is left out when the home has no
/// partner. "All done" when nothing is open (the More card's word). In a
/// person's view (`V3.15f`) [viewerWord] is the viewer's name, so the line
/// reads "added by Saba" as in the prototype.
String todoCountLine({
  required Iterable<LocalListItem> openItems,
  required String viewerId,
  String? partnerName,
  String viewerWord = 'you',
}) {
  final open = openItems.toList();
  if (open.isEmpty) return 'All done';
  final count = '${open.length} open';
  if (partnerName == null || partnerName.trim().isEmpty) return count;
  final byYou = open.any((i) => i.createdBy == viewerId);
  final byPartner = open.any((i) => i.createdBy != viewerId);
  final who = byYou && byPartner
      ? 'both of you'
      : (byYou ? viewerWord : partnerName.trim());
  return '$count · added by $who';
}

/// "2 of 4 done" once a list has a done item; null before.
String? todoProgressLine(int done, int total) =>
    done <= 0 || total <= 0 ? null : '$done of $total done';

/// "5 min", "1h", "1h 30 min" (the Time page's duration words).
String formatTodoEstimate(int minutes) => formatDuration(minutes);

/// The grey line under a to-do: its estimate, then its due date.
String? todoSubLine(LocalListItem item) {
  final parts = <String>[
    if (item.estimateMinutes != null && item.estimateMinutes! > 0)
      formatTodoEstimate(item.estimateMinutes!),
    if (item.dueDate != null) formatDayMonth(item.dueDate!.toLocal()),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Who a to-do belongs to, from its `owner` only: nobody when it has none.
/// `both` and `either` (v2 choices) show both people.
List<V3AvatarPerson> todoOwnerPeople({
  required String? owner,
  required String viewerId,
  required String? partnerId,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
}) {
  final o = owner?.trim();
  if (o == null || o.isEmpty) return const [];
  if (o == 'both' || o == 'either') {
    return [viewer, ?partner];
  }
  if (o == viewerId || o == 'me' || o == 'local_user') return [viewer];
  if (partner != null && (o == partnerId || o == 'partner')) return [partner];
  // An owner this phone cannot place (an old id): show the partner if there
  // is one, since the viewer's own id always matches.
  return partner != null ? [partner] : const [];
}

/// Moves the id at [oldIndex] to [newIndex], the index it has once moved
/// (`onReorderItem`).
List<String> moveTodoId(List<String> ids, int oldIndex, int newIndex) {
  final out = List<String>.of(ids);
  out.insert(newIndex.clamp(0, out.length - 1), out.removeAt(oldIndex));
  return out;
}

/// The `sortOrder` each item needs so [orderedIds] reads 0, 1, 2...; only the
/// ones that change.
Map<String, int> changedSortOrders(
  List<String> orderedIds,
  Map<String, int> current,
) => {
  for (var i = 0; i < orderedIds.length; i++)
    if (current[orderedIds[i]] != i) orderedIds[i]: i,
};

/// The `sortOrder` that puts a new row last.
int nextSortOrder(Iterable<int?> orders) {
  var max = -1;
  for (final o in orders) {
    if ((o ?? 0) > max) max = o ?? 0;
  }
  return max + 1;
}

/// Whether [shown] already reads in [wanted] order (the optimistic order can
/// then be dropped).
bool todoOrderMatches(List<String> shown, List<String> wanted) =>
    listEquals(shown, wanted);

/// One archived list as Archived lists shows it (`V3.19h`).
@immutable
class V3ArchivedTodoList {
  final LocalList list;
  final int done;

  /// When it was archived; null when the activity log no longer has it.
  final DateTime? archivedAt;

  const V3ArchivedTodoList({
    required this.list,
    required this.done,
    this.archivedAt,
  });
}

/// "12 done · archived 15 Nov 2025" (frame `692:46215`); the year is left
/// out in [today]'s year ("31 done · archived 2 Jun"), and the date part when
/// it is not known.
String todoArchivedLine(int done, DateTime? archivedAt, DateTime today) {
  final count = '$done done';
  if (archivedAt == null) return count;
  final d = archivedAt.toLocal();
  final day = pickerDayMonth(d);
  return '$count · archived ${d.year == today.year ? day : '$day ${d.year}'}';
}

/// "2 lists", "1 list" (the page's sub-title, frame `692:46215`).
String todoArchivedCountTitle(int n) => n == 1 ? '1 list' : '$n lists';
