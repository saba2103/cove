import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import 'todo_data.dart' show V3ArchivedTodoList;

/// Read models for the v3 To-do page (`V3.8c`).

/// Lists deleted on this phone but still inside their Undo window.
class V3TodoPendingListDeletes extends Notifier<Set<String>> {
  final Map<String, Timer> _timers = {};

  @override
  Set<String> build() {
    ref.onDispose(() {
      for (final t in _timers.values) {
        t.cancel();
      }
      _timers.clear();
    });
    return const <String>{};
  }

  /// Hides [listId] at once and runs [commit] when the Undo window closes.
  void schedule(String listId, Future<void> Function() commit) {
    _timers.remove(listId)?.cancel();
    state = {...state, listId};
    _timers[listId] = Timer(
      PendingDeleteService.defaultToastDuration,
      () async {
        _timers.remove(listId);
        try {
          await commit();
        } finally {
          if (ref.mounted) state = {...state}..remove(listId);
        }
      },
    );
  }

  void undo(String listId) {
    _timers.remove(listId)?.cancel();
    state = {...state}..remove(listId);
  }
}

final v3TodoPendingListDeletesProvider =
    NotifierProvider<V3TodoPendingListDeletes, Set<String>>(
      V3TodoPendingListDeletes.new,
    );

/// The home's lists that are shown (not archived, not being deleted).
final v3TodoListsProvider = Provider<AsyncValue<List<LocalList>>>((ref) {
  final pending = ref.watch(v3TodoPendingListDeletesProvider);
  return ref
      .watch(activeHomeListsProvider)
      .whenData(
        (lists) => [
          for (final l in lists)
            if (!pending.contains(l.id)) l,
        ],
      );
});

/// Archived lists with their done counts and archive dates (`V3.19h`).
final v3TodoArchivedListsProvider = StreamProvider<List<V3ArchivedTodoList>>((
  ref,
) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return Stream.value(const []);
  final db = ref.watch(appDatabaseProvider);
  final dates = ref.watch(_v3TodoArchivedAtProvider).value ?? const {};
  return db
      .watchArchivedListsDone(homeId)
      .map(
        (rows) => [
          for (final (l, done) in rows)
            V3ArchivedTodoList(list: l, done: done, archivedAt: dates[l.id]),
        ],
      );
});

final _v3TodoArchivedAtProvider = StreamProvider<Map<String, DateTime>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return Stream.value(const {});
  return ref.watch(appDatabaseProvider).watchListArchivedAt(homeId);
});

/// This phone's member id (the id `createdBy` and `owner` carry).
final v3TodoViewerIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider.select((a) => a.value?.id)) ?? 'local_user',
);

/// The list the Add a to-do sheet chose last, kept on this phone (`V3.8d`).
/// Never synced; the sheet falls back to the first list when it is gone.
class V3TodoLastListNotifier extends Notifier<String?> {
  static const String prefsKey = 'v3_todo_last_list';

  @override
  String? build() {
    _hydrate();
    return null;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && ref.mounted) state = raw;
    } catch (_) {}
  }

  Future<void> set(String listId) async {
    state = listId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, listId);
    } catch (_) {}
  }
}

final v3TodoLastListProvider =
    NotifierProvider<V3TodoLastListNotifier, String?>(
      V3TodoLastListNotifier.new,
    );
