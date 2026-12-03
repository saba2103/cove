import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/cove_sync_providers.dart';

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
    _timers[listId] = Timer(PendingDeleteService.defaultToastDuration, () async {
      _timers.remove(listId);
      try {
        await commit();
      } finally {
        if (ref.mounted) state = {...state}..remove(listId);
      }
    });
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

/// This phone's member id (the id `createdBy` and `owner` carry).
final v3TodoViewerIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider.select((a) => a.value?.id)) ?? 'local_user',
);
