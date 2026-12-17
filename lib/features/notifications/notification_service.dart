import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/isolate_ports.dart';
import '../../core/theme/cove_tokens.dart';
import '../../sync/db/app_database.dart';
import '../../sync/key_management/home_key_store.dart';
import '../../sync/sync_engine.dart';
import '../../v3/accounts/account_reminders.dart';
import '../../v3/commitments/commitment_backfill.dart';
import '../../v3/commitments/commitment_reminders.dart';
import '../../v3/savings/saving_maths.dart';
import '../../v3/savings/saving_models.dart';
import '../../v3/savings/saving_put_in.dart';
import '../../v3/savings/saving_reminders.dart';
import '../../v3/documents/paper_reminders.dart' show PaperReminderPlan;
import '../../v3/more/mood/mood_reminder.dart' show kMoodReminderTag;
import '../../v3/more/profile/birthday.dart' show
        nextBirthdayReminder,
        partnerBirthdayReminderOn,
        setPartnerBirthdayReminderOn;
import '../../v3/time/habits/habit_reminders.dart';
import '../../v3/time/routines/routine_reminders.dart';
import '../profile/preferences_controller.dart';
import 'notification_copy.dart';
import 'notification_models.dart';
import 'notification_pipeline.dart';
import 'quiet_hours.dart';

class NotificationService {
  static const String mainIsolatePortName = 'cove_fcm_main_isolate_port';
  final SupabaseClient? supabaseClient;
  final SyncEngine? syncEngine;
  final AppDatabase? appDatabase;
  final String? Function()? getCurrentUserId;
  final String? Function()? getPartnerName;
  final String? Function()? getCurrencySymbol;
  final void Function(NotificationModule module)? onNavigate;
  final void Function(CoveNotificationPayload payload)? onNavigatePayload;
  final LocalNotificationSink? notificationSink;
  final NotificationEventDecryptor? decryptEvent;
  final Future<bool?> Function()? localNotificationsInitializer;
  final Duration budget;

  NotificationModule? _pendingNavigationModule;
  CoveNotificationPayload? _pendingNotificationPayload;

  /// Retrieves and clears any pending navigation module queued from launch notifications.
  NotificationModule? consumePendingNavigationModule() {
    final mod = _pendingNavigationModule;
    _pendingNavigationModule = null;
    return mod;
  }

  /// Retrieves and clears any pending full notification payload queued from launch notifications.
  CoveNotificationPayload? consumePendingNotificationPayload() {
    final p = _pendingNotificationPayload;
    _pendingNotificationPayload = null;
    return p;
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _localNotificationsInitialized = false;
  bool _localNotificationsInitFailed = false;
  Future<void>? _localNotificationsInitFuture;
  String? _lastRegisteredToken;

  bool get localNotificationsInitialized => _localNotificationsInitialized;
  bool get localNotificationsInitFailed => _localNotificationsInitFailed;

  late final LocalNotificationSink _sink =
      notificationSink ??
      FlutterLocalNotificationSink(
        plugin: _localNotifications,
        ensureInitialized: () async {
          if (!_localNotificationsInitialized) {
            await initializeLocalNotifications();
          }
        },
      );

  late final NotificationPipeline pipeline = NotificationPipeline(
    sink: _sink,
    database: appDatabase,
    decryptEvent: decryptEvent,
    supabaseClient: supabaseClient,
    budget: budget,
    getViewerUserId: () => currentUserId,
    getPartnerName: getPartnerName,
    getCurrencySymbol: getCurrencySymbol,
  );

  final StreamController<CoveNotificationPayload>
  _notificationStreamController =
      StreamController<CoveNotificationPayload>.broadcast();

  final StreamController<NotificationModule> _navigationStreamController =
      StreamController<NotificationModule>.broadcast();

  final StreamController<CoveNotificationPayload>
  _navigationPayloadStreamController =
      StreamController<CoveNotificationPayload>.broadcast();

  NotificationService({
    this.supabaseClient,
    this.syncEngine,
    this.appDatabase,
    this.getCurrentUserId,
    this.getPartnerName,
    this.getCurrencySymbol,
    this.onNavigate,
    this.onNavigatePayload,
    this.notificationSink,
    this.decryptEvent,
    this.localNotificationsInitializer,
    this.budget = NotificationPipeline.defaultBudget,
  });

  Stream<CoveNotificationPayload> get onNotificationReceived =>
      _notificationStreamController.stream;

  Stream<NotificationModule> get onNavigateToModule =>
      _navigationStreamController.stream;

  Stream<CoveNotificationPayload> get onNavigateToPayload =>
      _navigationPayloadStreamController.stream;

  String? get currentUserId =>
      getCurrentUserId?.call() ?? supabaseClient?.auth.currentUser?.id;

  /// Platform string registered in `public.user_devices.platform` by Android
  /// builds that include the 3.14c on-device notification pipeline.
  static const String androidDataV1Platform = 'android:data-v1';

  /// Legacy Android platform string registered when `flutter_local_notifications`
  /// fails to initialize so the server falls back to messages Android displays itself.
  static const String androidLegacyPlatform = 'android';

  /// Registers an FCM token against the user's account in public.user_devices.
  Future<bool> registerDeviceToken(String token, {String? platform}) async {
    _lastRegisteredToken = token;
    final pendingInit = _localNotificationsInitFuture;
    if (pendingInit != null) {
      try {
        await pendingInit;
      } catch (_) {}
    }

    final uid = currentUserId;
    if (uid == null || supabaseClient == null) return false;

    try {
      final detectedPlatform = platform ?? defaultPlatformString();
      await supabaseClient!.from('user_devices').upsert({
        'user_id': uid,
        'fcm_token': token,
        'platform': detectedPlatform,
        'last_seen_at': clock.now().toUtc().toIso8601String(),
      }, onConflict: 'fcm_token');
      debugPrint(
        '[NotificationService] Device token registered successfully in user_devices for $uid (platform: $detectedPlatform)',
      );
      return true;
    } catch (e) {
      debugPrint('[NotificationService] Failed to register device token: $e');
      return false;
    }
  }

  /// Removes an FCM token upon sign-out.
  Future<bool> unregisterDeviceToken(String token) async {
    if (supabaseClient == null) return false;

    try {
      await supabaseClient!
          .from('user_devices')
          .delete()
          .eq('fcm_token', token);
      debugPrint(
        '[NotificationService] Device token unregistered successfully',
      );
      return true;
    } catch (e) {
      debugPrint('[NotificationService] Failed to unregister device token: $e');
      return false;
    }
  }

  final Set<String> _recentNotifiedEventIds = {};

  /// Enriches a notification payload with actorName and decrypted details
  /// from local SQLite database if not already enriched.
  Future<CoveNotificationPayload> enrichPayload(
    CoveNotificationPayload payload,
  ) async {
    final rawPartnerName = getPartnerName?.call();
    final partnerName =
        (rawPartnerName != null &&
            rawPartnerName.trim().isNotEmpty &&
            rawPartnerName.trim() != 'Partner')
        ? rawPartnerName.trim()
        : null;

    // 1. If payload already has rich details, ensure partner's name is attached
    if (payload.payload != null && payload.payload!.isNotEmpty) {
      final pActor =
          (payload.payload!['actor_name'] ?? payload.payload!['display_name'])
              as String?;
      final resolvedName =
          partnerName ??
          ((pActor != null &&
                  pActor.trim().isNotEmpty &&
                  pActor.trim() != 'Partner')
              ? pActor.trim()
              : null);

      if ((payload.actorName == null || payload.actorName == 'Partner') &&
          resolvedName != null &&
          resolvedName.isNotEmpty) {
        return CoveNotificationPayload.fromDecrypted(
          homeId: payload.homeId,
          actorId: '',
          eventType: payload.eventType,
          eventId: payload.eventId,
          payload: payload.payload!,
          actorName: resolvedName,
          preferredCurrencySymbol: getCurrencySymbol?.call(),
        );
      }
      return payload;
    }

    // 2. Otherwise, look up the decrypted event from Drift SQLite
    if (appDatabase != null &&
        payload.eventId != null &&
        payload.eventId!.isNotEmpty) {
      try {
        final ev = await (appDatabase!.select(
          appDatabase!.localActivityEvents,
        )..where((t) => t.id.equals(payload.eventId!))).getSingleOrNull();

        if (ev != null && ev.payloadJson.isNotEmpty) {
          final pMap = jsonDecode(ev.payloadJson) as Map<String, dynamic>;
          final isSelf = ev.actorId == currentUserId;
          final pActor =
              (pMap['actor_name'] ?? pMap['display_name']) as String?;
          final resolvedName =
              partnerName ??
              ((pActor != null &&
                      pActor.trim().isNotEmpty &&
                      pActor.trim() != 'Partner')
                  ? pActor.trim()
                  : null);
          final effectiveActor = isSelf ? 'You' : (resolvedName ?? 'Partner');

          return CoveNotificationPayload.fromDecrypted(
            homeId: payload.homeId,
            actorId: ev.actorId,
            eventType: ev.eventType,
            eventId: payload.eventId,
            payload: pMap,
            actorName: effectiveActor,
            preferredCurrencySymbol: getCurrencySymbol?.call(),
          );
        }
      } catch (e) {
        debugPrint(
          '[NotificationService] Error enriching notification from DB: $e',
        );
      }
    }

    // 3. Fallback: If no DB row found, at least provide actorName if missing
    if (partnerName != null &&
        partnerName.isNotEmpty &&
        (payload.actorName == null || payload.actorName == 'Partner')) {
      final fallback = composeFallbackNotification(
        homeName: payload.title.isNotEmpty ? payload.title : 'Home',
        partnerName: partnerName,
        homeId: payload.homeId,
        eventId: payload.eventId ?? '',
        eventType: payload.eventType,
      );
      return payload.copyWith(
        actorName: partnerName,
        title: fallback.title,
        body: fallback.body,
      );
    }

    return payload;
  }

  /// Handles incoming push notification payloads through the unified
  /// [NotificationPipeline] (`design/specs/15-notifications.md` §4–§6).
  ///
  /// When [hasNotificationBlock] is `true` (legacy server message carrying a
  /// `notification` block), Android displays it itself so we do not show a
  /// second copy.
  Future<CoveNotificationPayload?> handleIncomingMessage(
    Map<String, dynamic> data, {
    bool hasNotificationBlock = false,
  }) async {
    if (hasNotificationBlock || data['__has_notification_block'] == true) {
      return null;
    }

    final homeId = (data['home_id'] as String?) ?? '';
    final eId = data['event_id'] as String?;
    if (eId != null && eId.isNotEmpty) {
      if (_recentNotifiedEventIds.contains(eId)) {
        return null;
      }
      _recentNotifiedEventIds.add(eId);
      if (_recentNotifiedEventIds.length > 200) {
        _recentNotifiedEventIds.remove(_recentNotifiedEventIds.first);
      }
    }

    // 1. Silent sync wake in foreground: pull unread events so UI streams stay fresh
    if (syncEngine != null && homeId.isNotEmpty) {
      try {
        await syncEngine!.pullLatestEvents(homeId: homeId);
      } catch (e) {
        debugPrint('[NotificationService] Error pulling latest events: $e');
      }
    }

    // 2. Run the unified read-only pipeline: decrypt -> compose -> batch -> show/replace/drop
    final result = await pipeline.handleDataMessage(
      data,
      hasNotificationBlock: hasNotificationBlock,
    );

    if (result.kind == PipelineOutcomeKind.muted) {
      final eventType = (data['event_type'] as String?) ?? 'generic';
      final module = CoveNotificationPayload.moduleForEventType(eventType);
      debugPrint(
        '[NotificationService] Notification for ${module.name} is muted locally. Silent wake only.',
      );
      return null;
    }

    if (!result.didShowNotification || result.payload == null) {
      return null;
    }

    final payload = result.payload!;
    if (!_notificationStreamController.isClosed) {
      _notificationStreamController.add(payload);
    }
    return payload;
  }

  /// Closes the open 90s batch for [listId] and cancels its active system
  /// notification card when the user opens that list in the app (§5).
  Future<int?> onListOpened(String listId) async {
    if (listId.isEmpty) return null;
    final closedId = await NotificationBatcherPreferences.closeBatch(listId);
    if (closedId != null) {
      try {
        await _sink.cancel(id: closedId, tag: listId);
      } catch (e) {
        debugPrint(
          '[NotificationService] Error cancelling list batch card: $e',
        );
      }
    }
    return closedId;
  }

  /// Maximum time the background handler waits for the main isolate to send
  /// `'received'` on the reply port before treating the port mapping as stale.
  static const Duration defaultForwardReceiptTimeout = Duration(seconds: 1);

  /// Background isolate entry helper invoked from `_firebaseMessagingBackgroundHandler`
  /// in `main.dart`.
  ///
  /// 1. Looks up [mainIsolatePortName] in [IsolateNameServer]. If a port is
  ///    registered, forwards the message data to it and waits up to
  ///    [forwardReceiptTimeout] (1 second) for an immediate `'received'`
  ///    receipt. If `'received'` arrives, returns
  ///    [PipelineOutcomeKind.forwardedToMainIsolate] without touching SQLite.
  ///    If no receipt arrives (the mapping is stale because the main isolate is
  ///    gone), removes the port mapping and continues down the read-only path in
  ///    the background so the notification is still shown.
  /// 2. Only when the main app is not running (or a stale mapping failed to
  ///    receipt), opens its own, separate, unshared read-only connection
  ///    (`OpenMode.readOnly` + `busy_timeout`, `enableMigrations: false`,
  ///    wrapped in [ReadOnlyQueryExecutor]) for the duration of the pipeline
  ///    and closes it in `finally`.
  static Future<PipelineResult> handleBackgroundRemoteMessage(
    RemoteMessage message, {
    String portName = mainIsolatePortName,
    Duration forwardReceiptTimeout = defaultForwardReceiptTimeout,
    Future<void> Function()? onStalePortFallback,
    File? databaseFile,
    Future<File> Function()? resolveDatabaseFile,
    AppDatabase? databaseOverride,
    void Function()? onReadOnlyDatabaseOpened,
    void Function()? onReadOnlyDatabaseRefusedSchemaMismatch,
    SupabaseClient? supabaseClientOverride,
    HomeKeyStore? keyStoreOverride,
    LocalNotificationSink? sinkOverride,
    NotificationEventDecryptor? decryptEventOverride,
    SharedPreferences? sharedPreferencesOverride,
    String? viewerUserIdOverride,
    Duration budget = NotificationPipeline.defaultBudget,
  }) async {
    if (message.notification != null) {
      return const PipelineResult(
        kind: PipelineOutcomeKind.ignoredNotificationBlock,
      );
    }

    final mainPort = IsolateNameServer.lookupPortByName(portName);
    if (mainPort != null) {
      final replyReceivePort = ReceivePort();
      Object? receipt;
      try {
        mainPort.send(<String, dynamic>{
          'data': Map<String, dynamic>.from(message.data),
          'has_notification_block': message.notification != null,
          'reply_port': replyReceivePort.sendPort,
        });
        receipt = await replyReceivePort.first.timeout(
          forwardReceiptTimeout,
          onTimeout: () => null,
        );
      } catch (_) {
        receipt = null;
      } finally {
        replyReceivePort.close();
      }
      if (receipt == 'received') {
        return const PipelineResult(
          kind: PipelineOutcomeKind.forwardedToMainIsolate,
        );
      }
      // No receipt arrived within 1 second — the port mapping is stale because
      // the main isolate is gone. Remove the port mapping and continue down the
      // read-only path in the background so the notification is still shown.
      IsolateNameServer.removePortNameMapping(portName);
      if (onStalePortFallback != null) {
        await onStalePortFallback();
      }
    }

    final db =
        databaseOverride ??
        await AppDatabase.openBackgroundReadOnlyIfSchemaMatches(
          file: databaseFile,
          resolveFile: resolveDatabaseFile,
        );
    if (db != null) {
      onReadOnlyDatabaseOpened?.call();
    } else {
      onReadOnlyDatabaseRefusedSchemaMismatch?.call();
    }
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      final sink =
          sinkOverride ??
          FlutterLocalNotificationSink(
            plugin: plugin,
            ensureInitialized: () async {
              const androidSettings = AndroidInitializationSettings(
                RenderedNotification.smallIconResource,
              );
              const iosSettings = DarwinInitializationSettings();
              await plugin.initialize(
                settings: const InitializationSettings(
                  android: androidSettings,
                  iOS: iosSettings,
                ),
              );
            },
          );

      SupabaseClient? supabase = supabaseClientOverride;
      if (supabase == null) {
        try {
          supabase = Supabase.instance.client;
        } catch (_) {}
      }

      final bgPipeline = NotificationPipeline(
        sink: sink,
        database: db,
        decryptEvent: decryptEventOverride,
        supabaseClient: supabase,
        keyStore: keyStoreOverride ?? HomeKeyStore(),
        budget: budget,
        sharedPreferences: sharedPreferencesOverride,
        getViewerUserId: () =>
            viewerUserIdOverride ?? supabase?.auth.currentUser?.id,
      );

      return await bgPipeline.handleRemoteMessage(message);
    } finally {
      if (databaseOverride == null && db != null) {
        await db.close();
      }
    }
  }

  /// Initializes local notifications plugin for Android / iOS.
  ///
  /// If initialization fails on Android (for example `invalid_icon` when a
  /// resource was stripped), marks [_localNotificationsInitFailed] = `true`,
  /// logs the failure loudly, and downgrades device token registration to
  /// plain `'android'` ([androidLegacyPlatform]) so the server falls back to
  /// legacy notification messages that Android displays itself.
  Future<void> initializeLocalNotifications() {
    if (_localNotificationsInitialized &&
        _localNotificationsInitFuture != null) {
      return _localNotificationsInitFuture!;
    }
    final future = _runInitializeLocalNotifications();
    _localNotificationsInitFuture = future;
    return future;
  }

  Future<void> _runInitializeLocalNotifications() async {
    if (kIsWeb) return;
    try {
      if (localNotificationsInitializer != null) {
        final ok = await localNotificationsInitializer!();
        if (ok == false) {
          throw StateError(
            'flutter_local_notifications initialize returned false',
          );
        }
        _localNotificationsInitialized = true;
        _localNotificationsInitFailed = false;
        debugPrint(
          '[NotificationService] Local notifications initialized successfully (platform: ${defaultPlatformString()})',
        );
        return;
      }

      const androidSettings = AndroidInitializationSettings(
        RenderedNotification.smallIconResource,
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      final initialized = await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          final payloadStr = response.payload;
          if (payloadStr != null && payloadStr.isNotEmpty) {
            try {
              final data = jsonDecode(payloadStr) as Map<String, dynamic>;
              final payload = CoveNotificationPayload.fromMap(
                data,
              ).copyWith(actionId: response.actionId);
              onNotificationTapped(payload);
            } catch (_) {}
          }
        },
      );
      if (initialized == false) {
        throw StateError(
          'flutter_local_notifications initialize returned false',
        );
      }

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            RenderedNotification.channelIdValue,
            'Partner Activity',
            description:
                'Realtime updates and notifications for household activity',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
      }

      _localNotificationsInitialized = true;
      _localNotificationsInitFailed = false;
      debugPrint(
        '[NotificationService] Local notifications initialized successfully (platform: ${defaultPlatformString()})',
      );

      // Check if a local notification launched the app from a terminated state
      final launchDetails = await _localNotifications
          .getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        final response = launchDetails.notificationResponse;
        final payloadStr = response?.payload;
        if (payloadStr != null && payloadStr.isNotEmpty) {
          try {
            final data = jsonDecode(payloadStr) as Map<String, dynamic>;
            final payload = CoveNotificationPayload.fromMap(
              data,
            ).copyWith(actionId: response?.actionId);
            debugPrint(
              '[NotificationService] App launched from local notification: ${payload.module}',
            );
            onNotificationTapped(payload);
          } catch (e) {
            debugPrint(
              '[NotificationService] Error parsing launch local notification: $e',
            );
          }
        }
      }
    } catch (e, st) {
      _localNotificationsInitialized = false;
      _localNotificationsInitFailed = true;
      debugPrint(
        '[NotificationService] ERROR: Local notifications initialization failed — '
        'falling back to legacy android platform ($androidLegacyPlatform): $e\n$st',
      );
      final existingToken = _lastRegisteredToken;
      if (existingToken != null &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        unawaited(
          registerDeviceToken(existingToken, platform: androidLegacyPlatform),
        );
      }
    }
  }

  /// Displays a heads-up system notification in the device tray.
  Future<void> showLocalNotification(CoveNotificationPayload payload) async {
    if (kIsWeb) return;
    try {
      final id = clock.now().millisecondsSinceEpoch ~/ 1000;
      await _sink.show(
        RenderedNotification(
          id: id,
          groupKey: 'cove_group_${payload.module.name}',
          module: payload.module,
          color: CoveTokens.dark.accentFill,
          title: payload.title,
          body: payload.body,
          tapPayload: payload,
        ),
      );
    } catch (e) {
      debugPrint(
        '[NotificationService] Error displaying local notification: $e',
      );
    }
  }

  final Set<String> _scheduledTonightKeys = <String>{};
  final Map<String, DateTime> _scheduledCommitmentReminders =
      <String, DateTime>{};
  final Map<String, ({DateTime scheduledAt, String body})>
  _scheduledAccountReminders =
      <String, ({DateTime scheduledAt, String body})>{};

  final Map<String, ({DateTime scheduledAt, String body})>
  _scheduledSavingReminders = <String, ({DateTime scheduledAt, String body})>{};

  @visibleForTesting
  void clearScheduledReminderTracking() {
    _scheduledSavingReminders.clear();
    _scheduledTonightKeys.clear();
    _scheduledCommitmentReminders.clear();
    _scheduledAccountReminders.clear();
    _scheduledRoutineReminders.clear();
  }

  /// Schedules one calm local reminder at [kMissedPaymentTonightReminderHour]
  /// (`21:00` / `9:00 PM`) today through [pipeline] using
  /// [composeMissedPaymentTonightReminder] (`486:11689`, `V3.4i` item 1).
  ///
  /// Deduplicated per `(homeId, subscriptionId, calendarDay)` so tapping
  /// `"Not yet"` or `"Remind me tonight"` repeatedly schedules strictly once.
  Future<RenderedNotification?> scheduleMissedPaymentTonightReminder({
    required String subscriptionId,
    required String name,
    required double amount,
    String? homeId,
    String? currencySymbol,
    int additionalCount = 0,
    DateTime? now,
  }) async {
    if (kIsWeb) return null;
    final effectiveNow = now ?? clock.now();
    final dayKey =
        '${effectiveNow.year.toString().padLeft(4, '0')}-${effectiveNow.month.toString().padLeft(2, '0')}-${effectiveNow.day.toString().padLeft(2, '0')}';
    final dedupeKey = '${homeId ?? ''}|$subscriptionId|$dayKey';
    if (_scheduledTonightKeys.contains(dedupeKey)) {
      return null;
    }

    final tonight = DateTime(
      effectiveNow.year,
      effectiveNow.month,
      effectiveNow.day,
      kMissedPaymentTonightReminderHour,
    );
    final resolvedSymbol = currencySymbol ?? getCurrencySymbol?.call() ?? '₹';
    final copy = composeMissedPaymentTonightReminder(
      name: name,
      amount: amount,
      currencySymbol: resolvedSymbol,
      additionalCount: additionalCount,
      homeId: homeId ?? '',
      subscriptionId: subscriptionId,
    );
    final tag = commitmentTonightReminderTag(subscriptionId);
    try {
      final rendered = await pipeline.scheduleLocalReminder(
        copy: copy,
        scheduledAt: tonight,
        idOverride: commitmentReminderNotificationId(tag),
        tag: tag,
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{
          'subscription_id': subscriptionId,
          'name': name,
          'amount': amount,
          if (additionalCount > 0) 'additional_count': additionalCount,
        },
      );
      if (rendered != null) {
        _scheduledTonightKeys.add(dedupeKey);
      }
      return rendered;
    } catch (e) {
      debugPrint('[NotificationService] Error scheduling tonight reminder: $e');
      return null;
    }
  }

  /// Cancels any scheduled advance, due-day 7 PM, or tonight 9 PM local
  /// reminders for [subscriptionId] and [dueOn] once the item is marked paid.
  Future<void> cancelCommitmentRemindersForCycle({
    required String subscriptionId,
    required String dueOn,
  }) async {
    _scheduledTonightKeys.removeWhere((k) => k.contains('|$subscriptionId|'));
    final tags = <String>[
      commitmentAdvanceReminderTag(subscriptionId, dueOn),
      commitmentDueTodayReminderTag(subscriptionId, dueOn),
      commitmentTonightReminderTag(subscriptionId),
    ];
    for (final tag in tags) {
      _scheduledCommitmentReminders.remove(tag);
      if (kIsWeb ||
          (notificationSink == null && !_localNotificationsInitialized)) {
        continue;
      }
      try {
        await _sink.cancel(id: commitmentReminderNotificationId(tag), tag: tag);
      } catch (e) {
        debugPrint(
          '[NotificationService] Error cancelling commitment reminder ($tag): $e',
        );
      }
    }
  }

  /// Reads the two switches that decide whether commitment reminders run:
  /// Notification settings (`muteSubscriptions`) and Check-in Reminders (every
  /// reminder of the home turned off).
  Future<({bool muted, bool remindersEnabled})> _commitmentReminderGate({
    String? homeId,
  }) async {
    var muted = false;
    var remindersEnabled = true;
    try {
      final prefs = await getPreferences();
      muted = prefs.muteSubscriptions;
    } catch (_) {}

    if (appDatabase != null && homeId != null && homeId.isNotEmpty) {
      try {
        final rows = await appDatabase!.getCheckinReminders(homeId);
        if (rows.isNotEmpty && rows.every((r) => !r.isEnabled)) {
          remindersEnabled = false;
        }
      } catch (_) {}
    }
    return (muted: muted, remindersEnabled: remindersEnabled);
  }

  /// `true` when commitment reminders are switched on for [homeId] (not muted in
  /// Notification settings and not all turned off in Check-in Reminders), so
  /// copy such as "Cove reminds you on the 31st." is never a broken promise.
  Future<bool> commitmentRemindersActive({String? homeId}) async {
    if (kIsWeb) return false;
    final gate = await _commitmentReminderGate(homeId: homeId);
    return !gate.muted && gate.remindersEnabled;
  }

  /// Synchronizes calm advance (`dueDate - remindDaysBefore` @ 9 AM) and
  /// due-day evening (`dueDate` @ 7 PM with `Mark it paid` + `Remind me tonight`
  /// actions) local reminders for [viewerRole] (`V3.4i` item 4).
  ///
  /// Cancels previously scheduled reminders when muted in Notification settings,
  /// disabled in Check-in Reminders settings, or already marked paid.
  Future<List<RenderedNotification>> syncCommitmentReminders({
    required Iterable<LocalSubscription> subscriptions,
    Iterable<LocalCommitmentPayment> payments =
        const <LocalCommitmentPayment>[],
    required CommitmentWhoPays viewerRole,
    required DateTime now,
    Duration? timeZoneOffset,
    String? homeCreatorId,
    String? homeId,
    String homeName = 'Home',
    String? currencySymbol,
  }) async {
    if (kIsWeb) return const <RenderedNotification>[];

    final gate = await _commitmentReminderGate(homeId: homeId);
    final muted = gate.muted;
    final remindersEnabled = gate.remindersEnabled;

    final resolvedSymbol = currencySymbol ?? getCurrencySymbol?.call() ?? '₹';
    final plans = evaluateCommitmentRemindersForViewer(
      subscriptions: subscriptions,
      payments: payments,
      now: now,
      viewerRole: viewerRole,
      remindersEnabled: remindersEnabled,
      commitmentsNotificationsMuted: muted,
      onlyFutureFromNow: true,
      homeName: homeName,
      currencySymbol: resolvedSymbol,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );

    final desiredTags = <String>{for (final p in plans) p.tag};
    final staleTags = _scheduledCommitmentReminders.keys
        .where((t) => !desiredTags.contains(t))
        .toList(growable: false);
    for (final tag in staleTags) {
      _scheduledCommitmentReminders.remove(tag);
      try {
        await _sink.cancel(id: commitmentReminderNotificationId(tag), tag: tag);
      } catch (_) {}
    }

    final scheduled = <RenderedNotification>[];
    for (final plan in plans) {
      if (_scheduledCommitmentReminders[plan.tag] == plan.scheduledAt) {
        continue;
      }
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: plan.copy,
          scheduledAt: plan.scheduledAt,
          idOverride: plan.notificationId,
          tag: plan.tag,
          color: CoveTokens.light.accentFill,
          payload: plan.toPayloadMap(),
        );
        if (rendered != null) {
          _scheduledCommitmentReminders[plan.tag] = plan.scheduledAt;
          scheduled.add(rendered);
        }
      } catch (e) {
        debugPrint(
          '[NotificationService] Error scheduling commitment reminder (${plan.tag}): $e',
        );
      }
    }
    return scheduled;
  }

  /// Cancels any scheduled statement-in reminder for `(accountId, statementOn)`
  /// once the card's statement is checked (`V3.5f` item 4).
  Future<void> cancelCardStatementInReminder({
    required String accountId,
    required String statementOn,
  }) async {
    final tag = cardStatementInReminderTag(accountId, statementOn);
    _scheduledAccountReminders.remove(tag);
    if (kIsWeb ||
        (notificationSink == null && !_localNotificationsInitialized)) {
      return;
    }
    try {
      await _sink.cancel(id: accountReminderNotificationId(tag), tag: tag);
    } catch (e) {
      debugPrint(
        '[NotificationService] Error cancelling card statement reminder ($tag): $e',
      );
    }
  }

  /// Synchronizes calm card statement-in (`statementDate + 1 day` @ 9 AM),
  /// card bill-due (`payByDate - 1 day` @ 9 AM), and bank top-up (`topUpDay` @
  /// 9 AM) local reminders for [viewerUserId] (`V3.5f` item 4).
  ///
  /// Cancels previously scheduled reminders when muted in Notification settings,
  /// turned off in Reminders settings (`LocalCheckinReminders` or individual
  /// [AccountReminderPreferences]), stopped, zero-amount, or already checked.
  Future<List<RenderedNotification>> syncAccountReminders({
    required Iterable<LocalAccount> accounts,
    Iterable<LocalStatementCheck> checks = const <LocalStatementCheck>[],
    Iterable<LocalExpense> expenses = const <LocalExpense>[],
    Iterable<LocalSubscription> subscriptions = const <LocalSubscription>[],
    Iterable<LocalCommitmentPayment> payments =
        const <LocalCommitmentPayment>[],
    Iterable<LocalSavingPlan> savingPlans = const <LocalSavingPlan>[],
    required String viewerUserId,
    String? partnerUserId,
    String? homeCreatorId,
    required DateTime now,
    Duration? timeZoneOffset,
    String? homeId,
    String homeName = 'Home',
    String? currencySymbol,
    AccountReminderPreferences? preferencesOverride,
    bool allowInferredDueDay = true,
  }) async {
    if (kIsWeb) return const <RenderedNotification>[];

    final gate = await _commitmentReminderGate(homeId: homeId);
    final acctPrefs =
        preferencesOverride ??
        await AccountReminderPreferences.load(pipeline.sharedPreferences);
    final resolvedSymbol = currencySymbol ?? getCurrencySymbol?.call() ?? '₹';

    final plans = evaluateAccountRemindersForViewer(
      accounts: accounts,
      checks: checks,
      expenses: expenses,
      subscriptions: subscriptions,
      payments: payments,
      savingPlans: savingPlans,
      now: now,
      viewerUserId: viewerUserId,
      partnerUserId: partnerUserId,
      homeCreatorId: homeCreatorId,
      remindersEnabled: gate.remindersEnabled,
      commitmentsNotificationsMuted: gate.muted,
      preferences: acctPrefs,
      allowInferredDueDay: allowInferredDueDay,
      onlyFutureFromNow: true,
      homeName: homeName,
      currencySymbol: resolvedSymbol,
      timeZoneOffset: timeZoneOffset,
    );

    final desiredTags = <String>{for (final p in plans) p.tag};
    final staleTags = _scheduledAccountReminders.keys
        .where((t) => !desiredTags.contains(t))
        .toList(growable: false);
    for (final tag in staleTags) {
      _scheduledAccountReminders.remove(tag);
      try {
        await _sink.cancel(id: accountReminderNotificationId(tag), tag: tag);
      } catch (_) {}
    }

    final scheduled = <RenderedNotification>[];
    for (final plan in plans) {
      final prev = _scheduledAccountReminders[plan.tag];
      if (prev != null &&
          prev.scheduledAt == plan.scheduledAt &&
          prev.body == plan.copy.body) {
        continue;
      }
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: plan.copy,
          scheduledAt: plan.scheduledAt,
          idOverride: plan.notificationId,
          tag: plan.tag,
          color: CoveTokens.light.accentFill,
          payload: plan.toPayloadMap(),
        );
        if (rendered != null) {
          _scheduledAccountReminders[plan.tag] = (
            scheduledAt: plan.scheduledAt,
            body: plan.copy.body,
          );
          scheduled.add(rendered);
        }
      } catch (e) {
        debugPrint(
          '[NotificationService] Error scheduling account reminder (${plan.tag}): $e',
        );
      }
    }
    return scheduled;
  }

  /// Synchronizes the calm Savings reminders for this phone (`V3.6f` item 4):
  /// SIP day for by-you SIPs, the auto-debit "1 day before", Update values on
  /// the chosen day and a goal reached on an auto-debit day. Cancels ones that
  /// no longer apply (put in, skipped, switched off, muted).
  Future<List<RenderedNotification>> syncSavingReminders({
    required Iterable<ResolvedSavingSip> sips,
    required Iterable<LocalCommitmentPayment> payments,
    required Iterable<LocalSavingEntry> entries,
    required Iterable<LocalSavingGoal> goals,
    Iterable<V3GoalMaths> goalMaths = const <V3GoalMaths>[],
    bool hasTypedKindsWithMoney = false,
    required CommitmentWhoPays viewerRole,
    required DateTime now,
    String? homeId,
    String homeName = 'Home',
    String? currencySymbol,
    SavingReminderPreferences? preferencesOverride,
  }) async {
    if (kIsWeb) return const <RenderedNotification>[];
    final gate = await _commitmentReminderGate(homeId: homeId);
    final prefs =
        preferencesOverride ??
        await SavingReminderPreferences.load(pipeline.sharedPreferences);
    final plans = evaluateSavingRemindersForViewer(
      sips: sips,
      payments: payments,
      entries: entries,
      goals: goals,
      goalMaths: goalMaths,
      hasTypedKindsWithMoney: hasTypedKindsWithMoney,
      now: now,
      viewerRole: viewerRole,
      preferences: prefs,
      remindersEnabled: gate.remindersEnabled,
      notificationsMuted: gate.muted,
      onlyFutureFromNow: true,
      homeName: homeName,
      homeId: homeId ?? '',
      currencySymbol: currencySymbol ?? getCurrencySymbol?.call() ?? '₹',
    );

    final desired = <String>{for (final p in plans) p.tag};
    final stale = _scheduledSavingReminders.keys
        .where(
          (t) =>
              !desired.contains(t) && !t.startsWith('cove_saving_sip_not_yet_'),
        )
        .toList(growable: false);
    for (final tag in stale) {
      _scheduledSavingReminders.remove(tag);
      try {
        await _sink.cancel(id: savingReminderNotificationId(tag), tag: tag);
      } catch (_) {}
    }

    final scheduled = <RenderedNotification>[];
    for (final plan in plans) {
      final prev = _scheduledSavingReminders[plan.tag];
      if (prev != null &&
          prev.scheduledAt == plan.scheduledAt &&
          prev.body == plan.copy.body) {
        continue;
      }
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: plan.copy,
          scheduledAt: plan.scheduledAt,
          idOverride: plan.notificationId,
          tag: plan.tag,
          color: CoveTokens.light.accentFill,
          payload: plan.toPayloadMap(),
        );
        if (rendered != null) {
          _scheduledSavingReminders[plan.tag] = (
            scheduledAt: plan.scheduledAt,
            body: plan.copy.body,
          );
          scheduled.add(rendered);
        }
      } catch (e) {
        debugPrint(
          '[NotificationService] Error scheduling saving reminder (${plan.tag}): $e',
        );
      }
    }
    return scheduled;
  }

  /// "Not yet" on Did you put it in (`V3.6f` item 1): one reminder at 9 AM the
  /// next day. Writes nothing. Respects the Savings switch and mute settings.
  Future<RenderedNotification?> scheduleSavingNotYetReminder({
    required V3ComingUpSipItem item,
    String? homeId,
    String homeName = 'Home',
    String? currencySymbol,
    DateTime? now,
  }) async {
    if (kIsWeb) return null;
    final effectiveNow = now ?? clock.now();
    final gate = await _commitmentReminderGate(homeId: homeId);
    if (gate.muted || !gate.remindersEnabled) return null;
    final copy = composeSavingSipNotYetReminder(
      amount: item.amount,
      targetName: savingItemTargetName(item),
      currencySymbol: currencySymbol ?? getCurrencySymbol?.call() ?? '₹',
      homeName: homeName,
      homeId: homeId ?? '',
      subscriptionId: item.sip.subscriptionId,
      dueOn: item.dueOn,
    );
    if (copy == null) return null;
    final tomorrow = DateTime(
      effectiveNow.year,
      effectiveNow.month,
      effectiveNow.day + 1,
      kSavingReminderHour,
    );
    final tag = savingSipNotYetReminderTag(item.sip.subscriptionId, item.dueOn);
    try {
      final rendered = await pipeline.scheduleLocalReminder(
        copy: copy,
        scheduledAt: tomorrow,
        idOverride: savingReminderNotificationId(tag),
        tag: tag,
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{
          'event_type': SavingReminderKind.sipNotYet.eventType,
          'subscription_id': item.sip.subscriptionId,
          'due_on': item.dueOn,
          if (item.goalId != null) 'goal_id': item.goalId,
        },
      );
      if (rendered != null) {
        _scheduledSavingReminders[tag] = (
          scheduledAt: tomorrow,
          body: copy.body,
        );
      }
      return rendered;
    } catch (e) {
      debugPrint('[NotificationService] Error scheduling not-yet reminder: $e');
      return null;
    }
  }

  /// Schedules a plan's reminder [minutesBefore] its [start] (`V3.7g`).
  /// Nothing when the time has passed or calendar notifications are muted.
  Future<RenderedNotification?> schedulePlanReminder({
    required String planId,
    required String title,
    required DateTime start,
    required int minutesBefore,
    required String startLabel,
    String homeId = '',
    DateTime? now,
  }) async {
    if (kIsWeb) return null;
    final at = start.subtract(Duration(minutes: minutesBefore));
    if (!at.isAfter(now ?? clock.now())) return null;
    final tag = 'plan_reminder:$planId';
    try {
      return await pipeline.scheduleLocalReminder(
        copy: composePlanReminder(
          title: title,
          minutesBefore: minutesBefore,
          startLabel: startLabel,
          homeId: homeId,
          planId: planId,
        ),
        scheduledAt: at.toLocal(),
        idOverride: tag.hashCode & 0x7fffffff,
        tag: tag,
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{'plan_id': planId},
      );
    } catch (e) {
      debugPrint('[NotificationService] Error scheduling plan reminder: $e');
      return null;
    }
  }

  /// The one partner-birthday reminder on this phone (V3.21i).
  static const String partnerBirthdayTag = 'partner_birthday_reminder';
  static const int partnerBirthdayId = 0x0B1D7A1;

  /// Schedules the partner's next birthday reminder (seven days before, at
  /// 9:00 or the end of quiet hours), or cancels it when [birthday] or
  /// [name] is missing. The Plans switch and the calendar mute hold it back
  /// in [NotificationPipeline.scheduleLocalReminder]. Rescheduled on every
  /// open, so it repeats each year. Returns what was scheduled.
  Future<({DateTime at, DateTime day})?> syncPartnerBirthdayReminder({
    required String? name,
    required DateTime? birthday,
    String homeId = '',
    DateTime? now,
  }) async {
    if (kIsWeb) return null;
    final who = name?.trim() ?? '';
    if (birthday == null || who.isEmpty) {
      await _cancelPartnerBirthdayIfScheduled();
      return null;
    }
    try {
      final next = nextBirthdayReminder(
        birthday: birthday,
        now: now ?? clock.now(),
        quiet: await QuietHours.load(),
      );
      if (next == null) return null;
      final day = next.day;
      final rendered = await pipeline.scheduleLocalReminder(
        copy: composePartnerBirthdayReminder(name: who, homeId: homeId),
        scheduledAt: next.at,
        idOverride: partnerBirthdayId,
        tag: partnerBirthdayTag,
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{
          'day':
              '${day.year.toString().padLeft(4, '0')}-'
              '${day.month.toString().padLeft(2, '0')}-'
              '${day.day.toString().padLeft(2, '0')}',
        },
      );
      // Held back (a switch or the Plans area off): no copy stays behind.
      if (rendered == null) {
        await _cancelPartnerBirthdayIfScheduled();
        return null;
      }
      await setPartnerBirthdayReminderOn(true);
      return next;
    } catch (_) {
      // Nothing about the birthday is logged.
      return null;
    }
  }

  /// Cancels the partner's birthday reminder (cleared, Leave, Delete
  /// everything).
  Future<void> cancelPartnerBirthdayReminder() async {
    if (kIsWeb) return;
    try {
      await _sink.cancel(id: partnerBirthdayId, tag: partnerBirthdayTag);
    } catch (_) {}
    await setPartnerBirthdayReminderOn(false);
  }

  Future<void> _cancelPartnerBirthdayIfScheduled() async {
    if (!await partnerBirthdayReminderOn()) return;
    await cancelPartnerBirthdayReminder();
  }

  final Map<String, ({DateTime scheduledAt, String body})>
  _scheduledRoutineReminders =
      <String, ({DateTime scheduledAt, String body})>{};

  /// Keeps this phone's routine reminders in step (`V3.7i`): schedules
  /// [plans] (the next reminder of each routine this phone's person gets)
  /// and cancels the reminder of every other id in [allRoutineEventIds].
  /// Muted calendar notifications are honoured by the pipeline.
  Future<void> syncRoutineReminders({
    required List<RoutineReminderPlan> plans,
    required Iterable<String> allRoutineEventIds,
    String homeId = '',
  }) async {
    if (kIsWeb) return;
    final desired = {for (final p in plans) p.tag: p};
    for (final id in allRoutineEventIds) {
      final tag = routineReminderTag(id);
      if (desired.containsKey(tag)) continue;
      final had = _scheduledRoutineReminders.remove(tag);
      if (had == null && _routineRemindersSynced) continue;
      try {
        await _sink.cancel(id: tag.hashCode & 0x7fffffff, tag: tag);
      } catch (_) {}
    }
    _routineRemindersSynced = true;
    for (final p in plans) {
      final copy = composeRoutineReminder(
        title: p.title,
        minutesBefore: p.minutesBefore,
        startLabel: p.startLabel,
        homeId: homeId,
        routineEventId: p.routineEventId,
      );
      final prev = _scheduledRoutineReminders[p.tag];
      if (prev != null && prev.scheduledAt == p.at && prev.body == copy.body) {
        continue;
      }
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: copy,
          scheduledAt: p.at.toLocal(),
          idOverride: p.tag.hashCode & 0x7fffffff,
          tag: p.tag,
          color: CoveTokens.light.accentFill,
          payload: <String, dynamic>{'routine_event_id': p.routineEventId},
        );
        if (rendered != null) {
          _scheduledRoutineReminders[p.tag] = (
            scheduledAt: p.at,
            body: copy.body,
          );
        }
      } catch (e) {
        debugPrint(
          '[NotificationService] Error scheduling routine reminder: $e',
        );
      }
    }
  }

  bool _routineRemindersSynced = false;

  /// Forgets which routine, bill and SIP reminders were scheduled, so the
  /// next sync passes each one through the switches and quiet hours again
  /// (`V3.20f`: a switch on Notifications or Reminders changed).
  void forgetScheduledReminders() {
    _scheduledRoutineReminders.clear();
    _routineRemindersSynced = false;
    _scheduledCommitmentReminders.clear();
    _scheduledSavingReminders.clear();
  }

  final Map<String, ({DateTime scheduledAt, String body})>
  _scheduledHabitReminders = <String, ({DateTime scheduledAt, String body})>{};
  bool _habitRemindersSynced = false;

  /// Keeps this phone's habit reminders in step (`V3.7l`): schedules [plans]
  /// and cancels the reminder of every other id in [allHabitIds].
  Future<void> syncHabitReminders({
    required List<HabitReminderPlan> plans,
    required Iterable<String> allHabitIds,
    String homeId = '',
  }) async {
    if (kIsWeb) return;
    final desired = {for (final p in plans) p.tag: p};
    for (final id in allHabitIds) {
      final tag = habitReminderTag(id);
      if (desired.containsKey(tag)) continue;
      final had = _scheduledHabitReminders.remove(tag);
      if (had == null && _habitRemindersSynced) continue;
      try {
        await _sink.cancel(id: tag.hashCode & 0x7fffffff, tag: tag);
      } catch (_) {}
    }
    _habitRemindersSynced = true;
    for (final p in plans) {
      final copy = composeHabitReminder(
        title: p.title,
        minutesBefore: p.minutesBefore,
        startLabel: p.startLabel,
        homeId: homeId,
        habitId: p.habitId,
      );
      final prev = _scheduledHabitReminders[p.tag];
      if (prev != null && prev.scheduledAt == p.at && prev.body == copy.body) {
        continue;
      }
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: copy,
          scheduledAt: p.at.toLocal(),
          idOverride: p.tag.hashCode & 0x7fffffff,
          tag: p.tag,
          color: CoveTokens.light.accentFill,
          payload: <String, dynamic>{'habit_id': p.habitId},
        );
        if (rendered != null) {
          _scheduledHabitReminders[p.tag] = (
            scheduledAt: p.at,
            body: copy.body,
          );
        }
      } catch (e) {
        debugPrint('[NotificationService] Error scheduling habit reminder: $e');
      }
    }
  }

  /// Schedules this phone's Mood check-in reminder at [at] (`V3.8e`),
  /// replacing the one before. Its words are fixed ("How was today?") and its
  /// tap payload is empty: no mood content ever reaches a notification.
  Future<RenderedNotification?> scheduleMoodReminder({
    required DateTime at,
    String homeId = '',
  }) async {
    if (kIsWeb) return null;
    try {
      return await pipeline.scheduleLocalReminder(
        copy: composeMoodReminder(homeId: homeId),
        scheduledAt: at.toLocal(),
        idOverride: kMoodReminderTag.hashCode & 0x7fffffff,
        tag: kMoodReminderTag,
        color: CoveTokens.light.accentFill,
        payload: const <String, dynamic>{'open': 'mood'},
      );
    } catch (_) {
      debugPrint('[NotificationService] Mood reminder not scheduled');
      return null;
    }
  }

  /// Cancels the Mood check-in reminder (`V3.8e`).
  Future<void> cancelMoodReminder() async {
    if (kIsWeb) return;
    try {
      await _sink.cancel(
        id: kMoodReminderTag.hashCode & 0x7fffffff,
        tag: kMoodReminderTag,
      );
    } catch (_) {}
  }

  /// SharedPreferences key: the paper reminder tags scheduled on this phone,
  /// so a reminder whose paper was deleted is cancelled even after a restart.
  static const String paperReminderTagsKey = 'v3_paper_reminder_tags';

  /// Holds exactly [plans] as this phone's paper reminders (`V3.8g` item 5):
  /// schedules each one (replacing any with the same tag) and cancels every
  /// earlier one that is no longer planned. Returns the tags now scheduled.
  Future<List<String>> syncPaperReminders(List<PaperReminderPlan> plans) async {
    if (kIsWeb) return const <String>[];
    final prefs = pipeline.sharedPreferences ?? await SharedPreferences.getInstance();
    final before = prefs.getStringList(paperReminderTagsKey) ?? const <String>[];
    final scheduled = <String>[];
    for (final plan in plans) {
      try {
        final rendered = await pipeline.scheduleLocalReminder(
          copy: plan.copy,
          scheduledAt: plan.scheduledAt,
          idOverride: plan.notificationId,
          tag: plan.tag,
          color: CoveTokens.light.accentFill,
          payload: plan.payload,
        );
        if (rendered != null) scheduled.add(plan.tag);
      } catch (_) {
        // No paper detail in a log line (rule 7).
        debugPrint('[NotificationService] A paper reminder was not scheduled');
      }
    }
    for (final tag in before.where((t) => !scheduled.contains(t))) {
      try {
        await _sink.cancel(id: tag.hashCode & 0x7fffffff, tag: tag);
      } catch (_) {}
    }
    await prefs.setStringList(paperReminderTagsKey, scheduled);
    return scheduled;
  }

  /// Cancels the SIP-day, "Not yet" and "1 day before" reminders for one
  /// instalment once it is put in or skipped.
  Future<void> cancelSavingRemindersForCycle({
    required String subscriptionId,
    required String dueOn,
  }) async {
    final tags = <String>[
      savingSipDueReminderTag(subscriptionId, dueOn),
      savingSipNotYetReminderTag(subscriptionId, dueOn),
      savingSipAdvanceReminderTag(subscriptionId, dueOn),
    ];
    for (final tag in tags) {
      _scheduledSavingReminders.remove(tag);
      if (kIsWeb ||
          (notificationSink == null && !_localNotificationsInitialized)) {
        continue;
      }
      try {
        await _sink.cancel(id: savingReminderNotificationId(tag), tag: tag);
      } catch (_) {}
    }
  }

  /// Schedules the calm 1st-of-the-month household report notification
  /// (`"<Month>'s report is ready. Ten minutes, both of you."`, `V3.3h` Part 4)
  /// through [NotificationPipeline.scheduleLocalReminder] (warm accent, no red).
  Future<RenderedNotification?> scheduleMonthReportReadyNotification({
    required String monthKey,
    required String monthName,
    required DateTime scheduledAt,
    String homeName = 'Home',
    String? homeId,
  }) async {
    final copy = composeMonthReportReadyNotification(
      monthName: monthName,
      homeName: homeName,
      homeId: homeId ?? '',
      monthKey: monthKey,
    );
    try {
      return await pipeline.scheduleLocalReminder(
        copy: copy,
        scheduledAt: scheduledAt,
        tag: 'cove_month_report_$monthKey',
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{
          'month_key': monthKey,
          'month_name': monthName,
        },
      );
    } catch (e) {
      debugPrint(
        '[NotificationService] Error scheduling month report reminder: $e',
      );
      return null;
    }
  }

  /// Schedules the calm payday `"Give it a job"` household notification
  /// (`"Payday! Give ₹1.56L a job."`, `V3.3h` Part 4) through
  /// [NotificationPipeline.scheduleLocalReminder] **only** when [hasGoals] is
  /// `true` and [unplannedAmount] is positive (warm accent, no red).
  Future<RenderedNotification?> schedulePaydayGiveItAJobNotification({
    required String monthKey,
    required double unplannedAmount,
    required bool hasGoals,
    required DateTime scheduledAt,
    String? currencySymbol,
    String homeName = 'Home',
    String? homeId,
    String? forMonthName,
  }) async {
    final resolvedSymbol = currencySymbol ?? getCurrencySymbol?.call() ?? '₹';
    final copy = composePaydayGiveItAJobNotification(
      unplannedAmount: unplannedAmount,
      hasGoals: hasGoals,
      currencySymbol: resolvedSymbol,
      homeName: homeName,
      homeId: homeId ?? '',
      monthKey: monthKey,
      forMonthName: forMonthName,
    );
    if (copy == null) return null;
    try {
      return await pipeline.scheduleLocalReminder(
        copy: copy,
        scheduledAt: scheduledAt,
        idOverride: paydayGiveItAJobNotificationId(monthKey),
        tag: paydayGiveItAJobNotificationTag(monthKey),
        color: CoveTokens.light.accentFill,
        payload: <String, dynamic>{
          'month_key': monthKey,
          'unplanned_amount': unplannedAmount,
          'has_goals': hasGoals,
        },
      );
    } catch (e) {
      debugPrint('[NotificationService] Error scheduling payday reminder: $e');
      return null;
    }
  }

  /// Cancels the payday `"Give it a job"` notification for [monthKey]
  /// (`V3.6i`: no goals left, or the pay already has a job).
  Future<void> cancelPaydayGiveItAJobNotification({
    required String monthKey,
  }) async {
    if (kIsWeb ||
        (notificationSink == null && !_localNotificationsInitialized)) {
      return;
    }
    try {
      await _sink.cancel(
        id: paydayGiveItAJobNotificationId(monthKey),
        tag: paydayGiveItAJobNotificationTag(monthKey),
      );
    } catch (e) {
      debugPrint('[NotificationService] Error cancelling payday reminder: $e');
    }
  }

  String? _lastTappedKey;
  DateTime? _lastTappedAt;

  /// Dispatches a deep link navigation action to open the appropriate module screen.
  void onNotificationTapped(CoveNotificationPayload payload) {
    final baseKey =
        payload.eventId ??
        '${payload.module.name}_${payload.eventType}_${payload.title}';
    final key = payload.actionId != null
        ? '${baseKey}_${payload.actionId}'
        : baseKey;
    final now = clock.now();
    if (_lastTappedKey == key &&
        _lastTappedAt != null &&
        now.difference(_lastTappedAt!) < const Duration(milliseconds: 1000)) {
      debugPrint(
        '[NotificationService] Ignoring duplicate notification tap within 1000ms for $key',
      );
      return;
    }
    _lastTappedKey = key;
    _lastTappedAt = now;

    debugPrint(
      '[NotificationService] onNotificationTapped for module: ${payload.module}, eventId: ${payload.eventId}',
    );
    _pendingNotificationPayload = payload;
    _pendingNavigationModule = payload.module;
    if (onNavigatePayload != null) {
      onNavigatePayload?.call(payload);
    } else {
      onNavigate?.call(payload.module);
    }
    if (!_navigationPayloadStreamController.isClosed) {
      _navigationPayloadStreamController.add(payload);
    }
    if (!_navigationStreamController.isClosed) {
      _navigationStreamController.add(payload.module);
    }
  }

  /// Cancels and clears all active notifications from the system notification shade.
  Future<void> cancelAllNotifications() async {
    if (kIsWeb || !_localNotificationsInitialized) return;
    try {
      await _localNotifications.cancelAll();
      debugPrint('[NotificationService] Cleared all system tray notifications');
    } catch (e) {
      debugPrint('[NotificationService] Error cancelling notifications: $e');
    }
  }

  /// Fetches local notification preferences from Drift database.
  Future<NotificationPreferences> getPreferences() async {
    if (appDatabase == null) return const NotificationPreferences();

    final row = await appDatabase!.getNotificationPreferences();
    if (row == null) return const NotificationPreferences();

    return NotificationPreferences(
      muteSubscriptions: row.muteSubscriptions,
      muteLists: row.muteLists,
      muteExpenses: row.muteExpenses,
      muteHabits: row.muteHabits,
      muteCalendar: row.muteCalendar,
    );
  }

  /// Updates local notification preferences in Drift database.
  Future<void> savePreferences(NotificationPreferences prefs) async {
    if (appDatabase == null) return;

    await appDatabase!.saveNotificationPreferences(
      muteSubscriptions: prefs.muteSubscriptions,
      muteLists: prefs.muteLists,
      muteExpenses: prefs.muteExpenses,
      muteHabits: prefs.muteHabits,
      muteCalendar: prefs.muteCalendar,
    );
  }

  /// Returns the default `user_devices.platform` value for the current target
  /// platform (`'android:data-v1'` on Android builds when local notifications
  /// are healthy, or `'android'` if local notifications failed to initialize).
  String defaultPlatformString() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        if (_localNotificationsInitFailed) {
          return androidLegacyPlatform;
        }
        return androidDataV1Platform;
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.macOS:
        return 'macos';
      default:
        return 'other';
    }
  }

  StreamSubscription? _fcmMessageSub;
  StreamSubscription? _fcmOpenSub;
  StreamSubscription? _fcmTokenSub;
  ReceivePort? _mainIsolateReceivePort;
  String? _registeredPortName;
  Future<void>? _pendingForwardedFuture;

  /// Waits for any in-flight message forwarded via [registerMainIsolatePort]
  /// to finish [handleIncomingMessage].
  Future<void> waitForForwardedMessage() =>
      _pendingForwardedFuture ?? Future<void>.value();

  /// Registers a [ReceivePort] with [IsolateNameServer] so that while the main
  /// isolate is alive, `_firebaseMessagingBackgroundHandler` forwards incoming
  /// message data here instead of touching SQLite.
  ///
  /// Acknowledges receipt immediately by sending `'received'` on `reply_port`
  /// before processing anything, then runs [handleIncomingMessage].
  void registerMainIsolatePort({String portName = mainIsolatePortName}) {
    if (!CoveIsolatePorts.supported) return; // V3.21m: no ports on web.
    unregisterMainIsolatePort(portName: portName);
    final receivePort = ReceivePort();
    _mainIsolateReceivePort = receivePort;
    _registeredPortName = portName;
    IsolateNameServer.removePortNameMapping(portName);
    IsolateNameServer.registerPortWithName(receivePort.sendPort, portName);
    receivePort.listen((dynamic rawMessage) async {
      if (rawMessage is! Map) return;
      final map = rawMessage.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final replyPort = map['reply_port'];
      if (replyPort is SendPort) {
        replyPort.send('received');
      }
      final rawData = map['data'];
      final data = rawData is Map
          ? rawData.map((k, v) => MapEntry(k.toString(), v))
          : <String, dynamic>{};
      final hasNotificationBlock = map['has_notification_block'] == true;
      final future = handleIncomingMessage(
        data,
        hasNotificationBlock: hasNotificationBlock,
      );
      _pendingForwardedFuture = future.then<void>((_) {}, onError: (_) {});
      try {
        await future;
      } catch (_) {}
    });
  }

  /// Unregisters the main-isolate [ReceivePort] from [IsolateNameServer].
  void unregisterMainIsolatePort({String? portName}) {
    if (!CoveIsolatePorts.supported) return; // V3.21m: no ports on web.
    final targetName = portName ?? _registeredPortName ?? mainIsolatePortName;
    if (_mainIsolateReceivePort != null) {
      _mainIsolateReceivePort!.close();
      _mainIsolateReceivePort = null;
      _registeredPortName = null;
      IsolateNameServer.removePortNameMapping(targetName);
    }
  }

  /// Initializes FCM listeners for foreground messages, background taps, and token refresh.
  /// Gracefully catches errors when Firebase is not initialized or platform is unsupported.
  Future<void> initializeFcm({String? fallbackToken}) async {
    registerMainIsolatePort();
    try {
      final fcm = FirebaseMessaging.instance;

      // 1. Immediately attach listeners for background taps and foreground messages
      _fcmOpenSub?.cancel();
      _fcmOpenSub = FirebaseMessaging.onMessageOpenedApp.listen((
        RemoteMessage message,
      ) {
        debugPrint(
          '[NotificationService] onMessageOpenedApp received data: ${message.data}',
        );
        final payload = CoveNotificationPayload.fromMap(message.data);
        onNotificationTapped(payload);
      });

      _fcmMessageSub?.cancel();
      _fcmMessageSub = FirebaseMessaging.onMessage.listen((
        RemoteMessage message,
      ) {
        debugPrint(
          '[NotificationService] onMessage received in foreground: ${message.data}',
        );
        handleIncomingMessage(
          message.data,
          hasNotificationBlock: message.notification != null,
        );
      });

      // 2. Check if a notification launched the app from a terminated state
      final initialMessage = await fcm.getInitialMessage();
      if (initialMessage != null) {
        debugPrint(
          '[NotificationService] getInitialMessage found: ${initialMessage.data}',
        );
        final payload = CoveNotificationPayload.fromMap(initialMessage.data);
        onNotificationTapped(payload);
      }

      // 3. Request permissions and register token in background without blocking
      unawaited(() async {
        try {
          await fcm.requestPermission(alert: true, badge: true, sound: true);

          final token = fallbackToken ?? await fcm.getToken();
          if (token != null) {
            await registerDeviceToken(token);
          }

          _fcmTokenSub?.cancel();
          _fcmTokenSub = fcm.onTokenRefresh.listen((newToken) {
            registerDeviceToken(newToken);
          });
        } catch (e) {
          debugPrint(
            '[NotificationService] FCM token registration/permission error: $e',
          );
        }
      }());
    } catch (e) {
      debugPrint(
        '[NotificationService] FCM initialization skipped or unavailable: $e',
      );
      if (fallbackToken != null) {
        unawaited(registerDeviceToken(fallbackToken));
      }
    }
  }

  void dispose() {
    unregisterMainIsolatePort();
    _fcmMessageSub?.cancel();
    _fcmOpenSub?.cancel();
    _fcmTokenSub?.cancel();
    _notificationStreamController.close();
    _navigationStreamController.close();
    _navigationPayloadStreamController.close();
  }
}

/// Tag of the payday `"Give it a job"` notification for [monthKey].
String paydayGiveItAJobNotificationTag(String monthKey) =>
    'cove_payday_job_$monthKey';

/// Stable id of the payday `"Give it a job"` notification for [monthKey], kept
/// apart from the month report's id (both copies use the month as event id).
int paydayGiveItAJobNotificationId(String monthKey) =>
    paydayGiveItAJobNotificationTag(monthKey).hashCode & 0x7fffffff;
