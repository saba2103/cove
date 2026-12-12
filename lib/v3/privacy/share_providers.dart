import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../../sync/share_gate.dart';
import '../home/v3_home_data.dart';

// The privacy switches on this phone (`V3.20g`), the unshared marks that
// Together leaves out, and the partner's switch states for V3.20h.

class ShareSwitchesNotifier extends Notifier<ShareSwitches> {
  ShareSwitchesNotifier([this.initial]);

  /// Starting value for goldens and tests; the app loads from the phone.
  final ShareSwitches? initial;

  @override
  ShareSwitches build() {
    if (initial != null) return initial!;
    Future<void>.microtask(() async {
      final loaded = await ShareSwitches.load();
      if (loaded != state) state = loaded;
    });
    return const ShareSwitches();
  }

  /// Flips [kind] at once on this phone, then tells the other phone with
  /// one silent `share_setting_changed` (`{kind, on}` and nothing else).
  /// Offline, the event waits in the outbox and goes in order.
  Future<void> set(ShareKind kind, bool on) async {
    if (state.isOn(kind) == on) return;
    final next = state.withKind(kind, on);
    state = next;
    if (!on) ref.read(v3MayHaveUnsharedProvider.notifier).mark();
    await next.save();
    await ref.read(shareSettingWriterProvider)(kind, on);
  }
}

final shareSwitchesProvider =
    NotifierProvider<ShareSwitchesNotifier, ShareSwitches>(
      ShareSwitchesNotifier.new,
    );

/// Writes one `share_setting_changed`. Straight to the sync engine, so no
/// name is added to the payload.
typedef ShareSettingWriter = Future<void> Function(ShareKind kind, bool on);

final shareSettingWriterProvider = Provider<ShareSettingWriter>((ref) {
  return (kind, on) async {
    try {
      await ref
          .read(syncEngineProvider)
          .dispatchLocalEvent(
            eventType: ShareGate.settingChangedEvent,
            payload: <String, dynamic>{'kind': kind.wire, 'on': on},
          );
    } catch (_) {
      // No home key yet (no partner): the switch still works on this phone.
    }
  };
});

/// True once a switch was ever off on this phone (or a restore brought
/// unshared entries). Until then nothing is unshared and the marks are not
/// read at all.
class V3MayHaveUnsharedNotifier extends Notifier<bool> {
  @override
  bool build() {
    Future<void>.microtask(() async {
      if (await ShareSwitches.mayHaveUnshared()) state = true;
    });
    return false;
  }

  void mark() => state = true;
}

final v3MayHaveUnsharedProvider =
    NotifierProvider<V3MayHaveUnsharedNotifier, bool>(
      V3MayHaveUnsharedNotifier.new,
    );

/// Ids of this home's entries that never left this phone. Empty in every
/// home where no switch was ever off, so Together is unchanged.
final v3UnsharedEntryIdsProvider = StreamProvider<Set<String>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return Stream.value(const {});
  if (!ref.watch(v3MayHaveUnsharedProvider)) return Stream.value(const {});
  return ref.watch(appDatabaseProvider).watchUnsharedEntryIds(homeId);
});

/// [v3UnsharedEntryIdsProvider] as a plain set (empty while loading).
final v3UnsharedIdsProvider = Provider<Set<String>>(
  (ref) => ref.watch(v3UnsharedEntryIdsProvider).value ?? const <String>{},
);

/// What the partner's phone said about its switches (absent kinds: never
/// told, as from an older phone). Read again whenever a change arrives.
final v3PartnerShareStatesProvider = StreamProvider<Map<ShareKind, bool>>((
  ref,
) async* {
  final partnerId = ref.watch(
    v3HomeHeaderProvider.select((h) => h.partnerUserId),
  );
  if (partnerId == null || partnerId.isEmpty) {
    yield const {};
    return;
  }
  yield await PartnerShareStates.load(partnerId);
  await for (final _ in PartnerShareStates.changes) {
    yield await PartnerShareStates.load(partnerId);
  }
});

/// The partner's switches among [kinds] that are off, in [kinds]' order
/// (`V3.20h`, PROPOSED 4). Empty without a stored state.
List<ShareKind> partnerKindsOff(
  Map<ShareKind, bool> states,
  List<ShareKind> kinds,
) => [
  for (final k in kinds)
    if (states[k] == false) k,
];

/// [items] without the unshared ones: what Together counts.
List<T> withoutUnshared<T>(
  List<T> items,
  Set<String> unshared,
  String Function(T) idOf,
) {
  if (unshared.isEmpty || items.isEmpty) return items;
  return List<T>.unmodifiable(items.where((e) => !unshared.contains(idOf(e))));
}
