import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/cove_splash_screen.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../v3/joining/invite_link_inbox.dart';
import '../../v3/joining/v3_invite_link_screens.dart';
import '../../v3/joining/v3_join_screen.dart';
import '../../v3/joining/v3_welcome_screen.dart';
import '../../v3/shell/v3_shell_flag.dart';
import '../app_shell.dart';
import '../home/missing_home_key_screen.dart';
import '../home/onboarding_choice_screen.dart';
import '../../v3/more/profile/v3_delete_ask_pages.dart' show V3DeleteAskHost;
import 'auth_controller.dart';
import 'sign_in_screen.dart';

/// V3.12d: true once [AuthGate] is past its loading states (auth, then the
/// homes, then the active home's key), i.e. it shows a real page. The v3
/// launch holds its finished lockup until this is true.
final coveAppReadyProvider = Provider<bool>((ref) {
  return ref.watch(authProvider).when(
        data: (user) => user == null
            ? true
            : ref.watch(userHomesProvider).when(
                  data: (homes) => homes.isEmpty
                      ? true
                      : ref.watch(activeHomeHasKeyProvider).when(
                            data: (_) => true,
                            loading: () => false,
                            error: (_, _) => true,
                          ),
                  loading: () => false,
                  error: (_, _) => true,
                ),
        loading: () => false,
        error: (_, _) => true,
      );
});

/// The routing nervous system of Cove.
/// Coordinates transitions across:
/// 1. Unauthenticated -> SignInScreen
/// 2. Authenticated but has no Home -> OnboardingChoiceScreen
/// 3. Authenticated with Home(s) but missing active home key -> MissingHomeKeyScreen
/// 4. Authenticated with Home(s) and key present -> AppShell
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    final content = authState.when(
      data: (user) {
        if (user == null) {
          // V3.10h: opened with an invite link while signed out.
          if (ref.watch(v3ShellProvider) &&
              (ref.watch(pendingInviteTokenProvider) != null ||
                  ref.watch(pendingInviteCodeProvider) != null)) {
            return const V3InviteSignedOutScreen(key: ValueKey('invite_signed_out'));
          }
          return const SignInScreen(key: ValueKey('sign_in'));
        }

        final homesAsync = ref.watch(userHomesProvider);

        return homesAsync.when(
          data: (homes) {
            if (homes.isEmpty) {
              // V3.8k: the v3 first-open page behind the v3 flag.
              if (ref.watch(v3ShellProvider)) {
                return const V3WelcomeScreen(key: ValueKey('onboarding_v3'));
              }
              return const OnboardingChoiceScreen(key: ValueKey('onboarding'));
            }

            // Ensure an active home is selected if not already
            final activeHomeId = ref.watch(activeHomeIdProvider);
            if (activeHomeId == null || !homes.any((h) => h.id == activeHomeId)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                ref
                    .read(activeHomeIdProvider.notifier)
                    .setActiveHome(homes.first.id);
              });
            }

            final hasKeyAsync = ref.watch(activeHomeHasKeyProvider);
            return hasKeyAsync.when(
              data: (hasKey) {
                if (!hasKey) {
                  return const MissingHomeKeyScreen(
                    key: ValueKey('missing_home_key'),
                  );
                }
                // V3.20i: an ask to delete everything is read before Home.
                if (ref.watch(v3ShellProvider)) {
                  return const V3DeleteAskHost(
                    key: ValueKey('app_shell_v3'),
                    child: AppShell(key: ValueKey('app_shell')),
                  );
                }
                return const AppShell(key: ValueKey('app_shell'));
              },
              loading: () => const CoveSplashScreen(
                key: ValueKey('splash_home_key'),
                message: 'Opening your home...',
                showProgress: true,
              ),
              error: (_, _) => const MissingHomeKeyScreen(
                key: ValueKey('missing_home_key_error'),
              ),
            );
          },
          loading: () => const CoveSplashScreen(
            key: ValueKey('splash_homes'),
            message: 'Opening your home...',
            showProgress: true,
          ),
          error: (e, st) => const OnboardingChoiceScreen(key: ValueKey('onboarding_error')),
        );
      },
      loading: () => const CoveSplashScreen(key: ValueKey('splash_auth')),
      error: (e, st) => const SignInScreen(key: ValueKey('sign_in_error')),
    );

    final switcher = AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
    if (!ref.watch(v3ShellProvider)) return switcher;
    return InviteLinkRouter(child: switcher);
  }
}

/// V3.10h: once Cove knows who is signed in and whether this phone has a
/// home, an invite link waiting in memory opens the join (no home yet) or
/// says the phone already has one (the home is not touched, the link not
/// spent). The token is then dropped from memory.
class InviteLinkRouter extends ConsumerWidget {
  final Widget child;
  const InviteLinkRouter({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final token = ref.watch(pendingInviteTokenProvider);
    // V3.21j: or the QR's code, opened through `cove://join#c=<code>`.
    final code = token == null ? ref.watch(pendingInviteCodeProvider) : null;
    final user = ref.watch(authProvider).value;
    final homes = (token == null && code == null) || user == null
        ? null
        : ref.watch(userHomesProvider).value;
    if ((token != null || code != null) && user != null && homes != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(pendingInviteTokenProvider) != token) return;
        if (token == null && ref.read(pendingInviteCodeProvider) != code) {
          return;
        }
        ref.read(pendingInviteTokenProvider.notifier).clear();
        ref.read(pendingInviteCodeProvider.notifier).clear();
        final nav = Navigator.of(context);
        nav.push<void>(
          CupertinoPageRoute<void>(
            builder: (_) => homes.isEmpty
                ? V3JoinScreen(inviteToken: token, inviteCode: code)
                : const V3InviteAlreadyHomeScreen(),
          ),
        );
      });
    }
    return child;
  }
}
