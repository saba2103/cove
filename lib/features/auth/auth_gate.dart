import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/cove_splash_screen.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../v3/joining/v3_welcome_screen.dart';
import '../../v3/shell/v3_shell_flag.dart';
import '../app_shell.dart';
import '../home/missing_home_key_screen.dart';
import '../home/onboarding_choice_screen.dart';
import 'auth_controller.dart';
import 'sign_in_screen.dart';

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

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
  }
}
