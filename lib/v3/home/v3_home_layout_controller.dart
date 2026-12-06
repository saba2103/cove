import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';

/// Single entry in `LocalHomeLayouts.layoutJson` (`{kind, size, options}`).
@immutable
class HomeLayoutItem {
  final HomeWidgetKind kind;
  final HomeWidgetSize size;
  final Map<String, Object?> options;

  HomeLayoutItem({
    required this.kind,
    required this.size,
    Map<String, Object?> options = const <String, Object?>{},
  }) : options = Map<String, Object?>.unmodifiable(options);

  HomeLayoutItem copyWith({
    HomeWidgetKind? kind,
    HomeWidgetSize? size,
    Map<String, Object?>? options,
  }) {
    return HomeLayoutItem(
      kind: kind ?? this.kind,
      size: size ?? this.size,
      options: options ?? this.options,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'kind': kind.name,
        'size': size.name,
        'options': options,
      };

  static HomeLayoutItem? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final kindName = raw['kind']?.toString();
    if (kindName == null || kindName.isEmpty) return null;

    HomeWidgetKind? parsedKind;
    for (final candidate in HomeWidgetKind.values) {
      if (candidate.name == kindName) {
        parsedKind = candidate;
        break;
      }
    }
    if (parsedKind == null) return null;

    final sizeName = raw['size']?.toString();
    final specSize = HomeWidgetRegistry.specFor(parsedKind).size;
    final parsedSize = switch (sizeName) {
      'half' => HomeWidgetSize.half,
      'wide' => HomeWidgetSize.wide,
      _ => specSize,
    };

    final rawOptions = raw['options'];
    final parsedOptions = <String, Object?>{};
    if (rawOptions is Map) {
      rawOptions.forEach((key, value) {
        if (key != null) {
          parsedOptions[key.toString()] = value;
        }
      });
    }

    return HomeLayoutItem(
      kind: parsedKind,
      size: parsedSize,
      options: parsedOptions,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeLayoutItem &&
          kind == other.kind &&
          size == other.size &&
          mapEquals(options, other.options);

  @override
  int get hashCode => Object.hash(kind, size, Object.hashAll(options.entries));
}

/// Option set on a Money left item added from `Add a widget` (`V3.12p`).
const String kMoneyLeftAddedOption = 'added';

/// Before `V3.12p` Money left sat in [HomeWidgetRegistry.defaultOrder] while
/// it could never show, so saved layouts may hold it without the person ever
/// adding it. Such an item (no [kMoneyLeftAddedOption]) is dropped on read, so
/// Money left is on Home only once added, like the four kinds from `V3.12i`.
/// The layout JSON is unchanged (no schema change).
bool isLegacyMoneyLeftItem(HomeLayoutItem item) =>
    item.kind == HomeWidgetKind.moneyLeft &&
    item.options[kMoneyLeftAddedOption] != true;

/// Immutable per-person Home layout state resolved from `LocalHomeLayouts`.
///
/// - When no database row exists yet for `(homeId, memberId)`, [items] starts
///   with [HomeWidgetRegistry.defaultOrder] (`Spent, Bills, Next plan, Habit,
///   To-do, Loan-free`, then remaining kinds).
/// - Kinds reporting `isAvailable(data) == false` stay in [items] unless the
///   person explicitly removes them, so they are skipped while empty and appear
///   automatically once their data exists (`V3.1e` Step 2).
/// - Per-widget options (such as the chosen `habitId` on `Habit`) are stored on
///   [preservedOptions] as well as on active [items] so removing and re-adding
///   a widget never loses the person's preference.
@immutable
class HomeLayoutState {
  final List<HomeLayoutItem> items;
  final Map<HomeWidgetKind, Map<String, Object?>> preservedOptions;
  final bool hasPersistedRow;

  HomeLayoutState({
    required List<HomeLayoutItem> items,
    Map<HomeWidgetKind, Map<String, Object?>> preservedOptions =
        const <HomeWidgetKind, Map<String, Object?>>{},
    this.hasPersistedRow = false,
  })  : items = List<HomeLayoutItem>.unmodifiable(items),
        preservedOptions = Map<HomeWidgetKind, Map<String, Object?>>.unmodifiable(
          preservedOptions.map(
            (k, v) => MapEntry(k, Map<String, Object?>.unmodifiable(v)),
          ),
        );

  /// Default layout when no `LocalHomeLayouts` row exists.
  factory HomeLayoutState.defaults() {
    return HomeLayoutState(
      items: defaultItems(),
      hasPersistedRow: false,
    );
  }

  static List<HomeLayoutItem> defaultItems() {
    return HomeWidgetRegistry.defaultOrder
        .map(
          (kind) => HomeLayoutItem(
            kind: kind,
            size: HomeWidgetRegistry.specFor(kind).size,
          ),
        )
        .toList(growable: false);
  }

  /// Decodes a `LocalHomeLayouts.layoutJson` string (`[{kind, size, options}]`).
  factory HomeLayoutState.fromLayoutJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return HomeLayoutState.defaults();

      final seen = <HomeWidgetKind>{};
      final parsed = <HomeLayoutItem>[];
      final optionsByKind = <HomeWidgetKind, Map<String, Object?>>{};

      for (final element in decoded) {
        // A kind this build does not know (a newer build's layout, restored
        // from a backup) is skipped; the other widgets keep their order. It
        // is dropped from the row the next time this build saves the layout.
        final item = HomeLayoutItem.tryFromJson(element);
        if (item == null || isLegacyMoneyLeftItem(item)) continue;
        if (!seen.add(item.kind)) continue;
        parsed.add(item);
        if (item.options.isNotEmpty) {
          optionsByKind[item.kind] = item.options;
        }
      }

      return HomeLayoutState(
        items: parsed,
        preservedOptions: optionsByKind,
        hasPersistedRow: true,
      );
    } catch (_) {
      return HomeLayoutState.defaults();
    }
  }

  String toLayoutJson() =>
      jsonEncode(items.map((item) => item.toJson()).toList(growable: false));

  List<HomeWidgetKind> get orderedKinds =>
      items.map((item) => item.kind).toList(growable: false);

  /// Ordered widgets currently visible on Home (`isAvailable(data) == true`).
  List<HomeWidgetKind> visibleKindsFor(V3HomeData data) {
    return HomeWidgetRegistry.resolveAvailableKinds(data, order: orderedKinds);
  }

  /// Available widgets currently NOT on the person's Home (`Add a widget` sheet),
  /// minus [HomeWidgetRegistry.notInAddAWidget].
  List<HomeWidgetKind> addableKindsFor(V3HomeData data) {
    final placed = orderedKinds.toSet();
    return HomeWidgetRegistry.addAWidgetOrder
        .where(
          (kind) =>
              !placed.contains(kind) &&
              !HomeWidgetRegistry.notInAddAWidget.contains(kind) &&
              HomeWidgetRegistry.specFor(kind).isOffered(data),
        )
        .toList(growable: false);
  }

  Map<String, Object?> optionsFor(HomeWidgetKind kind) {
    for (final item in items) {
      if (item.kind == kind) return item.options;
    }
    return preservedOptions[kind] ?? const <String, Object?>{};
  }

  String? get selectedHabitId {
    final raw = optionsFor(HomeWidgetKind.habit)['habitId'];
    if (raw is String && raw.isNotEmpty) return raw;
    return null;
  }

  HomeLayoutState copyWith({
    List<HomeLayoutItem>? items,
    Map<HomeWidgetKind, Map<String, Object?>>? preservedOptions,
    bool? hasPersistedRow,
  }) {
    return HomeLayoutState(
      items: items ?? this.items,
      preservedOptions: preservedOptions ?? this.preservedOptions,
      hasPersistedRow: hasPersistedRow ?? this.hasPersistedRow,
    );
  }
}

/// Pure helper that reorders [fromVisibleIndex] to [toVisibleIndex] among the
/// currently available widgets while keeping any unavailable entries anchored
/// in their slots so they still appear once data exists (`V3.1e` Step 2).
List<HomeLayoutItem> reorderVisibleLayoutItems({
  required List<HomeLayoutItem> currentItems,
  required Set<HomeWidgetKind> availableKinds,
  required int fromVisibleIndex,
  required int toVisibleIndex,
}) {
  final visibleItems = currentItems
      .where((item) => availableKinds.contains(item.kind))
      .toList();
  if (fromVisibleIndex < 0 ||
      fromVisibleIndex >= visibleItems.length ||
      toVisibleIndex < 0 ||
      toVisibleIndex >= visibleItems.length ||
      fromVisibleIndex == toVisibleIndex) {
    return currentItems;
  }

  final moved = visibleItems.removeAt(fromVisibleIndex);
  visibleItems.insert(toVisibleIndex, moved);

  var visibleCursor = 0;
  return currentItems.map((existing) {
    if (!availableKinds.contains(existing.kind)) {
      return existing;
    }
    return visibleItems[visibleCursor++];
  }).toList(growable: false);
}

/// Riverpod controller managing per-person, per-home `LocalHomeLayouts` rows.
///
/// Strictly **LOCAL ONLY**: never writes to `LocalOutboxEvents` or calls
/// `coveEmitActionProvider`. Included in backups and restores through
/// `BackupSnapshotService`.
class V3HomeLayoutNotifier extends Notifier<HomeLayoutState> {
  static const String defaultLocalMemberId = 'local_member';

  static final Map<String, HomeLayoutState> _cache =
      <String, HomeLayoutState>{};

  static void resetTestState() {
    _cache.clear();
  }

  StreamSubscription<LocalHomeLayout?>? _dbSub;

  static String _scopeKey(String homeId, String memberId) =>
      '$homeId::$memberId';

  static String deterministicRowId(String homeId, String memberId) =>
      'home_layout_${homeId}_$memberId';

  (String homeId, String memberId) _resolveScope({required bool watch}) {
    final rawHomeId =
        watch ? ref.watch(activeHomeIdProvider) : ref.read(activeHomeIdProvider);
    final rawUserId = watch
        ? ref.watch(authProvider).value?.id
        : ref.read(authProvider).value?.id;
    final homeId = (rawHomeId != null && rawHomeId.trim().isNotEmpty)
        ? rawHomeId.trim()
        : 'default_home';
    final memberId = (rawUserId != null && rawUserId.trim().isNotEmpty)
        ? rawUserId.trim()
        : defaultLocalMemberId;
    return (homeId, memberId);
  }

  @override
  HomeLayoutState build() {
    final (homeId, memberId) = _resolveScope(watch: true);
    final key = _scopeKey(homeId, memberId);
    final db = ref.watch(appDatabaseProvider);

    _dbSub?.cancel();
    _dbSub = null;
    ref.onDispose(() {
      _dbSub?.cancel();
      _dbSub = null;
    });

    try {
      final stream = db.watchHomeLayout(homeId, memberId);
      _dbSub = stream.listen((row) {
        final next = row == null
            ? HomeLayoutState.defaults()
            : HomeLayoutState.fromLayoutJson(row.layoutJson);
        _cache[key] = next;
        state = next;
      });
    } on UnimplementedError {
      // Test stubs implementing `Fake implements AppDatabase` fall back to
      // the in-memory `_cache` without throwing.
    }

    return _cache[key] ?? HomeLayoutState.defaults();
  }

  Future<void> _persistState(
    String homeId,
    String memberId,
    HomeLayoutState nextState,
  ) async {
    final key = _scopeKey(homeId, memberId);
    _cache[key] = nextState;
    state = nextState;

    final db = ref.read(appDatabaseProvider);
    try {
      await db.upsertHomeLayout(
        id: deterministicRowId(homeId, memberId),
        homeId: homeId,
        memberId: memberId,
        layoutJson: nextState.toLayoutJson(),
        updatedAt: clock.now().toUtc(),
      );
    } on UnimplementedError {
      // Stubbed AppDatabase in widget tests keeps state in `_cache`.
    }
  }

  /// Removes [kind] from the person's Home and returns the prior snapshot for Undo.
  Future<HomeLayoutState> removeWidget(HomeWidgetKind kind) async {
    final (homeId, memberId) = _resolveScope(watch: false);
    final previous = state;
    final removedItem = previous.items
        .where((item) => item.kind == kind)
        .firstOrNull;
    final nextPreserved =
        Map<HomeWidgetKind, Map<String, Object?>>.from(previous.preservedOptions);
    if (removedItem != null && removedItem.options.isNotEmpty) {
      nextPreserved[kind] = removedItem.options;
    }

    final nextItems = previous.items
        .where((item) => item.kind != kind)
        .toList(growable: false);
    final nextState = HomeLayoutState(
      items: nextItems,
      preservedOptions: nextPreserved,
      hasPersistedRow: true,
    );
    await _persistState(homeId, memberId, nextState);
    return previous;
  }

  /// Appends [kind] at the end of the person's Home and returns the prior snapshot for Undo.
  Future<HomeLayoutState> addWidgetAtEnd(HomeWidgetKind kind) async {
    final (homeId, memberId) = _resolveScope(watch: false);
    final previous = state;
    if (previous.items.any((item) => item.kind == kind)) {
      return previous;
    }

    final restoredOptions = <String, Object?>{
      ...?previous.preservedOptions[kind],
      if (kind == HomeWidgetKind.moneyLeft) kMoneyLeftAddedOption: true,
    };
    final appended = HomeLayoutItem(
      kind: kind,
      size: HomeWidgetRegistry.specFor(kind).size,
      options: restoredOptions,
    );
    final nextState = HomeLayoutState(
      items: <HomeLayoutItem>[...previous.items, appended],
      preservedOptions: previous.preservedOptions,
      hasPersistedRow: true,
    );
    await _persistState(homeId, memberId, nextState);
    return previous;
  }

  /// Restores a prior [HomeLayoutState] snapshot (used by toast `Undo`).
  Future<void> restoreSnapshot(HomeLayoutState snapshot) async {
    final (homeId, memberId) = _resolveScope(watch: false);
    await _persistState(
      homeId,
      memberId,
      snapshot.copyWith(hasPersistedRow: true),
    );
  }

  /// Reorders visible widgets from [fromVisibleIndex] to [toVisibleIndex].
  Future<void> reorderVisible({
    required V3HomeData data,
    required int fromVisibleIndex,
    required int toVisibleIndex,
  }) async {
    final (homeId, memberId) = _resolveScope(watch: false);
    final availableSet = HomeWidgetKind.values
        .where((k) => HomeWidgetRegistry.specFor(k).isAvailable(data))
        .toSet();
    final reordered = reorderVisibleLayoutItems(
      currentItems: state.items,
      availableKinds: availableSet,
      fromVisibleIndex: fromVisibleIndex,
      toVisibleIndex: toVisibleIndex,
    );
    if (identical(reordered, state.items)) return;

    await _persistState(
      homeId,
      memberId,
      HomeLayoutState(
        items: reordered,
        preservedOptions: state.preservedOptions,
        hasPersistedRow: true,
      ),
    );
  }

  /// Moves [kind] one position earlier among visible widgets (`WCAG 2.5.7`).
  Future<void> moveWidgetEarlier(HomeWidgetKind kind, V3HomeData data) async {
    final visible = state.visibleKindsFor(data);
    final index = visible.indexOf(kind);
    if (index <= 0) return;
    await reorderVisible(
      data: data,
      fromVisibleIndex: index,
      toVisibleIndex: index - 1,
    );
  }

  /// Moves [kind] one position later among visible widgets (`WCAG 2.5.7`).
  Future<void> moveWidgetLater(HomeWidgetKind kind, V3HomeData data) async {
    final visible = state.visibleKindsFor(data);
    final index = visible.indexOf(kind);
    if (index < 0 || index >= visible.length - 1) return;
    await reorderVisible(
      data: data,
      fromVisibleIndex: index,
      toVisibleIndex: index + 1,
    );
  }

  /// Updates a per-widget option (such as `habitId` on `HomeWidgetKind.habit`).
  Future<void> setWidgetOption(
    HomeWidgetKind kind,
    String optionKey,
    Object? value,
  ) async {
    final (homeId, memberId) = _resolveScope(watch: false);
    final nextPreserved =
        Map<HomeWidgetKind, Map<String, Object?>>.from(state.preservedOptions);
    final currentOpts = Map<String, Object?>.from(state.optionsFor(kind));
    if (value == null) {
      currentOpts.remove(optionKey);
    } else {
      currentOpts[optionKey] = value;
    }
    nextPreserved[kind] = currentOpts;

    final nextItems = state.items.map((item) {
      if (item.kind != kind) return item;
      return item.copyWith(options: currentOpts);
    }).toList(growable: false);

    await _persistState(
      homeId,
      memberId,
      HomeLayoutState(
        items: nextItems,
        preservedOptions: nextPreserved,
        hasPersistedRow: true,
      ),
    );
  }
}

final v3HomeLayoutProvider =
    NotifierProvider<V3HomeLayoutNotifier, HomeLayoutState>(
  V3HomeLayoutNotifier.new,
);

/// UI edit-mode toggle for Home (`false` = normal Home, `true` = Edit Home).
class V3HomeEditingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void enter() => state = true;

  void exit() => state = false;

  void setEditing(bool value) => state = value;
}

final v3HomeEditingProvider = NotifierProvider<V3HomeEditingNotifier, bool>(
  V3HomeEditingNotifier.new,
);
