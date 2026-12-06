import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/backup/drive_backup_controller.dart';
import '../../features/backup/drive_backup_section.dart';
import '../../features/home/create_home_screen.dart';
import '../launch/v3_launch_handoff.dart';
import '../theme/v3_tokens.dart';
import '../widgets/v3_widgets.dart';
import 'v3_invite_screen.dart';
import 'v3_join_layout.dart';
import 'v3_join_screen.dart';

/// Open Cove for the first time (486:35319): signed in, no home yet. "Start
/// our home" is v2's home creation (then the v3 invite); "I have an invite"
/// is the join. The v2 page's Restore and Sign out stay reachable below.
class V3WelcomeScreen extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_welcome_screen');
  static const ValueKey<String> startKey = ValueKey<String>('v3_welcome_start');
  static const ValueKey<String> inviteKey = ValueKey<String>(
    'v3_welcome_invite',
  );
  static const ValueKey<String> restoreKey = ValueKey<String>(
    'onboarding_restore_backup',
  );
  static const ValueKey<String> signOutKey = ValueKey<String>(
    'v3_welcome_sign_out',
  );

  const V3WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canRestore = ref.watch(driveBackupProvider).isSupported;
    // NO-FRAME: launch to Welcome. V3.12e: a cold open with no home fades
    // from the launch to here, no flight (PROPOSED).
    return KeyedSubtree(
      key: pageKey,
      child: V3LaunchWelcomeMark(
          child: V3JoinLayout(
          picture: V3Art.welcome,
          title: 'Welcome to Cove',
          line: 'Money and time, for the two of you. One calm home.',
          actions: V3JoinButtons(
            primary: V3Button.primary(
              key: startKey,
              label: 'Start our home',
              onPressed: () => Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(
                  builder: (_) => CreateHomeScreen(
                    inviteBuilder: (payload, onDone) =>
                        V3InviteScreen(payload: payload, onDone: onDone),
                  ),
                ),
              ),
            ),
            secondary: V3Button.secondary(
              key: inviteKey,
              label: 'I have an invite',
              onPressed: () => Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(builder: (_) => const V3JoinScreen()),
              ),
            ),
          ),
          note:
              'You add everything yourself. Cove never reads your bank, SMS or email.',
          // NO-FRAME: Restore and Sign out (kept from the v2 first-open page).
          footer: [
            const SizedBox(height: V3Space.lg),
            if (canRestore)
              Align(
                alignment: Alignment.centerLeft,
                child: V3Button.quiet(
                  key: restoreKey,
                  label: 'Restore from Google Drive backup',
                  onPressed: () => DriveBackupSection.runRestoreFlow(context),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: V3Button.quiet(
                key: signOutKey,
                label: 'Sign out',
                onPressed: () => ref.read(authProvider.notifier).signOut(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
