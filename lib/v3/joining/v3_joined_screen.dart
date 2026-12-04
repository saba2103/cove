import 'package:flutter/material.dart';

import '../theme/v3_tokens.dart';
import '../widgets/v3_widgets.dart';
import 'v3_join_layout.dart';

/// "Ancy is in" (486:35512), on the inviter's phone once they let the joiner
/// in. "Open Money" goes to the Money tab; "Later" back to where the invite
/// started.
class V3JoinedScreen extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_joined_screen');
  static const ValueKey<String> openMoneyKey = ValueKey<String>(
    'v3_joined_open_money',
  );
  static const ValueKey<String> laterKey = ValueKey<String>('v3_joined_later');

  /// The joiner's name, from the join request.
  final String name;
  final VoidCallback? onOpenMoney;

  const V3JoinedScreen({super.key, required this.name, this.onOpenMoney});

  @override
  Widget build(BuildContext context) {
    final who = name.trim().isNotEmpty && name.trim() != 'Partner'
        ? name.trim()
        : 'Your partner';
    void home() => Navigator.of(context).popUntil((r) => r.isFirst);
    return KeyedSubtree(
      key: pageKey,
      child: V3JoinLayout(
        // PHASE 9: the joined illustration (486:35512).
        picture: V3IconKey.home,
        // The frame names the home by its old name; the word is "home"
        // (decision 8). Green: good news, with words (rule 2).
        eyebrow: 'At home, both of you',
        eyebrowColor: V3Colors.goodTextOnBg,
        title: '$who is in',
        line:
            'You both see the same month now. Ten minutes on the 1st keeps it calm.',
        actions: V3JoinButtons(
          primary: V3Button.primary(
            key: openMoneyKey,
            label: 'Open Money',
            onPressed: () {
              home();
              onOpenMoney?.call();
            },
          ),
          secondary: V3Button.secondary(
            key: laterKey,
            label: 'Later',
            onPressed: home,
          ),
        ),
        note: 'Only you two see this home.',
      ),
    );
  }
}
