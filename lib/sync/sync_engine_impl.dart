import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart' show Value, BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/utils/uuid_generator.dart';
import '../features/notifications/notification_models.dart';
import '../features/profile/partner_profile_controller.dart';
import '../features/profile/user_profile_controller.dart';
import 'crypto/sodium_crypto_service.dart';
import 'db/app_database.dart';
import 'db/local_state_store_impl.dart';
import 'encryption_service.dart';
import 'event_store.dart';
import 'event_store_impl.dart';
import 'key_management/home_key_store.dart';
import 'local_state_store.dart';
import 'delete_ask.dart';
import 'share_gate.dart';
import 'sync_engine.dart';
import '../v3/time/time_data.dart';
import '../v3/time/time_projection.dart';
import '../v3/more/more_data.dart';
import '../v3/more/more_projection.dart';
import '../v3/income/income_repair.dart';

class SyncEngineImpl implements SyncEngine {
  @override
  final EventStore eventStore;

  @override
  final LocalStateStore localStateStore;

  @override
  final SodiumCryptoService encryptionService;

  final HomeKeyStore keyStore;
  final SupabaseClient? supabaseClient;
  final String Function()? getCurrentUserId;
  final String? Function()? getActiveHomeId;

  /// Optional callback invoked when partner activity is received and decrypted
  void Function(CoveNotificationPayload payload)? onInboundActivityReceived;

  /// Optional override for fetching remote `pet_*` events in
  /// [reconcileUnprojectedPetEvents] (used in unit tests without a live
  /// Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemotePetEvents;

  /// Optional override for fetching remote `budget_month_*` events in
  /// [reconcileUnprojectedBudgetMonthEvents] (used in unit tests without a
  /// live Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteBudgetMonthEvents;

  /// Optional override for fetching remote `income_*` events in
  /// [reconcileUnprojectedIncomeEvents] (used in unit tests without a live
  /// Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteIncomeEvents;

  /// Optional override for fetching remote schema v16 `money_date_mark_*` and
  /// `pay_allocation_*` events in [reconcileUnprojectedV16ReportEvents] (used
  /// in unit tests without a live Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV16ReportEvents;

  /// Optional override for fetching remote schema v17 commitment events in
  /// [reconcileUnprojectedV17CommitmentEvents] (used in unit tests without a
  /// live Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV17CommitmentEvents;

  /// Optional override for fetching remote schema v18 account & statement-check
  /// events in [reconcileUnprojectedV18AccountEvents] (used in unit tests
  /// without a live Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV18AccountEvents;

  /// Optional override for fetching remote schema v19 savings events in
  /// [reconcileUnprojectedV19SavingsEvents] (used in unit tests without a live
  /// Supabase client).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV19SavingsEvents;

  /// Optional override for fetching remote events in
  /// [reconcileUnprojectedV20TimeEvents] (unit tests without Supabase).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV20TimeEvents;

  /// Optional override for fetching remote events in
  /// [reconcileUnprojectedV21MoreEvents] (unit tests without Supabase).
  final Future<List<Map<String, dynamic>>> Function(String homeId)?
      fetchRemoteV21MoreEvents;

  static const List<String> petEventTypes = <String>[
    'pet_created',
    'pet_renamed',
    'pet_archived',
    'pet_tag_added',
    'pet_tag_removed',
  ];

  static const List<String> budgetMonthEventTypes = <String>[
    'budget_month_updated',
    'budget_month_deleted',
  ];

  static const List<String> incomeEventTypes = <String>[
    'income_created',
    'income_updated',
    'income_deleted',
    'income_amount_deleted',
    'income_receipt_updated',
    'income_receipt_deleted',
  ];

  static const List<String> v16ReportEventTypes = <String>[
    'money_date_mark_updated',
    'money_date_mark_deleted',
    'pay_allocation_created',
    'pay_allocation_updated',
    'pay_allocation_deleted',
  ];

  static const List<String> v17CommitmentEventTypes = <String>[
    'subscription_added',
    'subscription_updated',
    'commitment_payment_updated',
    'commitment_payment_deleted',
  ];

  static const List<String> v18AccountEventTypes = <String>[
    'account_added',
    'account_updated',
    'account_stopped',
    'account_deleted',
    'statement_checked',
    'statement_check_deleted',
    'expense_logged',
    'expense_updated',
  ];

  static const List<String> v19SavingsEventTypes = <String>[
    'saving_kind_upserted',
    'saving_kind_archived',
    'saving_goal_added',
    'saving_goal_updated',
    'saving_goal_closed',
    'saving_goal_deleted',
    'saving_goal_reached',
    'saving_plan_upserted',
    'saving_plan_deleted',
    'saving_entry_upserted',
    'saving_entry_deleted',
    'saving_values_updated',
    'saving_value_deleted',
    'saving_bring_in_recorded',
  ];

  static String petReconciledPrefKey(String homeId) =>
      'cove_v12_pet_events_reconciled_$homeId';

  static String budgetMonthReconciledPrefKey(String homeId) =>
      'cove_v14_budget_events_reconciled_$homeId';

  static String incomeReconciledPrefKey(String homeId) =>
      'cove_v15_income_events_reconciled_$homeId';

  /// `V3.11b`: the hidden-income repair has run for this home.
  static String incomeRepairV311bPrefKey(String homeId) =>
      'cove_v3_11b_income_repair_done_$homeId';

  static String v16ReportReconciledPrefKey(String homeId) =>
      'cove_v16_report_events_reconciled_$homeId';

  static String v17CommitmentReconciledPrefKey(String homeId) =>
      'cove_v17_commitment_events_reconciled_$homeId';

  static String v18AccountReconciledPrefKey(String homeId) =>
      'cove_v18_account_events_reconciled_$homeId';

  static String v19SavingsReconciledPrefKey(String homeId) =>
      'cove_v19_savings_events_reconciled_$homeId';

  /// New Time kinds plus the v2 kinds that carry v20 fields (`V3.7a`).
  static const List<String> v20TimeEventTypes = <String>[
    ...TimeEventTypes.all,
    ...TimeEventTypes.extendedV2Kinds,
  ];

  static String v20TimeReconciledPrefKey(String homeId) =>
      'cove_v20_time_events_reconciled_$homeId';

  /// New More kinds plus the list kinds that carry v21 fields (`V3.8a`).
  static const List<String> v21MoreEventTypes = <String>[
    ...MoreEventTypes.all,
    ...MoreEventTypes.extendedV2Kinds,
  ];

  static String v21MoreReconciledPrefKey(String homeId) =>
      'cove_v21_more_events_reconciled_$homeId';

  /// The event type as it may appear in a log line: Mood and Documents kinds
  /// are never named in logs (`V3.8a`, Phase 8 decision 4).
  /// A privacy switch change (`V3.20g`) and an ask to delete everything
  /// (`V3.20i`) are never named either.
  static String loggableEventType(String eventType) =>
      MoreEventTypes.all.contains(eventType) ||
              eventType == ShareGate.settingChangedEvent ||
              DeleteAskEvents.all.contains(eventType)
          ? 'private'
          : eventType;

  /// This phone's privacy switches (`V3.20g`); defaults to
  /// [ShareSwitches.load]. Read only for a spend, a savings put-in or a
  /// habit (`V3.20h`).
  final Future<ShareSwitches> Function()? loadShareSwitches;

  final StreamController<SyncConnectionState> _connectionStateController =
      StreamController<SyncConnectionState>.broadcast();

  SyncConnectionState _currentState = SyncConnectionState.disconnected;

  SyncConnectionState get currentState => _currentState;
  RealtimeChannel? _realtimeChannel;
  Timer? _outboxFlushTimer;
  Timer? _foregroundPollTimer;
  bool _isFlushing = false;
  int _consecutiveFailures = 0;
  final Set<String> _processedEventIds = <String>{};

  SyncEngineImpl({
    required this.eventStore,
    required this.localStateStore,
    SodiumCryptoService? encryptionService,
    HomeKeyStore? keyStore,
    this.supabaseClient,
    this.getCurrentUserId,
    this.getActiveHomeId,
    this.onInboundActivityReceived,
    this.fetchRemotePetEvents,
    this.fetchRemoteBudgetMonthEvents,
    this.fetchRemoteIncomeEvents,
    this.fetchRemoteV16ReportEvents,
    this.fetchRemoteV17CommitmentEvents,
    this.fetchRemoteV18AccountEvents,
    this.fetchRemoteV19SavingsEvents,
    this.fetchRemoteV20TimeEvents,
    this.fetchRemoteV21MoreEvents,
    this.loadShareSwitches,
  })  : encryptionService = encryptionService ?? SodiumCryptoService(),
        keyStore = keyStore ?? HomeKeyStore();

  @override
  Stream<SyncConnectionState> get connectionState =>
      _connectionStateController.stream;

  String get currentUserId =>
      getCurrentUserId?.call() ??
      supabaseClient?.auth.currentUser?.id ??
      'local_user';

  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {
    _updateConnectionState(SyncConnectionState.connecting);

    final resolvedHomeId = activeHomeId ?? getActiveHomeId?.call();
    if (resolvedHomeId != null && resolvedHomeId.isNotEmpty) {
      if (activeHomeKey != null) {
        await keyStore.saveKey(resolvedHomeId, Uint8List.fromList(activeHomeKey));
      } else {
        final existingKey = await keyStore.getKey(resolvedHomeId);
        if (existingKey == null) {
          _updateConnectionState(SyncConnectionState.disconnected);
          return;
        }
      }
    }

    await localStateStore.initialize();

    // Setup Supabase Realtime subscriptions if client is available
    if (supabaseClient != null) {
      try {
        _subscribeToRealtime(homeId: activeHomeId ?? getActiveHomeId?.call());
      } catch (e) {
        _updateConnectionState(SyncConnectionState.error);
      }
    }

    _updateConnectionState(SyncConnectionState.connected);

    // Start periodic outbox drain & periodic foreground polling
    _startOutboxTimer();
    _startForegroundPoller();

    // Trigger immediate outbox flush, delivery reconciliation, and v12/v14/v15/v16/v17 upgrade safety nets
    unawaited(flushOutbox());
    unawaited(reconcileDeliveryConfirmations());
    unawaited(reconcileUnprojectedPetEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedBudgetMonthEvents(homeId: resolvedHomeId));
    // V3.11b: the hidden-income repair runs once, after income events are
    // caught up, so it reads the same rows the other phone has.
    unawaited(
      reconcileUnprojectedIncomeEvents(homeId: resolvedHomeId)
          .then((_) => repairHiddenIncomesOnce(homeId: resolvedHomeId)),
    );
    unawaited(reconcileUnprojectedV16ReportEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedV17CommitmentEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedV18AccountEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedV19SavingsEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedV20TimeEvents(homeId: resolvedHomeId));
    unawaited(reconcileUnprojectedV21MoreEvents(homeId: resolvedHomeId));
  }

  void _subscribeToRealtime({String? homeId}) {
    if (supabaseClient == null) return;
    try {
      _realtimeChannel?.unsubscribe();
    } catch (_) {}

    final targetId = homeId ?? getActiveHomeId?.call();
    final channelName = (targetId != null && targetId.isNotEmpty)
        ? 'cove_home_$targetId'
        : 'cove_sync_channel';

    debugPrint('[SyncEngine] Subscribing to Supabase Realtime channel: $channelName');

    _realtimeChannel = supabaseClient!
        .channel(channelName)
        .onBroadcast(
          event: 'sync_event',
          callback: (payload) =>
              _handleInboundEvent(Map<String, dynamic>.from(payload), isLiveEvent: true),
        )
        .onBroadcast(
          event: 'sync_ack',
          callback: (payload) =>
              _handleInboundDelivery(Map<String, dynamic>.from(payload)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'home_events',
          callback: (payload) => _handleInboundEvent(payload.newRecord, isLiveEvent: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'event_deliveries',
          callback: (payload) => _handleInboundDelivery(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'home_members',
          callback: (payload) => _handleInboundMemberChange(payload.newRecord),
        )
        .subscribe();
  }

  void _handleInboundMemberChange(Map<String, dynamic> record) {
    try {
      final hId = record['home_id']?.toString();
      final uId = record['user_id']?.toString();
      final dName = record['display_name']?.toString().trim();
      final avatar = record['avatar_url']?.toString();
      final currentUserId = supabaseClient?.auth.currentUser?.id;

      if (hId == null || uId == null || dName == null || dName.isEmpty) return;
      if (currentUserId != null && uId == currentUserId) {
        UserProfileNotifier.updateUserFromRemote(
          name: dName,
          avatarUrl: avatar,
        );
        return; // Do not update partner profile for self!
      }

      PartnerProfileNotifier.updatePartnerFromRemote(
        homeId: hId,
        name: dName,
        avatarUrl: avatar,
        userId: uId,
      );
    } catch (e) {
      debugPrint('[SyncEngine] Error handling inbound member change: $e');
    }
  }

  /// Visible for testing to simulate inbound Realtime events directly.
  @visibleForTesting
  Future<void> handleInboundEvent(Map<String, dynamic> record,
          {bool isLiveEvent = true}) =>
      _handleInboundEvent(record, isLiveEvent: isLiveEvent);

  /// Processes an incoming event row pushed from Supabase Realtime (Broadcast or Postgres CDC).
  Future<void> _handleInboundEvent(Map<String, dynamic> record,
      {bool isLiveEvent = false}) async {
    final homeId = record['home_id']?.toString() ?? '';
    final actorId = record['actor_id']?.toString() ?? '';
    final eventId = record['id']?.toString() ?? '';
    final eventType = record['event_type']?.toString() ?? '';
    final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
    final createdAt = DateTime.tryParse(record['created_at']?.toString() ?? '') ??
        DateTime.now().toUtc();

    if (homeId.isEmpty ||
        actorId.isEmpty ||
        eventId.isEmpty ||
        eventType.isEmpty ||
        rawCiphertext.isEmpty) {
      return;
    }

    // Deduplication: prevent reprocessing if already processed in memory,
    // already in outbox (originated on this client), or previously applied locally.
    if (_processedEventIds.contains(eventId)) {
      return;
    }
    if (await eventStore.hasEvent(eventId)) {
      _processedEventIds.add(eventId);
      return;
    }
    if (await localStateStore.hasEvent(eventId)) {
      _processedEventIds.add(eventId);
      // Ensure delivery confirmation is sent to Supabase even if already applied locally
      if (actorId != currentUserId) {
        unawaited(_recordDeliveryAck(eventId: eventId, memberId: currentUserId));
      }
      return;
    }

    if (_processedEventIds.length > 500) {
      _processedEventIds.remove(_processedEventIds.first);
    }
    _processedEventIds.add(eventId);

    // Retrieve symmetric key for the event's home
    final homeKey = await keyStore.getKey(homeId);
    if (homeKey == null) {
      debugPrint('[SyncEngine] Inbound event $eventId received, but no key found for home $homeId');
      return;
    }

    try {
      final encryptedPayload =
          encryptionService.deserializeFromTransportString(rawCiphertext);
      final plaintextJson = await encryptionService.decrypt(
        payload: encryptedPayload,
        homeKey: homeKey,
      );
      final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

      // Apply to local Drift SQLite projections
      await localStateStore.applyEvent(
        eventId: eventId,
        homeId: homeId,
        eventType: eventType,
        payload: payloadMap,
        timestamp: createdAt,
        authorId: actorId,
      );
      debugPrint('[SyncEngine] Successfully applied inbound event ${loggableEventType(eventType)} to local store');

      final inboundPartnerName = (payloadMap['display_name'] ?? payloadMap['actor_name']) as String?;
      if (inboundPartnerName != null &&
          inboundPartnerName.trim().isNotEmpty &&
          inboundPartnerName.trim() != 'Partner' &&
          inboundPartnerName.trim() != 'You') {
        unawaited(PartnerProfileNotifier.updatePartnerFromRemote(
          homeId: homeId,
          name: inboundPartnerName,
          avatarUrl: payloadMap['avatar_url'] as String?,
          userId: actorId,
        ));
      }

      // Send delivery confirmation only for partner's events (not our own multi-device events)
      if (actorId != currentUserId) {
        unawaited(_recordDeliveryAck(eventId: eventId, memberId: currentUserId));
      }

      // Trigger partner activity notification callback ONLY for live Realtime events from partner
      if (isLiveEvent && actorId != currentUserId) {
        final notifPayload = CoveNotificationPayload.fromDecrypted(
          homeId: homeId,
          actorId: actorId,
          eventType: eventType,
          eventId: eventId,
          payload: payloadMap,
        );
        onInboundActivityReceived?.call(notifPayload);
      }
    } catch (e, st) {
      debugPrint('[SyncEngine] Error decrypting/applying inbound event: $e\n$st');
    }
  }

  /// Sends a delivery ack broadcast and records it in Supabase `event_deliveries`.
  Future<void> _recordDeliveryAck({
    required String eventId,
    required String memberId,
  }) async {
    if (_realtimeChannel != null) {
      unawaited(_realtimeChannel!.sendBroadcastMessage(
        event: 'sync_ack',
        payload: {
          'event_id': eventId,
          'member_id': memberId,
        },
      ));
    }

    if (supabaseClient != null) {
      try {
        await supabaseClient!.from('event_deliveries').upsert(
          {
            'event_id': eventId,
            'member_id': memberId,
            'delivered_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'event_id,member_id',
          ignoreDuplicates: true,
        );
        debugPrint('[SyncEngine] Sent delivery ack for event $eventId');
      } catch (ackErr) {
        debugPrint('[SyncEngine] Error recording delivery ack for event $eventId: $ackErr');
      }
    }
  }

  /// Processes an acknowledgment row pushed from Supabase Realtime.
  /// When a partner's device acknowledges receipt of our event, this flips
  /// our local status from 1-tick (savedLocally) to 2-ticks (syncedToPartner).
  Future<void> _handleInboundDelivery(Map<String, dynamic> record) async {
    final eventId = record['event_id']?.toString();
    final memberId = record['member_id']?.toString();
    if (eventId == null) return;

    // A partner (not ourselves) has confirmed receipt of an event
    if (memberId == null || memberId != currentUserId) {
      await eventStore.markEventSynced(eventId);
      debugPrint('[SyncEngine] Marked event $eventId as syncedToPartner via inbound delivery');
    }
  }

  @override
  Future<void> dispatchLocalEvent({
    required String eventType,
    required Map<String, dynamic> payload,
    String? homeId,
  }) async {
    var targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) {
      final allHomes = await keyStore.getAllHomeIds();
      if (allHomes.isNotEmpty) {
        targetHomeId = allHomes.first;
      }
    }
    if (targetHomeId == null || targetHomeId.isEmpty) {
      throw StateError('Cannot dispatch event: No active home selected.');
    }

    final homeKey = await keyStore.getKey(targetHomeId);
    if (homeKey == null) {
      throw StateError(
        'Cannot dispatch event: No symmetric key found for home $targetHomeId.',
      );
    }

    final resolvedHomeId = targetHomeId;
    final now = DateTime.now().toUtc();
    final eventId = _generateUuid();
    final actorId = currentUserId;

    // 1. Client-side authenticated encryption (AEAD SecretBox)
    final plaintextJson = jsonEncode(payload);
    final encrypted = await encryptionService.encrypt(
      plaintextJson: plaintextJson,
      homeKey: homeKey,
    );

    final event = CoveEncryptedEvent(
      id: eventId,
      homeId: resolvedHomeId,
      eventType: eventType,
      authorId: actorId,
      createdAt: now,
      ciphertext: encrypted.ciphertext,
      nonce: encrypted.nonce,
      syncStatus: EventSyncStatus.savedLocally,
    );

    // 2. One atomic transaction for the local record projection and its outbox
    //    event (`design/specs/18-widgets.md` § Ticking rule 3). Non-database
    //    side effects (e.g. FlutterSecureStorage) run in [postCommit] after the
    //    SQLite transaction commits so slow secure-storage I/O never holds the
    //    write transaction open.
    Future<void> Function()? postCommit;
    // Privacy switches (`V3.20g`): a new entry of yours made with its switch
    // off, and anything already marked unshared, stays on this phone.
    final shareKind = ShareGate.kindOf(eventType);
    final shareSwitches = shareKind == null
        ? null
        : await (loadShareSwitches ?? ShareSwitches.load)();
    final gateDb = switch ((eventStore, localStateStore)) {
      (EventStoreImpl e, _) => e.db,
      (_, LocalStateStoreImpl l) => l.db,
      _ => null,
    };
    var withheld = false;
    Future<void> writeRecordAndOutbox() async {
      if (shareKind != null && shareSwitches != null && gateDb != null) {
        withheld = await ShareGate.withhold(
          gateDb,
          homeId: resolvedHomeId,
          kind: shareKind,
          eventType: eventType,
          payload: payload,
          actorId: actorId,
          switches: shareSwitches,
        );
      }
      final stateStore = localStateStore;
      if (stateStore is LocalStateStoreImpl) {
        postCommit = await stateStore.applyEventInTransaction(
          eventId: eventId,
          homeId: resolvedHomeId,
          eventType: eventType,
          payload: payload,
          timestamp: now,
          authorId: actorId,
        );
      } else {
        await stateStore.applyEvent(
          eventId: eventId,
          homeId: resolvedHomeId,
          eventType: eventType,
          payload: payload,
          timestamp: now,
          authorId: actorId,
        );
      }
      if (withheld) return;
      await eventStore.appendEvent(
        event,
        payloadJson: plaintextJson,
      );
    }

    final store = eventStore;
    final stateStore = localStateStore;
    if (store is EventStoreImpl) {
      await store.db.transaction(writeRecordAndOutbox);
    } else if (stateStore is LocalStateStoreImpl) {
      await stateStore.db.transaction(writeRecordAndOutbox);
    } else {
      await writeRecordAndOutbox();
    }

    _processedEventIds.add(eventId);
    if (postCommit != null) {
      await postCommit!();
    }

    if (withheld) {
      await ShareSwitches.markMayHaveUnshared();
      return;
    }

    // 3. Attempt immediate push to Supabase relay
    unawaited(flushOutbox());
  }

  /// Drains pending outbox events to the Supabase blind relay.
  Future<void> flushOutbox() async {
    if (_isFlushing || supabaseClient == null) return;
    _isFlushing = true;

    try {
      // V3.21z: an ask to delete everything 7 days old never goes out.
      final store = localStateStore;
      if (store is LocalStateStoreImpl) {
        try {
          await dropExpiredDeleteAsks(store.db);
        } catch (_) {}
      }
      final pendingEvents = await eventStore.getPendingUploadEvents(limit: 25);
      if (pendingEvents.isEmpty) {
        _consecutiveFailures = 0;
        return;
      }

      for (final event in pendingEvents) {
        final transportPayload =
            encryptionService.serializeToTransportString(EncryptedPayload(
          ciphertext: event.ciphertext,
          nonce: event.nonce,
        ));

        // 1. Concurrently broadcast event in realtime via WebSocket to peer
        if (_realtimeChannel != null) {
          unawaited(_realtimeChannel!.sendBroadcastMessage(
            event: 'sync_event',
            payload: {
              'id': event.id,
              'home_id': event.homeId,
              'actor_id': event.authorId,
              'event_type': event.eventType,
              'encrypted_payload': transportPayload,
              'created_at': event.createdAt.toIso8601String(),
            },
          ));
        }

        // 2. Insert into Supabase home_events table
        await supabaseClient!.from('home_events').upsert(
          {
            'id': event.id,
            'home_id': event.homeId,
            'actor_id': event.authorId,
            'event_type': event.eventType,
            'encrypted_payload': transportPayload,
            'created_at': event.createdAt.toIso8601String(),
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        );
        debugPrint('[SyncEngine] Upserted event ${event.id} (${loggableEventType(event.eventType)}) to Supabase');

        // Immediately mark event as uploaded to break outbox re-upload loops
        await eventStore.markEventUploaded(event.id);

        // Check if partner already marked delivery for this event
        try {
          final existingDeliveries = await supabaseClient!
              .from('event_deliveries')
              .select('member_id')
              .eq('event_id', event.id)
              .neq('member_id', currentUserId);

          if ((existingDeliveries as List).isNotEmpty) {
            await eventStore.markEventSynced(event.id);
          }
        } catch (deliveryErr) {
          debugPrint('[SyncEngine] Delivery check error (non-fatal): $deliveryErr');
        }
      }

      _consecutiveFailures = 0;
      unawaited(reconcileDeliveryConfirmations());
    } catch (e, st) {
      debugPrint('[SyncEngine] Error flushing outbox to Supabase: $e\n$st');
      _consecutiveFailures++;
    } finally {
      _isFlushing = false;
    }
  }

  /// Queries Supabase `event_deliveries` for any locally uploaded events that
  /// have not yet been marked as synced to partner, ensuring zero stale single-ticks.
  @override
  Future<void> reconcileDeliveryConfirmations() async {
    if (supabaseClient == null) return;

    try {
      final unconfirmed = await eventStore.getUnconfirmedUploadedEvents(limit: 100);
      if (unconfirmed.isEmpty) return;

      final unconfirmedIds = unconfirmed.map((e) => e.id).toList();
      final rows = await supabaseClient!
          .from('event_deliveries')
          .select('event_id, member_id')
          .inFilter('event_id', unconfirmedIds);

      final deliveryRows = rows as List;
      if (deliveryRows.isEmpty) return;

      for (final record in deliveryRows) {
        final map = record as Map<String, dynamic>;
        final eventId = map['event_id']?.toString();
        final memberId = map['member_id']?.toString();

        if (eventId != null && (memberId == null || memberId != currentUserId)) {
          await eventStore.markEventSynced(eventId);
          debugPrint('[SyncEngine] Reconciled delivery confirmation for event $eventId');
        }
      }
    } catch (e) {
      debugPrint('[SyncEngine] Error reconciling delivery confirmations: $e');
    }
  }

  void _startOutboxTimer() {
    _outboxFlushTimer?.cancel();
    // Exponential backoff: 3s up to 30s
    final delaySeconds = _consecutiveFailures == 0
        ? 3
        : (_consecutiveFailures * 3).clamp(3, 30);

    _outboxFlushTimer = Timer(Duration(seconds: delaySeconds), () {
      flushOutbox().whenComplete(_startOutboxTimer);
    });
  }

  void _startForegroundPoller() {
    _foregroundPollTimer?.cancel();
    // Periodic background fetch every 4 seconds to guarantee zero missed events
    _foregroundPollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      pullLatestEvents();
    });
  }

  void _updateConnectionState(SyncConnectionState state) {
    _currentState = state;
    _connectionStateController.add(state);
  }

  String _generateUuid() => generateCoveUuid();

  DateTime? _lastPulledCreatedAt;

  @override
  Future<void> pullLatestEvents({String? homeId, bool forceFullCatchup = false}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || supabaseClient == null) return;

    if (forceFullCatchup) {
      _lastPulledCreatedAt = null;
    }

    try {
      final baseQuery = supabaseClient!
          .from('home_events')
          .select()
          .eq('home_id', targetHomeId);

      final query = _lastPulledCreatedAt != null
          ? baseQuery.gt('created_at', _lastPulledCreatedAt!.toIso8601String())
          : baseQuery;

      final rows = await query
          .order('created_at', ascending: true)
          .limit(100);

      for (final record in (rows as List)) {
        final map = record as Map<String, dynamic>;
        final dt = DateTime.tryParse(map['created_at']?.toString() ?? '');
        if (dt != null &&
            (_lastPulledCreatedAt == null || dt.isAfter(_lastPulledCreatedAt!))) {
          _lastPulledCreatedAt = dt;
        }
        await _handleInboundEvent(map, isLiveEvent: false);
      }

      // If full page returned, pull next batch until fully caught up
      if ((rows as List).length >= 100) {
        unawaited(pullLatestEvents(homeId: targetHomeId));
      }

      await flushOutbox();
      await reconcileDeliveryConfirmations();
    } catch (_) {
      // Offline or temporary fetch failure; silent background wake falls back gracefully
    }
  }

  /// First-launch v12 safety net (`design/specs/19-owners-and-pets.md` §4):
  ///
  /// Because an older (v11) app recorded incoming `pet_*` event IDs in
  /// `local_applied_events` before hitting `default: break;`, normal
  /// [pullLatestEvents] would skip those events after upgrading to v12.
  /// On the first launch after migrating to v12, this queries the server for
  /// all `pet_*` events in [homeId] and applies their projections in
  /// chronological order even if their IDs are already in `local_applied_events`.
  Future<int> reconcileUnprojectedPetEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemotePetEvents == null && supabaseClient == null) return 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = petReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemotePetEvents != null) {
        rows = await fetchRemotePetEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', petEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!petEventTypes.contains(eventType) || rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected pet_* events: $e',
      );
      return 0;
    }
  }


  /// First-launch v14 safety net (`V3.2a`):
  ///
  /// When a partner phone is still on schema v13 while a v14 phone emits
  /// `budget_month_*` events, the v13 phone ignores the unknown event type
  /// cleanly (`default: break;`) after recording its ID in
  /// `local_applied_events`. Once that phone upgrades to v14, this one-time
  /// catch-up replays any `budget_month_*` events from `home_events` in
  /// chronological order so `local_budget_months` converges immediately.
  Future<int> reconcileUnprojectedBudgetMonthEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteBudgetMonthEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = budgetMonthReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteBudgetMonthEvents != null) {
        rows = await fetchRemoteBudgetMonthEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', budgetMonthEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!budgetMonthEventTypes.contains(eventType) ||
            rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected budget_month_* events: $e',
      );
      return 0;
    }
  }


  /// First-launch v15 safety net (`V3.3a`):
  ///
  /// When a partner phone is still on schema v14 (or v13) while a v15 phone
  /// emits `income_*` events, the older phone ignores the unknown event type
  /// cleanly (`default: break;`) after recording its ID in
  /// `local_applied_events`. Once that phone upgrades to v15, this one-time
  /// catch-up replays any `income_*` events from `home_events` in chronological
  /// order so `local_incomes`, `local_income_amounts`, and
  /// `local_income_receipts` converge immediately.
  Future<int> reconcileUnprojectedIncomeEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteIncomeEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = incomeReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteIncomeEvents != null) {
        rows = await fetchRemoteIncomeEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', incomeEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!incomeEventTypes.contains(eventType) || rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected income_* events: $e',
      );
      return 0;
    }
  }


  /// `V3.11b` (finding 19): runs [repairHiddenMonthlyIncomes] once per home
  /// on the first start of beta 3. History is this phone's outbox plus the
  /// relay's income events (what the other phone received); offline, the
  /// outbox alone. Repairs go out like any edit. Writes one log line with
  /// counts only. Returns `null` when it did not run.
  Future<IncomeRepairCounts?> repairHiddenIncomesOnce({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return null;
    final store = localStateStore;
    if (store is! LocalStateStoreImpl) return null;
    final actorId = getCurrentUserId?.call();
    if (actorId == null || actorId.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = incomeRepairV311bPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) return null;

      final db = store.db;
      final history = <Map<String, dynamic>>[];
      final outbox = await (db.select(db.localOutboxEvents)
            ..where(
              (t) =>
                  t.homeId.equals(targetHomeId) &
                  t.eventType.isIn(const <String>[
                    'income_created',
                    'income_updated',
                  ]),
            ))
          .get();
      for (final row in outbox) {
        try {
          final decoded = jsonDecode(row.payloadJson);
          if (decoded is Map) history.add(Map<String, dynamic>.from(decoded));
        } catch (_) {}
      }
      try {
        history.addAll(await _fetchRemoteIncomePayloads(targetHomeId));
      } catch (_) {
        // Offline: the outbox alone.
      }

      final counts = await repairHiddenMonthlyIncomes(
        db: db,
        homeId: targetHomeId,
        history: history,
        actorId: actorId,
        emit: (eventType, payload) => dispatchLocalEvent(
          eventType: eventType,
          payload: payload,
          homeId: targetHomeId,
        ),
      );
      debugPrint(counts.logLine);
      await prefs.setBool(prefKey, true);
      return counts;
    } catch (_) {
      // Not marked done: it tries again on the next start.
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchRemoteIncomePayloads(
    String homeId,
  ) async {
    if (fetchRemoteIncomeEvents == null && supabaseClient == null) {
      return const <Map<String, dynamic>>[];
    }
    final homeKey = await keyStore.getKey(homeId);
    if (homeKey == null) return const <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> rows;
    if (fetchRemoteIncomeEvents != null) {
      rows = await fetchRemoteIncomeEvents!(homeId);
    } else {
      final rawRows = await supabaseClient!
          .from('home_events')
          .select()
          .eq('home_id', homeId)
          .inFilter('event_type', const <String>[
            'income_created',
            'income_updated',
          ]);
      rows = (rawRows as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList(growable: false);
    }
    final out = <Map<String, dynamic>>[];
    for (final record in rows) {
      final eventType = record['event_type']?.toString() ?? '';
      final raw = record['encrypted_payload']?.toString() ?? '';
      if ((eventType != 'income_created' && eventType != 'income_updated') ||
          raw.isEmpty) {
        continue;
      }
      try {
        final plaintext = await encryptionService.decrypt(
          payload: encryptionService.deserializeFromTransportString(raw),
          homeKey: homeKey,
        );
        final decoded = jsonDecode(plaintext);
        if (decoded is Map) out.add(Map<String, dynamic>.from(decoded));
      } catch (_) {}
    }
    return out;
  }

  /// First-launch v16 safety net (`V3.3f`):
  ///
  /// When a partner phone is still on schema v15 (or earlier) while a v16 phone
  /// emits `money_date_mark_*` or `pay_allocation_*` events, the older phone
  /// ignores the unknown event type cleanly (`default: break;`) after recording
  /// its ID in `local_applied_events`. Once that phone upgrades to v16, this
  /// one-time catch-up replays any `v16ReportEventTypes` from `home_events` in
  /// chronological order so `local_money_date_marks` and `local_pay_allocations`
  /// converge immediately.
  Future<int> reconcileUnprojectedV16ReportEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV16ReportEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v16ReportReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV16ReportEvents != null) {
        rows = await fetchRemoteV16ReportEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v16ReportEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!v16ReportEventTypes.contains(eventType) || rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected v16 report/allocation events: $e',
      );
      return 0;
    }
  }


  /// First-launch v17 safety net (`V3.4a`):
  ///
  /// When a partner phone is still on schema v16 (or earlier) while a v17 phone
  /// emits `subscription_added`, `subscription_updated`,
  /// `commitment_payment_updated`, or `commitment_payment_deleted` events, the
  /// v16 phone projects only legacy subscription columns and ignores unknown
  /// `commitment_payment_*` events cleanly (`default: break;`) after recording
  /// their IDs in `local_applied_events`. Once that phone upgrades to v17, this
  /// one-time catch-up replays any `v17CommitmentEventTypes` from `home_events`
  /// in chronological order (with LWW + tombstones) so the 20 new v17
  /// commitment columns and `local_commitment_payments` converge immediately.
  Future<int> reconcileUnprojectedV17CommitmentEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV17CommitmentEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v17CommitmentReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV17CommitmentEvents != null) {
        rows = await fetchRemoteV17CommitmentEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v17CommitmentEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!v17CommitmentEventTypes.contains(eventType) ||
            rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected v17 commitment events: $e',
      );
      return 0;
    }
  }

  /// First-launch v18 safety net (`V3.5a`):
  ///
  /// When a partner phone is still on schema v17 (or earlier) while a v18 phone
  /// emits `account_*` / `statement_check*` events or `expense_*` events with
  /// `account_ref`, the v17 phone ignores unknown `account_*` /
  /// `statement_check*` events cleanly (`default: break;`) after recording
  /// their IDs in `local_applied_events` and lacked `local_expenses.account_ref`.
  /// Once that phone upgrades to v18, this one-time catch-up replays
  /// `v18AccountEventTypes` in chronological order so `local_accounts`,
  /// `local_statement_checks`, and `local_expenses.account_ref` converge
  /// immediately without rewriting unrelated expense fields.
  Future<int> reconcileUnprojectedV18AccountEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV18AccountEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v18AccountReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV18AccountEvents != null) {
        rows = await fetchRemoteV18AccountEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v18AccountEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!v18AccountEventTypes.contains(eventType) ||
            rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        if (eventType == 'expense_logged' || eventType == 'expense_updated') {
          final expId = (payloadMap['id'] as String?)?.trim();
          final rawRef = payloadMap['account_ref'];
          final cleared = payloadMap['account_ref_cleared'] == true;
          if (expId != null &&
              expId.isNotEmpty &&
              localStateStore is LocalStateStoreImpl) {
            final db = (localStateStore as LocalStateStoreImpl).db;
            if (await db.isTombstoned(expId)) continue;
            if (rawRef is String && rawRef.trim().isNotEmpty) {
              await (db.update(db.localExpenses)
                    ..where((t) => t.id.equals(expId)))
                  .write(
                LocalExpensesCompanion(accountRef: Value(rawRef.trim())),
              );
              appliedCount++;
            } else if (cleared) {
              await (db.update(db.localExpenses)
                    ..where((t) => t.id.equals(expId)))
                  .write(const LocalExpensesCompanion(accountRef: Value(null)));
              appliedCount++;
            }
          }
          if (eventId.isNotEmpty) {
            _processedEventIds.add(eventId);
          }
          continue;
        }

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected v18 account events: $e',
      );
      return 0;
    }
  }

  /// First-launch v19 safety net (`V3.6a`):
  ///
  /// When a partner phone is still on schema v18 (or earlier) while a v19 phone
  /// emits `saving_*` events, the v18 phone ignores unknown `saving_*` events
  /// cleanly (`default: break;`) after recording their IDs in
  /// `local_applied_events`. Once that phone upgrades to v19, this one-time
  /// catch-up replays `v19SavingsEventTypes` in chronological order so all five
  /// savings tables converge immediately.
  Future<int> reconcileUnprojectedV19SavingsEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV19SavingsEvents == null && supabaseClient == null) {
      return 0;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v19SavingsReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) {
        return 0;
      }

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV19SavingsEvents != null) {
        rows = await fetchRemoteV19SavingsEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v19SavingsEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final recordHomeId = record['home_id']?.toString() ?? targetHomeId;
        final actorId = record['actor_id']?.toString() ?? 'partner';
        final eventId = record['id']?.toString() ?? '';
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                DateTime.now().toUtc();

        if (!v19SavingsEventTypes.contains(eventType) ||
            rawCiphertext.isEmpty) {
          continue;
        }

        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        await localStateStore.applyEvent(
          eventId: eventId.isEmpty ? null : eventId,
          homeId: recordHomeId,
          eventType: eventType,
          payload: payloadMap,
          timestamp: createdAt,
          authorId: actorId,
        );
        if (eventId.isNotEmpty) {
          _processedEventIds.add(eventId);
        }
        appliedCount++;
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint(
        '[SyncEngine] Error reconciling unprojected v19 savings events: $e',
      );
      return 0;
    }
  }

  /// First-launch v20 catch-up (`V3.7a`).
  ///
  /// A v19 phone records `time_*`, `routine_tick_*`, `routine_skip_*`,
  /// `routine_owner_override_*` and `habit_rest_day_*` as applied but ignores
  /// them, and drops the v20 keys on `calendar_event_*`, `routine_event_*`,
  /// `habit_*` and `subscription_*`. After the upgrade this replays the new
  /// kinds and re-reads only the v20 fields of the old kinds, oldest first, once.
  Future<int> reconcileUnprojectedV20TimeEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV20TimeEvents == null && supabaseClient == null) return 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v20TimeReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) return 0;

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV20TimeEvents != null) {
        rows = await fetchRemoteV20TimeEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v20TimeEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        if (!v20TimeEventTypes.contains(eventType) || rawCiphertext.isEmpty) {
          continue;
        }
        final eventId = record['id']?.toString() ?? '';
        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        if (TimeEventTypes.extendedV2Kinds.contains(eventType)) {
          if (localStateStore is LocalStateStoreImpl &&
              await applyTimeFieldPatch(
                (localStateStore as LocalStateStoreImpl).db,
                eventType: eventType,
                payload: payloadMap,
              )) {
            appliedCount++;
          }
        } else {
          await localStateStore.applyEvent(
            eventId: eventId.isEmpty ? null : eventId,
            homeId: record['home_id']?.toString() ?? targetHomeId,
            eventType: eventType,
            payload: payloadMap,
            timestamp:
                DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                    DateTime.now().toUtc(),
            authorId: record['actor_id']?.toString() ?? 'partner',
          );
          appliedCount++;
        }
        if (eventId.isNotEmpty) _processedEventIds.add(eventId);
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (e) {
      debugPrint('[SyncEngine] Error reconciling unprojected v20 time events: $e');
      return 0;
    }
  }

  /// First-launch v21 catch-up (`V3.8a`).
  ///
  /// A v20 phone records `mood_entry_*` and `paper_*` as applied but ignores
  /// them, and drops `estimate_minutes` / `sort_order` on the list kinds. After
  /// the upgrade this replays the new kinds and re-reads only the v21 fields of
  /// the list kinds, oldest first, once. It logs nothing about Mood or papers.
  Future<int> reconcileUnprojectedV21MoreEvents({String? homeId}) async {
    final targetHomeId = homeId ?? getActiveHomeId?.call();
    if (targetHomeId == null || targetHomeId.isEmpty) return 0;
    if (fetchRemoteV21MoreEvents == null && supabaseClient == null) return 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefKey = v21MoreReconciledPrefKey(targetHomeId);
      if (prefs.getBool(prefKey) == true) return 0;

      final homeKey = await keyStore.getKey(targetHomeId);
      if (homeKey == null) return 0;

      final List<Map<String, dynamic>> rows;
      if (fetchRemoteV21MoreEvents != null) {
        rows = await fetchRemoteV21MoreEvents!(targetHomeId);
      } else {
        final rawRows = await supabaseClient!
            .from('home_events')
            .select()
            .eq('home_id', targetHomeId)
            .inFilter('event_type', v21MoreEventTypes)
            .order('created_at', ascending: true);
        rows = (rawRows as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(growable: false);
      }

      var appliedCount = 0;
      for (final record in rows) {
        final eventType = record['event_type']?.toString() ?? '';
        final rawCiphertext = record['encrypted_payload']?.toString() ?? '';
        if (!v21MoreEventTypes.contains(eventType) || rawCiphertext.isEmpty) {
          continue;
        }
        final eventId = record['id']?.toString() ?? '';
        final encryptedPayload =
            encryptionService.deserializeFromTransportString(rawCiphertext);
        final plaintextJson = await encryptionService.decrypt(
          payload: encryptedPayload,
          homeKey: homeKey,
        );
        final payloadMap = jsonDecode(plaintextJson) as Map<String, dynamic>;

        if (MoreEventTypes.extendedV2Kinds.contains(eventType)) {
          if (localStateStore is LocalStateStoreImpl &&
              await applyMoreListFieldPatch(
                (localStateStore as LocalStateStoreImpl).db,
                eventType: eventType,
                payload: payloadMap,
              )) {
            appliedCount++;
          }
        } else {
          await localStateStore.applyEvent(
            eventId: eventId.isEmpty ? null : eventId,
            homeId: record['home_id']?.toString() ?? targetHomeId,
            eventType: eventType,
            payload: payloadMap,
            timestamp:
                DateTime.tryParse(record['created_at']?.toString() ?? '') ??
                    DateTime.now().toUtc(),
            authorId: record['actor_id']?.toString() ?? 'partner',
          );
          appliedCount++;
        }
        if (eventId.isNotEmpty) _processedEventIds.add(eventId);
      }

      await prefs.setBool(prefKey, true);
      return appliedCount;
    } catch (_) {
      debugPrint('[SyncEngine] Error reconciling unprojected v21 events');
      return 0;
    }
  }

  /// Re-syncs a home after its local database was replaced by a backup restore.
  /// Clears the in-memory dedupe cache (which may reference events that are no
  /// longer present locally) and replays the full server log; events already in
  /// the restored applied-events ledger are skipped by the persistent dedupe.
  Future<void> resyncAfterRestore(String homeId) async {
    _processedEventIds.clear();
    await pullLatestEvents(homeId: homeId, forceFullCatchup: true);
  }

  @override
  Future<void> stop() async {
    _outboxFlushTimer?.cancel();
    _foregroundPollTimer?.cancel();
    await _realtimeChannel?.unsubscribe();
    _updateConnectionState(SyncConnectionState.disconnected);
  }
}
