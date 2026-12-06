import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/backup/drive_backup_controller.dart';
import '../../features/backup/drive_backup_section.dart';
import '../../features/home/create_home_screen.dart';
import '../brand/cove_logo.dart';
import '../launch/v3_launch_handoff.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'v3_invite_screen.dart';
import 'v3_join_screen.dart';
import 'v3_welcome_wheel.dart';

/// Open Cove for the first time (change 02; 692:47637, 692:47678,
/// 692:47720): signed in, no home yet. "Welcome to" the Cove logo, the
/// promise, the money, loans and time wheel, then Start and I have an invite.
///
/// PROPOSED (V3.12g): the buttons keep today's wiring. Start opens v2's home
/// creation (then the v3 invite); change 02's "Start opens Home's day one"
/// needs sign-up (Phase 20). I have an invite opens the join page.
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
  static const ValueKey<String> logoKey = ValueKey<String>('v3_welcome_logo');

  /// Prototype `.ob`: 56 above the page, 26 below; `.wel-tag` 16 above;
  /// 56 from the promise to the wheel; `.ob-inv` 14 above; `.wel-note` 12.
  static const double _top = 56;
  static const double _bottom = 26;
  static const double _logoBox = 64;
  static const double _wheelGap = 56;
  static const double _inviteGap = 14;
  static const double _noteGap = 12;

  const V3WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canRestore = ref.watch(driveBackupProvider).isSupported;
    final pad = MediaQuery.paddingOf(context);
    const margin = EdgeInsets.symmetric(horizontal: V3Space.pageMargin);
    final top = Padding(
      padding: margin,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Welcome to',
              textAlign: TextAlign.center,
              style: V3Text.welcomeHello.copyWith(color: V3Colors.graphite),
            ),
          ),
          const SizedBox(
            height: _logoBox,
            child: Center(
              child: CoveLogo.lockup(
                key: logoKey,
                height: 44,
                semanticLabel: 'Cove',
              ),
            ),
          ),
          const SizedBox(height: V3Space.md),
          Text(
            'A shared diary for the two of you.',
            textAlign: TextAlign.center,
            style: V3Text.welcomeLine.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
    final foot = Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Button.primary(
            key: startKey,
            label: 'Start your shared diary',
            expand: true,
            onPressed: () => Navigator.of(context).push<void>(
              CupertinoPageRoute<void>(
                builder: (_) => CreateHomeScreen(
                  inviteBuilder: (payload, onDone) =>
                      V3InviteScreen(payload: payload, onDone: onDone),
                ),
              ),
            ),
          ),
          const SizedBox(height: _inviteGap),
          Center(
            child: V3Button.quiet(
              key: inviteKey,
              label: 'I have an invite',
              foregroundColor: V3Colors.ink,
              onPressed: () => Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(builder: (_) => const V3JoinScreen()),
              ),
            ),
          ),
          const SizedBox(height: _noteGap),
          Text(
            'Only you two see it.\nCove never reads your bank, SMS or email.',
            textAlign: TextAlign.center,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          // NO-FRAME: Restore and Sign out (kept from the v2 first-open page),
          // one quiet row under the note; it wraps when the words are large.
          const SizedBox(height: V3Space.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: V3Space.sm,
            children: [
              if (canRestore)
                V3Button.quiet(
                  key: restoreKey,
                  label: 'Restore from Google Drive backup',
                  onPressed: () => DriveBackupSection.runRestoreFlow(context),
                ),
              V3Button.quiet(
                key: signOutKey,
                label: 'Sign out',
                onPressed: () => ref.read(authProvider.notifier).signOut(),
              ),
            ],
          ),
        ],
      ),
    );
    // NO-FRAME: launch to Welcome. V3.12e: a cold open with no home fades
    // from the launch to here, no flight (PROPOSED).
    return KeyedSubtree(
      key: pageKey,
      child: V3LaunchWelcomeMark(
        child: Material(
          color: V3Colors.bg,
          child: V3StatusBarBackdrop(
            color: V3Colors.bg,
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: pad.top + _top,
                      bottom: pad.bottom + _bottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        top,
                        const SizedBox(height: _wheelGap),
                        const V3WelcomeWheel(),
                        const Spacer(),
                        const SizedBox(height: V3Space.lg),
                        foot,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
