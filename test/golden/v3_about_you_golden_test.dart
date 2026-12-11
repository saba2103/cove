// V3.20a goldens: About you (692:47831) at 393 and 320 wide, 1x and 2x text
// (rule 10 compare at 393).
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/joining_harness.dart';
import 'golden_harness.dart';

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(
    CoveUser(id: 'saba', email: 's@example.com', displayName: 'Saba'),
  );
}

class _Profile extends UserProfileNotifier {
  @override
  UserProfileState build() => const UserProfileState(
    displayName: 'Saba',
    email: 's@example.com',
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('About you (692:47831)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_20a_about_you',
      const V3AboutYouScreen(),
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: [
        ...joiningOverrides(JoinScript(), partner: null),
        authProvider.overrideWith(_Auth.new),
        userProfileProvider.overrideWith(_Profile.new),
      ],
      // Focus lands on the name; the capture is taken without the caret and
      // handle so it stays stable.
      onCapture: (tester, path, size, scale) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
      },
    );
  });
}
