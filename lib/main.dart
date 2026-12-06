import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async' show unawaited;
import 'dart:ui' show IsolateNameServer;

import 'package:drift/drift.dart' as drift;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/theme/cove_font_licenses.dart';
import 'core/theme/cove_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/widgets.dart';
import 'package:intl/intl.dart';
import 'features/app_shell.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_gate.dart';
import 'features/backup/drive_backup_controller.dart';
import 'features/home/create_home_screen.dart';
import 'features/home/join_home_screen.dart';
import 'features/home/onboarding_choice_screen.dart';
import 'features/activity/activity_models.dart';
import 'features/activity/activity_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/today/today_screen.dart';
import 'features/expenses/expenses_screen.dart';
import 'features/habits/habits_screen.dart';
import 'features/lists/lists_screen.dart';
import 'features/notifications/notification_controller.dart';
import 'features/notifications/notification_service.dart';
import 'features/profile/home_metadata_controller.dart';
import 'features/profile/preferences_controller.dart';
import 'features/profile/profile_screen.dart';
import 'features/profile/user_profile_controller.dart';
import 'features/subscriptions/subscriptions_screen.dart';
import 'features/widgets/cove_slip_widget.dart';
import 'features/widgets/cove_widget_tick_service.dart';
import 'firebase_options.dart';
import 'v3/launch/v3_launch.dart';
import 'v3/launch/v3_launch_handoff.dart';
import 'sync/db/app_database.dart';
import 'sync/key_management/pairing_crypto.dart';
import 'sync/pending_delete_service.dart';
import 'sync/providers/active_home_provider.dart';
import 'sync/providers/cove_sync_providers.dart';
import 'v3/shell/v3_shell.dart' show V3NavHost, v3NavHostControllerProvider;
import 'v3/joining/invite_link_inbox.dart';
import 'v3/joining/v3_invite_link_screens.dart' show V3WebInviteGate;
import 'v3/shell/v3_shell_flag.dart';
import 'v3/more/mood/mood_providers.dart' show tidyMoodFiles, v3MoodFileVaultProvider;

const String _kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://dklecfmiccevnkhxnwmo.supabase.co',
);
const String _kSupabaseKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_ZyWIEhlCfe_GkrpnK0T3EQ_YqYW0_Jw',
  ),
);

Future<void> _ensureSupabaseInitialized() async {
  if (_kSupabaseUrl.isEmpty || _kSupabaseKey.isEmpty) return;
  try {
    Supabase.instance.client;
    return;
  } catch (_) {}
  try {
    await Supabase.initialize(
      url: _kSupabaseUrl,
      // ignore: deprecated_member_use
      anonKey: _kSupabaseKey,
    );
  } catch (e) {
    debugPrint('Supabase initialization failed: $e');
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  PendingDeleteService.markAsBackgroundIsolate();
  try {
    WidgetsFlutterBinding.ensureInitialized();
    // Rule 4: While old messages carrying a notification block are still arriving,
    // Android renders them itself; do not show a second copy.
    if (message.notification != null) {
      return;
    }
    Future<void> ensureBackgroundServicesInitialized() async {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (_) {}
      await _ensureSupabaseInitialized();

  try {
    await PairingCrypto.ensureInitialized();
  } catch (e) {
    debugPrint('Sodium initialization failed: $e');
  }
    }

    // If no main isolate port is registered, initialize Firebase and Supabase
    // upfront. If a port is registered, handleBackgroundRemoteMessage waits up
    // to 1 second for 'received'; only if the mapping is stale does it call
    // onStalePortFallback and continue down the read-only path.
    if (IsolateNameServer.lookupPortByName(
          NotificationService.mainIsolatePortName,
        ) ==
        null) {
      await ensureBackgroundServicesInitialized();
    }
    await NotificationService.handleBackgroundRemoteMessage(
      message,
      onStalePortFallback: ensureBackgroundServicesInitialized,
    );
  } catch (e) {
    debugPrint('[FCM] Background message handler error: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerCoveFontLicenses();
  // V3.10h: the web build at /join#<token> shows the invite landing page.
  if (kIsWeb) WebInviteLaunch.capture(Uri.base);

  // Strictly lock app to portrait orientation and enable edge-to-edge system chrome
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  await _ensureSupabaseInitialized();

  try {
    await PairingCrypto.ensureInitialized();
  } catch (e) {
    debugPrint('Sodium initialization failed: $e');
  }

  try {
    final prefs = await SharedPreferences.getInstance();
    final prefCurrency = prefs.getString('cove_preferred_currency');
    if (prefCurrency != null && prefCurrency.isNotEmpty) {
      CurrencyNotifier.cachedInitialCurrency = prefCurrency;
    }
    final prefName = prefs.getString('cove_user_display_name');
    if (prefName != null && prefName.isNotEmpty) {
      UserProfileNotifier.cachedDisplayName = prefName;
    }
    final prefAvatar = prefs.getString('cove_user_avatar_url');
    if (prefAvatar != null && prefAvatar.isNotEmpty) {
      UserProfileNotifier.cachedAvatarUrl = prefAvatar;
    }
    final prefInitials = prefs.getBool('cove_user_use_initials');
    if (prefInitials != null) {
      UserProfileNotifier.cachedUseInitials = prefInitials;
    }
    final prefAgainKind = AddAgainPreferenceNotifier.parseSupportedKind(
      prefs.getString(AddAgainPreferenceNotifier.kindPreferenceKey),
    );
    final prefAgainId =
        prefs.getString(AddAgainPreferenceNotifier.idPreferenceKey);
    if (prefAgainKind != null &&
        prefAgainId != null &&
        prefAgainId.isNotEmpty) {
      AddAgainPreferenceNotifier.cachedInitialAgain = AddAgainPreference(
        kind: prefAgainKind,
        id: prefAgainId,
      );
    }
    final prefSlipListId = prefs.getString(SlipSelectedListIdNotifier.prefKey);
    if (prefSlipListId != null && prefSlipListId.isNotEmpty) {
      SlipSelectedListIdNotifier.cachedInitialListId = prefSlipListId;
    }
    V3ShellFlagNotifier.useRuntimeBuildDefault = true;
    V3ShellFlagNotifier.cachedInitialValue =
        prefs.getBool(V3ShellFlagNotifier.prefKey);
  } catch (e) {
    debugPrint('Failed to preload preferences: $e');
  }

  final container = ProviderContainer();
  final notifService = container.read(notificationServiceProvider);
  notifService.registerMainIsolatePort();
  unawaited(notifService.initializeLocalNotifications());
  final widgetTickService = container.read(coveWidgetTickServiceProvider);
  widgetTickService.registerMainIsolatePort();
  unawaited(widgetTickService.replayUnappliedIntentsOnAppStart());
  unawaited(
    container.read(pendingDeleteServiceProvider).flushExpiredOnAppStart(),
  );
  // V3.9e: no decrypted Mood scratch file outlives a run; plain Mood files
  // left from before are sealed (retried each start until done).
  unawaited(tidyMoodFiles(
    container.read(v3MoodFileVaultProvider),
    container.read(appDatabaseProvider),
  ));

  // V3.12d: a cold open plays the launch (v3 flag on only; off in tests).
  V3Launch.enabled = true;

  // V3.10h: invite links (cove://join#<token>) on phones.
  if (!kIsWeb) listenForInviteLinks(container);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const CoveApp(),
    ),
  );
}

class CoveApp extends ConsumerWidget {
  final Widget? homeOverride;

  const CoveApp({super.key, this.homeOverride});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isV3Shell = ref.watch(v3ShellProvider);
    final navHost = ref.watch(v3NavHostControllerProvider);
    final urlTheme = Uri.base.queryParameters['theme'];
    final effectiveTheme = isV3Shell
        ? ThemeMode.light
        : (urlTheme == 'light'
            ? ThemeMode.light
            : (urlTheme == 'dark' ? ThemeMode.dark : themeMode));

    final isShowcase = Uri.base.queryParameters['showcase'] == 'true';
    final preview = Uri.base.queryParameters['preview'];

    Widget resolveScreen() {
      if (homeOverride != null) return homeOverride!;
      if (isShowcase) return const ComponentShowcaseScreen();
      switch (preview) {
        case 'splash':
          return const CoveSplashScreen();
        case 'onboarding':
          return const OnboardingChoiceScreen();
        case 'create_home':
          return const CreateHomeScreen();
        case 'join_home':
          return const JoinHomeScreen(initialShowManualInput: true);
        case 'app_shell':
          return const AppShell();
        case 'subscriptions':
          return const _SubscriptionsPreviewScaffold();
        case 'lists':
          return const _ListsPreviewScaffold();
        case 'expenses':
          return const _ExpensesPreviewScaffold();
        case 'habits':
          return const _HabitsPreviewScaffold();
        case 'calendar':
          return const _CalendarPreviewScaffold();
        case 'activity':
          return const _ActivityPreviewScaffold();
        case 'dashboard':
        case 'today':
        case 'home':
          return const TodayScreen();
        case 'notifications':
        case 'profile':
        case 'settings':
          return const _ProfilePreviewScaffold();
        default:
          final webInvite = kIsWeb ? WebInviteLaunch.current : null;
          if (webInvite != null) {
            return V3WebInviteGate(
              token: webInvite.token,
              child: const AuthGate(),
            );
          }
          return const AuthGate();
      }
    }

    return MaterialApp(
      title: 'Cove',
      debugShowCheckedModeBanner: false,
      theme: CoveTheme.lightTheme,
      darkTheme: CoveTheme.darkTheme,
      themeMode: effectiveTheme,
      // V3.10a: one bottom bar. The host sees every route and draws the bar
      // above the Navigator while one bar page slides over another.
      navigatorObservers: [navHost],
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: CoveTheme.overlayStyleFor(Theme.of(context).brightness),
        // V3.12d: the launch sits above the Navigator and the bar, so it
        // plays once per process and never on a Navigator rebuild.
        // V3.12e: the exit is the flight into the Home header.
        child: V3LaunchGate(
          exit: const V3LaunchHomeExit(),
          child: V3NavHost(
            controller: navHost,
            // A first page that is not Home rises in as one.
            child: V3LaunchRise.page(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
      home: resolveScreen(),
    );
  }
}

class ComponentShowcaseScreen extends ConsumerStatefulWidget {
  const ComponentShowcaseScreen({super.key});

  @override
  ConsumerState<ComponentShowcaseScreen> createState() =>
      _ComponentShowcaseScreenState();
}

class _ComponentShowcaseScreenState
    extends ConsumerState<ComponentShowcaseScreen> {
  int _selectedTab = 0;
  bool _item1Checked = false;
  bool _item2Checked = true;
  bool _notificationsEnabled = true;
  bool _backupEnabled = false;
  final TextEditingController _inputController = TextEditingController();

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final isDark = context.isDark;
    final currency = ref.watch(currencyPreferenceProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Cove',
          style: typography.headline.copyWith(fontSize: 22),
        ),
        actions: [
          Row(
            children: [
              Text(
                isDark ? 'Dark' : 'Light',
                style: typography.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.cv.accentText,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Toggle Theme',
                icon: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  size: 20,
                  color: colors.textPrimary,
                ),
                onPressed: () {
                  ref.read(themeModeProvider.notifier).toggleTheme();
                },
              ),
              const SizedBox(width: 12),
            ],
          ),
        ],
      ),
      bottomNavigationBar: const CoveFloatingBar(
        state: CoveFloatingBarState.rest(selectedId: 'home'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            children: [
              // Intro Card / Header
              Text(
                'Shared Home OS',
                style: typography.caption.copyWith(
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                  color: context.cv.accentText,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Foundational Design System',
                style: typography.headline,
              ),
              const SizedBox(height: 8),
              Text(
                'Editorial, quiet, and grounded. Built for two people sharing a home.',
                style: typography.bodyRegular.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: 28),

              // Section 1: Two-Tick Delivery-Status Indicator
              _buildSectionHeader(
                title: 'Two-Tick Delivery Indicator',
                subtitle:
                    'Understated muted checks. Strictly two states: saved locally & synced to partner.',
              ),
              const SizedBox(height: 12),
              CoveCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        const CoveSyncTick(
                          status: CoveSyncStatus.savedLocally,
                          size: 16,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'One Tick: Saved locally on this device',
                            style: typography.bodyMedium,
                          ),
                        ),
                        Text(
                          '1 tick',
                          style: typography.caption,
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Divider(color: colors.borderHairline, height: 1),
                    ),
                    Row(
                      children: [
                        const CoveSyncTick(
                          status: CoveSyncStatus.syncedToPartner,
                          size: 16,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Two Ticks: Synced to partner\'s device',
                            style: typography.bodyMedium,
                          ),
                        ),
                        Text(
                          '2 ticks',
                          style: typography.caption,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Section 2: Typography & Large-Number Presence
              _buildSectionHeader(
                title: 'Typography & Large Numbers',
                subtitle:
                    'Bodoni Moda for totals & headlines. General Sans for functional UI copy.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: CoveCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SUBSCRIPTIONS', style: typography.caption),
                          const SizedBox(height: 6),
                          Text('${currency.symbol}184', style: typography.largeNumber),
                          const SizedBox(height: 2),
                          Text('/month shared', style: typography.caption),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: CoveCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MORNING WALK', style: typography.caption),
                          const SizedBox(height: 8),
                          const CoveStreakIndicator(count: 14, label: 'days'),
                          const SizedBox(height: 6),
                          Text('Active joint habit', style: typography.caption),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Section 3: Tab Row & Shared Lists
              _buildSectionHeader(
                title: 'Tab Row & Shared Lists',
                subtitle:
                    'Active tab 2px underline. Grouped rows with 1px hairlines & 5px rounded checkboxes.',
              ),
              const SizedBox(height: 12),
              CoveTabRow(
                tabs: const ['Groceries', 'Home Supplies', 'Packing', 'Wishlist'],
                selectedIndex: _selectedTab,
                onTabSelected: (index) => setState(() => _selectedTab = index),
              ),
              const SizedBox(height: 14),
              CoveGroupedCard(
                children: [
                  CoveChecklistRow(
                    value: _item1Checked,
                    onChanged: (val) => setState(() => _item1Checked = val),
                    title: 'Oat milk (unsweetened)',
                    subtitle: 'Added by Sarah',
                    trailing: const CoveSyncTick(
                      status: CoveSyncStatus.syncedToPartner,
                    ),
                  ),
                  CoveChecklistRow(
                    value: _item2Checked,
                    onChanged: (val) => setState(() => _item2Checked = val),
                    title: 'Sourdough bread',
                    subtitle: 'Added by Alex',
                    trailing: const CoveSyncTick(
                      status: CoveSyncStatus.syncedToPartner,
                    ),
                  ),
                  CoveChecklistRow(
                    value: false,
                    onChanged: (val) {},
                    title: 'Fresh rosemary & garlic',
                    subtitle: 'Saved just now',
                    trailing: const CoveSyncTick(
                      status: CoveSyncStatus.savedLocally,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CovePillInput(
                controller: _inputController,
                hintText: 'Add an item to ${_selectedTab == 0 ? "Groceries" : "List"}…',
                prefixIcon: Icon(
                  Icons.add,
                  size: 18,
                  color: colors.textMuted,
                ),
                suffix: Icon(
                  Icons.arrow_upward_rounded,
                  size: 18,
                  color: colors.accentPrimary,
                ),
              ),
              const SizedBox(height: 28),

              // Section 4: Pill Buttons & Toggles
              _buildSectionHeader(
                title: 'Pill Buttons & Toggles',
                subtitle:
                    '999px capsule radius. Champagne-filled on-state & outline off-state.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: CovePillButton(
                      label: 'Sign In with Google',
                      onPressed: () {},
                      icon: const Icon(Icons.login, size: 16),
                      isFullWidth: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CovePillButton(
                      label: 'Pair Partner',
                      variant: CoveButtonVariant.secondary,
                      onPressed: () {},
                      icon: const Icon(Icons.qr_code_2_outlined, size: 16),
                      isFullWidth: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CoveGroupedCard(
                children: [
                  CoveGroupedRow(
                    title: Text('Push Notifications', style: typography.bodyMedium),
                    subtitle: Text(
                      'Alert when partner updates an item',
                      style: typography.caption,
                    ),
                    trailing: CoveToggleSwitch(
                      value: _notificationsEnabled,
                      onChanged: (v) =>
                          setState(() => _notificationsEnabled = v),
                    ),
                  ),
                  CoveGroupedRow(
                    title: Text('Google Drive Backup', style: typography.bodyMedium),
                    subtitle: Text(
                      'Auto-snapshot encrypted SQLite db',
                      style: typography.caption,
                    ),
                    trailing: CoveToggleSwitch(
                      value: _backupEnabled,
                      onChanged: (v) => setState(() => _backupEnabled = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Section 5: Activity Log Row
              _buildSectionHeader(
                title: 'Activity Feed Row',
                subtitle:
                    'Quiet chronological log of household actions without notification noise.',
              ),
              const SizedBox(height: 12),
              CoveGroupedCard(
                children: [
                  const CoveActivityRow(
                    authorName: 'Sarah',
                    actionText: 'checked off Oat milk',
                    timestamp: '4m ago',
                    syncStatus: CoveSyncStatus.syncedToPartner,
                  ),
                  CoveActivityRow(
                    authorName: 'Alex',
                    actionText: 'logged ${currency.symbol}42 for Farmer\'s Market',
                    timestamp: '1h ago',
                    syncStatus: CoveSyncStatus.syncedToPartner,
                  ),
                  const CoveActivityRow(
                    authorName: 'Sarah',
                    actionText: 'renewed Spotify Duo subscription',
                    timestamp: 'Yesterday',
                    syncStatus: CoveSyncStatus.syncedToPartner,
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Section 6: Empty & Loading States
              _buildSectionHeader(
                title: 'States: Empty & Loading',
                subtitle:
                    'Calm, spacious placeholders with serene, non-intrusive loading spinners.',
              ),
              const SizedBox(height: 12),
              CoveCard(
                child: const CoveEmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'All caught up',
                  description:
                      'No pending household errands or grocery items. Enjoy your evening together.',
                ),
              ),
              const SizedBox(height: 14),
              const CoveLoading(
                message: 'Syncing with partner\'s device…',
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
  }) {
    final typography = context.typography;
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: typography.title.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: typography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }
}

class _SubscriptionsPreviewScaffold extends ConsumerStatefulWidget {
  const _SubscriptionsPreviewScaffold();

  @override
  ConsumerState<_SubscriptionsPreviewScaffold> createState() =>
      _SubscriptionsPreviewScaffoldState();
}

class _SubscriptionsPreviewScaffoldState
    extends ConsumerState<_SubscriptionsPreviewScaffold> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final db = ref.read(appDatabaseProvider);
      // Ensure demo user & home exist
      ref.read(authProvider.notifier).signInWithDemoUser('Alex');
      final activeHomeNotifier = ref.read(activeHomeIdProvider.notifier);
      activeHomeNotifier.setActiveHome('demo_home');

      final existingHomes = await (db.select(db.localHomes)..where((t) => t.id.equals('demo_home'))).get();
      if (existingHomes.isEmpty) {
        await db.into(db.localHomes).insert(
              LocalHomesCompanion.insert(
                id: 'demo_home',
                name: 'Our Sanctuary',
                createdAt: DateTime.now(),
                createdBy: 'demo-user-alex',
              ),
            );
      }

      final existingSubs = await (db.select(db.localSubscriptions)..where((t) => t.homeId.equals('demo_home'))).get();
      if (existingSubs.isEmpty) {
        final now = DateTime.now();
        await db.into(db.localSubscriptions).insert(
              LocalSubscriptionsCompanion.insert(
                id: 'sub_1',
                homeId: 'demo_home',
                name: 'Spotify Family',
                amount: 19.99,
                billingCycle: const drift.Value('monthly'),
                nextBillingDate: now.add(const Duration(days: 3)),
                category: const drift.Value('streaming'),
                isActive: const drift.Value(true),
                isPrivate: const drift.Value(false),
                createdBy: const drift.Value('demo-user-alex'),
                createdAt: now,
              ),
            );
        await db.into(db.localSubscriptions).insert(
              LocalSubscriptionsCompanion.insert(
                id: 'sub_2',
                homeId: 'demo_home',
                name: '1Password Families',
                amount: 59.88,
                billingCycle: const drift.Value('annual'),
                nextBillingDate: now.add(const Duration(days: 6)),
                category: const drift.Value('software'),
                isActive: const drift.Value(true),
                isPrivate: const drift.Value(false),
                createdBy: const drift.Value('demo-user-alex'),
                createdAt: now,
              ),
            );
        await db.into(db.localSubscriptions).insert(
              LocalSubscriptionsCompanion.insert(
                id: 'sub_3',
                homeId: 'demo_home',
                name: 'Fiber Internet',
                amount: 80.00,
                billingCycle: const drift.Value('monthly'),
                nextBillingDate: now.add(const Duration(days: 18)),
                category: const drift.Value('utilities'),
                isActive: const drift.Value(true),
                isPrivate: const drift.Value(false),
                createdBy: const drift.Value('demo-user-alex'),
                createdAt: now,
              ),
            );
        await db.into(db.localSubscriptions).insert(
              LocalSubscriptionsCompanion.insert(
                id: 'sub_4',
                homeId: 'demo_home',
                name: 'Kindle Unlimited (Private)',
                amount: 11.99,
                billingCycle: const drift.Value('monthly'),
                nextBillingDate: now.add(const Duration(days: 12)),
                category: const drift.Value('news'),
                isActive: const drift.Value(true),
                isPrivate: const drift.Value(true),
                createdBy: const drift.Value('demo-user-alex'),
                createdAt: now,
              ),
            );
        await db.into(db.localSubscriptions).insert(
              LocalSubscriptionsCompanion.insert(
                id: 'sub_5',
                homeId: 'demo_home',
                name: 'NYT Games',
                amount: 4.00,
                billingCycle: const drift.Value('monthly'),
                nextBillingDate: now.add(const Duration(days: 20)),
                category: const drift.Value('news'),
                isActive: const drift.Value(false),
                isPrivate: const drift.Value(false),
                createdBy: const drift.Value('demo-user-alex'),
                createdAt: now,
              ),
            );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sampleSubs = [
      LocalSubscription(
        id: 'sub_1',
        homeId: 'demo_home',
        name: 'Spotify Family',
        amount: 19.99,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: now.add(const Duration(days: 3)),
        category: 'streaming',
        isActive: true,
        isPrivate: false,
        createdBy: 'demo-user-alex',
        createdAt: now,
      ),
      LocalSubscription(
        id: 'sub_2',
        homeId: 'demo_home',
        name: '1Password Families',
        amount: 59.88,
        currency: 'USD',
        billingCycle: 'annual',
        nextBillingDate: now.add(const Duration(days: 6)),
        category: 'software',
        isActive: true,
        isPrivate: false,
        createdBy: 'demo-user-alex',
        createdAt: now,
      ),
      LocalSubscription(
        id: 'sub_3',
        homeId: 'demo_home',
        name: 'Fiber Internet',
        amount: 80.00,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: now.add(const Duration(days: 18)),
        category: 'utilities',
        isActive: true,
        isPrivate: false,
        createdBy: 'demo-user-alex',
        createdAt: now,
      ),
      LocalSubscription(
        id: 'sub_4',
        homeId: 'demo_home',
        name: 'Kindle Unlimited',
        amount: 11.99,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: now.add(const Duration(days: 12)),
        category: 'news',
        isActive: true,
        isPrivate: true,
        createdBy: 'demo-user-alex',
        createdAt: now,
      ),
      LocalSubscription(
        id: 'sub_5',
        homeId: 'demo_home',
        name: 'NYT Games',
        amount: 4.00,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: now.add(const Duration(days: 20)),
        category: 'news',
        isActive: false,
        isPrivate: false,
        createdBy: 'demo-user-alex',
        createdAt: now,
      ),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SubscriptionsScreen(initialSubscriptions: sampleSubs),
        ),
      ),
    );
  }
}

class _ListsPreviewScaffold extends StatelessWidget {
  const _ListsPreviewScaffold();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sampleLists = [
      LocalList(
        id: 'list_grocery',
        homeId: 'demo_home',
        name: 'Grocery',
        isArchived: false,
        createdAt: now,
        createdBy: 'demo-user-alex',
      ),
      LocalList(
        id: 'list_travel',
        homeId: 'demo_home',
        name: 'Travel',
        isArchived: false,
        createdAt: now,
        createdBy: 'demo-user-alex',
      ),
      LocalList(
        id: 'list_planning',
        homeId: 'demo_home',
        name: 'Planning',
        isArchived: false,
        createdAt: now,
        createdBy: 'demo-user-alex',
      ),
    ];

    final sampleItems = [
      LocalListItem(
        id: 'item_1',
        homeId: 'demo_home',
        listId: 'list_grocery',
        title: 'Oat milk (barista blend)',
        isCompleted: false,
        createdBy: 'demo-user-alex',
        createdAt: now.subtract(const Duration(minutes: 42)),
      ),
      LocalListItem(
        id: 'item_2',
        homeId: 'demo_home',
        listId: 'list_grocery',
        title: 'Fresh rosemary & thyme',
        isCompleted: false,
        createdBy: 'partner-user-sarah',
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      LocalListItem(
        id: 'item_3',
        homeId: 'demo_home',
        listId: 'list_grocery',
        title: 'Sourdough loaf (Tartine)',
        isCompleted: false,
        createdBy: 'demo-user-alex',
        createdAt: now.subtract(const Duration(hours: 5)),
      ),
      LocalListItem(
        id: 'item_4',
        homeId: 'demo_home',
        listId: 'list_grocery',
        title: 'Greek whole milk yogurt',
        isCompleted: true,
        createdBy: 'partner-user-sarah',
        createdAt: now.subtract(const Duration(days: 1)),
        completedAt: now.subtract(const Duration(hours: 1)),
        completedBy: 'demo-user-alex',
      ),
      LocalListItem(
        id: 'item_5',
        homeId: 'demo_home',
        listId: 'list_grocery',
        title: 'Organic olive oil',
        isCompleted: true,
        createdBy: 'demo-user-alex',
        createdAt: now.subtract(const Duration(days: 2)),
        completedAt: now.subtract(const Duration(hours: 4)),
        completedBy: 'partner-user-sarah',
      ),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListsScreen(
            initialLists: sampleLists,
            initialItems: sampleItems,
          ),
        ),
      ),
    );
  }
}

class _ExpensesPreviewScaffold extends StatelessWidget {
  const _ExpensesPreviewScaffold();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sampleExpenses = [
      LocalExpense(
        id: 'exp_1',
        homeId: 'demo_home',
        title: 'Farmers Market Produce',
        amount: 54.80,
        currency: 'USD',
        paidBy: 'demo-user-alex',
        splitRatio: 0.5,
        expenseDate: now.subtract(const Duration(hours: 4)),
        category: 'Groceries',
        createdAt: now.subtract(const Duration(hours: 4)),
        isTransfer: false,
      ),
      LocalExpense(
        id: 'exp_2',
        homeId: 'demo_home',
        title: 'Home Depot Hardware & Supplies',
        amount: 86.10,
        currency: 'USD',
        paidBy: 'partner-user-sarah',
        splitRatio: 0.5,
        expenseDate: now.subtract(const Duration(days: 2)),
        category: 'Home & Utilities',
        createdAt: now.subtract(const Duration(days: 2)),
        isTransfer: false,
      ),
      LocalExpense(
        id: 'exp_3',
        homeId: 'demo_home',
        title: 'Osteria Mozza Dinner',
        amount: 142.50,
        currency: 'USD',
        paidBy: 'demo-user-alex',
        splitRatio: 0.5,
        expenseDate: now.subtract(const Duration(days: 5)),
        category: 'Dining Out',
        createdAt: now.subtract(const Duration(days: 5)),
        isTransfer: false,
      ),
      LocalExpense(
        id: 'exp_4',
        homeId: 'demo_home',
        title: 'Japanese Ceramic Planter',
        amount: 65.00,
        currency: 'USD',
        paidBy: 'demo-user-alex',
        splitRatio: 0.0, // partnerCanSee
        expenseDate: now.subtract(const Duration(days: 7)),
        category: 'Shopping',
        createdAt: now.subtract(const Duration(days: 7)),
        isTransfer: false,
      ),
      LocalExpense(
        id: 'exp_5',
        homeId: 'demo_home',
        title: 'Boutique Fragrance (Surprise)',
        amount: 110.00,
        currency: 'USD',
        paidBy: 'demo-user-alex',
        splitRatio: -1.0, // privateToMe
        expenseDate: now.subtract(const Duration(days: 10)),
        category: 'Personal Care',
        createdAt: now.subtract(const Duration(days: 10)),
        isTransfer: false,
      ),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ExpensesScreen(initialExpenses: sampleExpenses),
        ),
      ),
    );
  }
}

class _HabitsPreviewScaffold extends StatelessWidget {
  const _HabitsPreviewScaffold();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final yesterdayStr = DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 1)));
    final twoDaysAgoStr = DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 2)));
    final threeDaysAgoStr = DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 3)));

    final sampleHabits = [
      LocalHabit(
        id: 'habit_1',
        homeId: 'demo_home',
        name: 'Morning Walk',
        cadence: 'daily',
        targetDaysPerWeek: 7,
        isArchived: false,
        createdAt: now.subtract(const Duration(days: 30)),
        createdBy: 'local_user',
      ),
      LocalHabit(
        id: 'habit_2',
        homeId: 'demo_home',
        name: 'Water Balcony Garden',
        cadence: 'custom',
        targetDaysPerWeek: 3,
        isArchived: false,
        createdAt: now.subtract(const Duration(days: 20)),
        createdBy: 'local_user',
      ),
      LocalHabit(
        id: 'habit_3',
        homeId: 'demo_home',
        name: 'Evening Reading',
        cadence: 'daily',
        targetDaysPerWeek: 7,
        isArchived: false,
        createdAt: now.subtract(const Duration(days: 25)),
        createdBy: 'partner-user-sarah',
      ),
      LocalHabit(
        id: 'habit_4',
        homeId: 'demo_home',
        name: 'Sunday Financial Check-in',
        cadence: 'weekly',
        targetDaysPerWeek: 1,
        isArchived: false,
        createdAt: now.subtract(const Duration(days: 40)),
        createdBy: 'partner-user-sarah',
      ),
      LocalHabit(
        id: 'habit_5',
        homeId: 'demo_home',
        name: 'Cold Plunge & Breathwork',
        cadence: 'daily',
        targetDaysPerWeek: -7, // privateToMe
        isArchived: false,
        createdAt: now.subtract(const Duration(days: 14)),
        createdBy: 'local_user',
      ),
    ];

    final sampleCheckins = [
      // Morning walk: checked in today, yesterday, 2 days ago -> streak 3
      LocalHabitCheckin(
        id: 'ck_1',
        homeId: 'demo_home',
        habitId: 'habit_1',
        checkinDate: todayStr,
        memberId: 'local_user',
        createdAt: now,
      ),
      LocalHabitCheckin(
        id: 'ck_2',
        homeId: 'demo_home',
        habitId: 'habit_1',
        checkinDate: yesterdayStr,
        memberId: 'local_user',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      LocalHabitCheckin(
        id: 'ck_3',
        homeId: 'demo_home',
        habitId: 'habit_1',
        checkinDate: twoDaysAgoStr,
        memberId: 'local_user',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      // Water Balcony Garden: checked yesterday, streak 1
      LocalHabitCheckin(
        id: 'ck_4',
        homeId: 'demo_home',
        habitId: 'habit_2',
        checkinDate: yesterdayStr,
        memberId: 'local_user',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      // Evening reading (partner): checked in today, with acknowledgment from user!
      LocalHabitCheckin(
        id: 'ck_5',
        homeId: 'demo_home',
        habitId: 'habit_3',
        checkinDate: todayStr,
        memberId: 'partner-user-sarah',
        createdAt: now,
      ),
      LocalHabitCheckin(
        id: 'ck_5_ack',
        homeId: 'demo_home',
        habitId: 'habit_3',
        checkinDate: todayStr,
        memberId: 'ack:local_user',
        createdAt: now,
      ),
      LocalHabitCheckin(
        id: 'ck_6',
        homeId: 'demo_home',
        habitId: 'habit_3',
        checkinDate: yesterdayStr,
        memberId: 'partner-user-sarah',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      LocalHabitCheckin(
        id: 'ck_7',
        homeId: 'demo_home',
        habitId: 'habit_3',
        checkinDate: twoDaysAgoStr,
        memberId: 'partner-user-sarah',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      LocalHabitCheckin(
        id: 'ck_8',
        homeId: 'demo_home',
        habitId: 'habit_3',
        checkinDate: threeDaysAgoStr,
        memberId: 'partner-user-sarah',
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      // Private habit: checked in today
      LocalHabitCheckin(
        id: 'ck_9',
        homeId: 'demo_home',
        habitId: 'habit_5',
        checkinDate: todayStr,
        memberId: 'local_user',
        createdAt: now,
      ),
      LocalHabitCheckin(
        id: 'ck_10',
        homeId: 'demo_home',
        habitId: 'habit_5',
        checkinDate: yesterdayStr,
        memberId: 'local_user',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: HabitsScreen(
            initialHabits: sampleHabits,
            initialCheckins: sampleCheckins,
          ),
        ),
      ),
    );
  }
}

class _CalendarPreviewScaffold extends StatelessWidget {
  const _CalendarPreviewScaffold();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sampleEvents = [
      LocalCalendarEvent(
        id: 'cal_1',
        homeId: 'demo_home',
        title: 'Friday Dinner Date',
        description: 'Reservation confirmed under Alex',
        startTime: DateTime(now.year, now.month, now.day, 19, 30),
        endTime: DateTime(now.year, now.month, now.day, 21, 30),
        isAllDay: false,
        location: 'Trattoria Bella',
        createdAt: now.subtract(const Duration(days: 2)),
        createdBy: 'local_user',
      ),
      LocalCalendarEvent(
        id: 'cal_2',
        homeId: 'demo_home',
        title: 'Farmer\'s Market Run',
        description: 'Pick up fresh sourdough and heirloom tomatoes',
        startTime: DateTime(now.year, now.month, now.day + 1, 9, 0),
        endTime: DateTime(now.year, now.month, now.day + 1, 10, 30),
        isAllDay: false,
        location: 'Union Square',
        createdAt: now.subtract(const Duration(days: 1)),
        createdBy: 'partner-user-sarah',
      ),
      LocalCalendarEvent(
        id: 'cal_3',
        homeId: 'demo_home',
        title: 'Weekend Getaway to Big Sur',
        description: 'Cabin check-in at 3 PM',
        startTime: DateTime(now.year, now.month, now.day + 3),
        endTime: DateTime(now.year, now.month, now.day + 5, 18, 0),
        isAllDay: true,
        location: 'Big Sur, CA',
        createdAt: now,
        createdBy: 'local_user',
      ),
    ];

    final sampleSubs = [
      LocalSubscription(
        id: 'sub_spotify',
        homeId: 'demo_home',
        name: 'Spotify Family',
        amount: 19.99,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(now.year, now.month, now.day + 2),
        isActive: true,
        isPrivate: false,
        category: 'Streaming',
        createdBy: 'local_user',
        createdAt: now,
      ),
      LocalSubscription(
        id: 'sub_icloud',
        homeId: 'demo_home',
        name: 'Apple iCloud+ 2TB',
        amount: 9.99,
        currency: 'USD',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(now.year, now.month, now.day + 4),
        isActive: true,
        isPrivate: false,
        category: 'Software',
        createdBy: 'partner-user-sarah',
        createdAt: now,
      ),
    ];

    final modeParam = Uri.base.queryParameters['cal_mode'];
    CalendarViewMode initialMode = CalendarViewMode.agenda;
    if (modeParam == 'month') initialMode = CalendarViewMode.month;
    if (modeParam == 'year') initialMode = CalendarViewMode.year;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: CalendarScreen(
            initialMode: initialMode,
            initialEvents: sampleEvents,
            initialSubscriptions: sampleSubs,
          ),
        ),
      ),
    );
  }
}

class _ActivityPreviewScaffold extends ConsumerWidget {
  const _ActivityPreviewScaffold();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final currency = ref.watch(currencyPreferenceProvider);
    final sym = currency.symbol;
    final sampleActivities = [
      FormattedActivityItem(
        id: 'act_1',
        homeId: 'demo_home',
        actorId: 'local_user',
        actorName: 'You',
        actionText: "added 'Oat milk' to Groceries",
        eventType: 'list_item_added',
        module: ActivityModule.lists,
        icon: Icons.checklist_rounded,
        timestamp: now.subtract(const Duration(minutes: 5)),
        timeAgo: '5m ago',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: true,
      ),
      FormattedActivityItem(
        id: 'act_2',
        homeId: 'demo_home',
        actorId: 'partner_user',
        actorName: 'Sarah',
        actionText: "checked off 'Sourdough bread' in Groceries",
        eventType: 'list_item_toggled',
        module: ActivityModule.lists,
        icon: Icons.check_circle_outline_rounded,
        timestamp: now.subtract(const Duration(minutes: 18)),
        timeAgo: '18m ago',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: false,
      ),
      FormattedActivityItem(
        id: 'act_3',
        homeId: 'demo_home',
        actorId: 'local_user',
        actorName: 'You',
        actionText: 'logged ${sym}42.50 under Groceries',
        eventType: 'expense_logged',
        module: ActivityModule.expenses,
        icon: Icons.account_balance_wallet_outlined,
        timestamp: now.subtract(const Duration(hours: 1)),
        timeAgo: '1h ago',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: true,
      ),
      FormattedActivityItem(
        id: 'act_4',
        homeId: 'demo_home',
        actorId: 'partner_user',
        actorName: 'Sarah',
        actionText: "scheduled 'Friday Dinner Date'",
        eventType: 'calendar_event_added',
        module: ActivityModule.calendar,
        icon: Icons.calendar_today_rounded,
        timestamp: now.subtract(const Duration(hours: 3)),
        timeAgo: '3h ago',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: false,
      ),
      FormattedActivityItem(
        id: 'act_5',
        homeId: 'demo_home',
        actorId: 'local_user',
        actorName: 'You',
        actionText: "added 'Spotify Family' subscription (${sym}19.99/monthly)",
        eventType: 'subscription_added',
        module: ActivityModule.subscriptions,
        icon: Icons.autorenew_rounded,
        timestamp: now.subtract(const Duration(days: 1, hours: 2)),
        timeAgo: 'Yesterday',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: true,
      ),
      FormattedActivityItem(
        id: 'act_6',
        homeId: 'demo_home',
        actorId: 'partner_user',
        actorName: 'Sarah',
        actionText: "checked in on 'Morning Walk'",
        eventType: 'habit_checkin_toggled',
        module: ActivityModule.habits,
        icon: Icons.check_rounded,
        timestamp: now.subtract(const Duration(days: 1, hours: 5)),
        timeAgo: 'Yesterday',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: false,
      ),
      FormattedActivityItem(
        id: 'act_7',
        homeId: 'demo_home',
        actorId: 'local_user',
        actorName: 'You',
        actionText: "logged ${sym}14.00 for 'Coffee & Pastry'",
        eventType: 'expense_logged',
        module: ActivityModule.expenses,
        icon: Icons.account_balance_wallet_outlined,
        timestamp: now.subtract(const Duration(days: 2)),
        timeAgo: '2d ago',
        syncStatus: CoveSyncStatus.savedLocally,
        isPrivate: true,
        isLocalActor: true,
      ),
      FormattedActivityItem(
        id: 'act_8',
        homeId: 'demo_home',
        actorId: 'local_user',
        actorName: 'You',
        actionText: "created habit 'Read 20 mins'",
        eventType: 'habit_created',
        module: ActivityModule.habits,
        icon: Icons.repeat_rounded,
        timestamp: now.subtract(const Duration(days: 3)),
        timeAgo: '3d ago',
        syncStatus: CoveSyncStatus.syncedToPartner,
        isPrivate: false,
        isLocalActor: true,
      ),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ActivityScreen(
            initialActivities: sampleActivities,
          ),
        ),
      ),
    );
  }
}

class _ProfilePreviewScaffold extends StatelessWidget {
  const _ProfilePreviewScaffold();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final anniversary = DateTime(now.year - 3, now.month - 4, now.day);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ProfileScreen(
            initialProfile: const UserProfileState(
              displayName: 'Alex Rivers',
              email: 'alex.rivers@gmail.com',
              hasCustomName: true,
            ),
            initialHome: LocalHome(
              id: 'home-haven',
              name: 'Haven',
              description: 'Our quiet brownstone in Brooklyn',
              icon: 'cottage',
              currency: 'USD',
              createdAt: DateTime.now().subtract(const Duration(days: 1200)),
              createdBy: 'user-alex',
            ),
            initialHomes: [
              LocalHome(
                id: 'home-haven',
                name: 'Haven',
                description: 'Our quiet brownstone in Brooklyn',
                icon: 'cottage',
                currency: 'USD',
                createdAt: DateTime.now().subtract(const Duration(days: 1200)),
                createdBy: 'user-alex',
              ),
              LocalHome(
                id: 'home-cabin',
                name: 'Upstate Cabin',
                description: 'Weekend retreat in Catskills',
                icon: 'cabin',
                currency: 'USD',
                createdAt: DateTime.now().subtract(const Duration(days: 400)),
                createdBy: 'user-alex',
              ),
            ],
            initialHomeMetadata: HomeMetadataState(
              homeId: 'home-haven',
              anniversaryDate: anniversary,
              formattedTogetherDuration: HomeMetadataState.formatDuration(anniversary),
            ),
            initialDriveBackupState: DriveBackupState(
              isLoaded: true,
              isConnected: true,
              accountEmail: 'alex@gmail.com',
              hasPassphrase: true,
              lastBackupAt: DateTime.now().subtract(const Duration(hours: 14)),
              lastBackupSizeBytes: 48 * 1024,
            ),
          ),
        ),
      ),
    );
  }
}




