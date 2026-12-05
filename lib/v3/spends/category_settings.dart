import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/providers/active_home_provider.dart';
import 'spend_maths.dart';

/// A category Saba added on the Categories page (`V3.9g`, PROPOSED).
/// [swatch] is a palette entry: one of the eight v3 colours, or `null` for the
/// neutral `mid` token.
@immutable
class V3CustomCategory {
  final String name;
  final V3SpendCategory? swatch;

  const V3CustomCategory({required this.name, this.swatch});

  Map<String, Object?> toJson() => {'name': name, 'swatch': swatch?.id};

  static V3CustomCategory? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = (raw['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) return null;
    final id = raw['swatch'] as String?;
    V3SpendCategory? swatch;
    for (final c in V3SpendCategory.values) {
      if (c.id == id) swatch = c;
    }
    return V3CustomCategory(name: name, swatch: swatch);
  }

  @override
  bool operator ==(Object other) =>
      other is V3CustomCategory && other.name == name && other.swatch == swatch;

  @override
  int get hashCode => Object.hash(name, swatch);
}

/// Saba's category choices (`V3.9g`): custom categories, hidden ones and the
/// order of those after the eight. Keys are [v3CategoryKey]s.
@immutable
class V3CategorySettings {
  final List<V3CustomCategory> custom;
  final Set<String> hidden;
  final List<String> order;

  const V3CategorySettings({
    this.custom = const <V3CustomCategory>[],
    this.hidden = const <String>{},
    this.order = const <String>[],
  });

  V3CategorySettings copyWith({
    List<V3CustomCategory>? custom,
    Set<String>? hidden,
    List<String>? order,
  }) => V3CategorySettings(
    custom: custom ?? this.custom,
    hidden: hidden ?? this.hidden,
    order: order ?? this.order,
  );

  /// These choices with [label] renamed to [to] (`V3.10g`): its colour,
  /// hidden flag and place in the order carry over.
  V3CategorySettings renamed(String label, String to) {
    final from = v3CategoryKey(label);
    final next = v3CategoryKey(to);
    return V3CategorySettings(
      custom: [
        for (final c in custom)
          v3CategoryKey(c.name) == from
              ? V3CustomCategory(name: to, swatch: c.swatch)
              : c,
      ],
      hidden: {for (final h in hidden) h == from ? next : h},
      order: [for (final o in order) o == from ? next : o],
    );
  }

  /// These choices with [label] gone (`V3.10g`, remove).
  V3CategorySettings without(String label) {
    final key = v3CategoryKey(label);
    return V3CategorySettings(
      custom: [
        for (final c in custom)
          if (v3CategoryKey(c.name) != key) c,
      ],
      hidden: {...hidden}..remove(key),
      order: [
        for (final o in order)
          if (o != key) o,
      ],
    );
  }

  String encode() => jsonEncode({
    'custom': [for (final c in custom) c.toJson()],
    'hidden': hidden.toList(),
    'order': order,
  });

  static V3CategorySettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return const V3CategorySettings();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return V3CategorySettings(
        custom: (map['custom'] as List? ?? const [])
            .map(V3CustomCategory.fromJson)
            .whereType<V3CustomCategory>()
            .toList(),
        hidden: {...(map['hidden'] as List? ?? const []).cast<String>()},
        order: (map['order'] as List? ?? const []).cast<String>(),
      );
    } catch (_) {
      return const V3CategorySettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is V3CategorySettings &&
      listEquals(other.custom, custom) &&
      setEquals(other.hidden, hidden) &&
      listEquals(other.order, order);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(custom),
    Object.hashAll(hidden),
    Object.hashAll(order),
  );
}

/// Keeps [V3CategorySettings] on this phone, per home, in SharedPreferences.
///
/// There is no relay record type for categories, so these choices do not
/// reach the partner's phone (`V3.9g`: no migration added).
class V3CategorySettingsNotifier extends Notifier<V3CategorySettings> {
  static const String _kPrefPrefix = 'v3_category_settings_';
  static final Map<String, V3CategorySettings> _memoryCache = {};

  static void resetTestState() {
    _memoryCache.clear();
    setV3CustomCategorySwatches(const {});
  }

  String get _homeId => ref.read(activeHomeIdProvider) ?? 'default';

  @override
  V3CategorySettings build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _memoryCache[homeId];
    if (cached == null) _hydrate(homeId);
    final value = cached ?? const V3CategorySettings();
    _applySwatches(value);
    return value;
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = V3CategorySettings.decode(
        prefs.getString('$_kPrefPrefix$homeId'),
      );
      if (_memoryCache.containsKey(homeId)) return;
      _memoryCache[homeId] = stored;
      if (ref.mounted && state != stored) _set(stored, persist: false);
    } catch (_) {
      // Ignore in headless tests without SharedPreferences mock.
    }
  }

  static void _applySwatches(V3CategorySettings s) {
    setV3CustomCategorySwatches({
      for (final c in s.custom) v3CategoryKey(c.name): c.swatch,
    });
  }

  Future<void> _set(V3CategorySettings next, {bool persist = true}) async {
    final homeId = _homeId;
    _memoryCache[homeId] = next;
    _applySwatches(next);
    state = next;
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_kPrefPrefix$homeId', next.encode());
    } catch (_) {
      // Ignore in headless tests without SharedPreferences mock.
    }
  }

  /// Adds a custom category. Returns `false` when [name] is blank or a
  /// category with that name already exists in [existing] labels.
  Future<bool> addCustom(
    String name,
    V3SpendCategory? swatch, {
    Iterable<String> existing = const <String>[],
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    final key = v3CategoryKey(clean);
    final taken = {
      for (final l in existing) v3CategoryKey(l),
      for (final c in state.custom) v3CategoryKey(c.name),
    };
    if (taken.contains(key)) return false;
    await _set(
      state.copyWith(
        custom: [
          ...state.custom,
          V3CustomCategory(name: clean, swatch: swatch),
        ],
      ),
    );
    return true;
  }

  /// Puts back a whole set of choices (`V3.10g`: remove, rename, Undo).
  Future<void> replace(V3CategorySettings next) => _set(next);

  Future<void> setHidden(String label, bool hidden) {
    final key = v3CategoryKey(label);
    final next = {...state.hidden};
    hidden ? next.add(key) : next.remove(key);
    return _set(state.copyWith(hidden: next));
  }

  /// Saves the order of the categories after the eight, as labels.
  Future<void> setOrder(List<String> labels) =>
      _set(state.copyWith(order: [for (final l in labels) v3CategoryKey(l)]));
}

final v3CategorySettingsProvider =
    NotifierProvider<V3CategorySettingsNotifier, V3CategorySettings>(
      V3CategorySettingsNotifier.new,
    );
