import 'package:flutter/foundation.dart' show immutable, kIsWeb, kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_providers.dart';
import '../documents/paper_lock.dart';
import '../home/home_headline.dart';

/// Read models for the More front page (`V3.8b`, Figma `486:32987`).
///
/// Every count comes from the records on this phone, so the page reads the
/// same with or without a connection.

/// Cards that open a page which has not shipped yet show only in debug and
/// profile builds (`V3.8b` item 2). Tests override it.
final v3MoreShowUnshippedProvider = Provider<bool>((ref) => !kReleaseMode);

/// Open to-dos across the home's lists that are not archived.
final v3MoreOpenTodosProvider = Provider<AsyncValue<int>>((ref) {
  return ref
      .watch(activeHomeAllListItemsProvider)
      .whenData((items) => items.where((i) => !i.isCompleted).length);
});

/// Whether any list that is not archived has a to-do (More's day one line).
final v3MoreHasTodosProvider = Provider<AsyncValue<bool>>((ref) {
  return ref
      .watch(activeHomeAllListItemsProvider)
      .whenData((items) => items.isNotEmpty);
});

String _dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Mood entries of the active home on this phone.
final v3MoreMoodEntriesProvider = StreamProvider<List<LocalMoodEntry>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return Stream.value(const <LocalMoodEntry>[]);
  return ref.watch(appDatabaseProvider).watchMoodEntries(homeId);
});

/// Whether the viewer has checked in today (their own entry only; a partner's
/// entry never counts, shared or not).
final v3MoreMoodCheckedInTodayProvider = Provider<AsyncValue<bool>>((ref) {
  final memberId =
      ref.watch(authProvider.select((a) => a.value?.id)) ?? 'local_user';
  final today = _dateKey(ref.watch(homeClockNowProvider));
  return ref
      .watch(v3MoreMoodEntriesProvider)
      .whenData(
        (entries) =>
            entries.any((e) => e.memberId == memberId && e.date == today),
      );
});

/// Live papers of the active home on this phone.
final v3MorePapersProvider = StreamProvider<List<LocalPaper>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return Stream.value(const <LocalPaper>[]);
  return ref.watch(appDatabaseProvider).watchPapers(homeId);
});

/// Papers count for the Documents card.
@immutable
class V3MorePaperCounts {
  final int papers;

  /// Papers that have run out or run out within [dueWindowDays].
  final int due;

  const V3MorePaperCounts({required this.papers, required this.due});

  /// Matches the first paper reminder (30 days before, Phase 8 decisions).
  static const int dueWindowDays = 30;

  @override
  bool operator ==(Object other) =>
      other is V3MorePaperCounts && other.papers == papers && other.due == due;

  @override
  int get hashCode => Object.hash(papers, due);
}

final v3MorePaperCountsProvider = Provider<AsyncValue<V3MorePaperCounts>>((
  ref,
) {
  final now = ref.watch(homeClockNowProvider);
  final cutoff = _dateKey(
    DateTime(now.year, now.month, now.day + V3MorePaperCounts.dueWindowDays),
  );
  return ref.watch(v3MorePapersProvider).whenData((papers) {
    final due = papers.where((p) {
      final ends = p.endsOn;
      return ends != null && ends.compareTo(cutoff) <= 0;
    }).length;
    return V3MorePaperCounts(papers: papers.length, due: due);
  });
});

/// Whether Documents can open on this device (Phase 8 decisions).
enum V3DocumentsAccess { available, noScreenLock, web }

/// From the phone's lock (`V3.8g`, `paperLockProvider`): the web build never
/// offers Documents, a phone without a screen lock cannot open it.
final v3DocumentsAccessProvider = Provider<V3DocumentsAccess>((ref) {
  if (kIsWeb) return V3DocumentsAccess.web;
  return switch (ref.watch(paperLockProvider)) {
    PaperLockState.web => V3DocumentsAccess.web,
    PaperLockState.noScreenLock => V3DocumentsAccess.noScreenLock,
    _ => V3DocumentsAccess.available,
  };
});

/// Active cards and bank accounts, for the Accounts and cards card.
final v3MoreAccountCountsProvider = Provider<({int cards, int banks})>((ref) {
  final overview = ref.watch(v3AccountsOverviewProvider);
  return (
    cards: overview.activeCardEntries.length,
    banks: overview.activeBankEntries.length,
  );
});

String v3MoreStatementKey(String accountId, String statementOn) =>
    '$accountId|$statementOn';

/// Statements whose More nudge was put off with "Later", on this phone, per
/// home and person. A statement put off stays off; the next one shows again.
class V3MoreStatementLaterNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_more_statement_later_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  static void resetTestState() => _memoryCache.clear();

  String _scope() {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final userId = ref.read(authProvider).value?.id ?? 'local_user';
    return '$homeId|$userId';
  }

  @override
  Set<String> build() {
    ref.watch(activeHomeIdProvider);
    ref.watch(authProvider.select((a) => a.value?.id));
    final cached = _memoryCache[_scope()];
    _hydrate();
    return cached != null ? Set<String>.unmodifiable(cached) : const {};
  }

  Future<void> _hydrate() async {
    final scope = _scope();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('$_kPrefPrefix$scope');
      if (stored == null || !ref.mounted) return;
      final merged = <String>{...?_memoryCache[scope], ...stored};
      _memoryCache[scope] = merged;
      if (!state.containsAll(merged)) state = Set.unmodifiable(merged);
    } catch (_) {}
  }

  Future<void> later(String key) async {
    final scope = _scope();
    final next = <String>{...state, key};
    _memoryCache[scope] = next;
    state = Set.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_kPrefPrefix$scope', next.toList()..sort());
    } catch (_) {}
  }

  /// Undo of [later] from the toast (`V3.8l` item 7): the card shows again.
  Future<void> undoLater(String key) async {
    final scope = _scope();
    final next = <String>{...state}..remove(key);
    _memoryCache[scope] = next;
    state = Set.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_kPrefPrefix$scope', next.toList()..sort());
    } catch (_) {}
  }
}

final v3MoreStatementLaterProvider =
    NotifierProvider<V3MoreStatementLaterNotifier, Set<String>>(
      V3MoreStatementLaterNotifier.new,
    );

/// The first active card whose statement is in, not yet checked and not put
/// off with "Later" (`V3.8b` item 1).
final v3MoreStatementNudgeProvider = Provider<V3CardCycleDetails?>((ref) {
  final overview = ref.watch(v3AccountsOverviewProvider);
  final later = ref.watch(v3MoreStatementLaterProvider);
  for (final entry in overview.cardsWithStatementIn) {
    final details = ref.watch(v3CardCycleProvider(entry.id));
    if (details == null || !details.isStatementIn) continue;
    final statementOn =
        details.statementInStatus.statementOnKey ??
        details.lastPassedCycle.cycle.statementOnKey;
    if (later.contains(v3MoreStatementKey(entry.id, statementOn))) continue;
    return details;
  }
  return null;
});
