import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/share_gate.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../view/v3_view.dart';
import 'share_providers.dart';

/// "Ancy isn’t sharing spends. Together leaves them out." (`V3.20h`,
/// PROPOSED 4, NO-FRAME).
abstract final class V3PartnerShareNoteCopy {
  static String line(String name, ShareKind kind) =>
      '$name isn’t sharing ${kind.wire}. Together leaves them out.';
}

/// [header] with one quiet line per switch in [kinds] the partner has off,
/// shown only in Together, under the line that explains the view. Nothing
/// is added (the same tree) when there is no line: every switch on, a
/// person's view, or an older phone that never said.
// NO-FRAME: the partner's switch note (PROPOSED 4). Mood has none.
class V3PartnerShareNote extends ConsumerWidget {
  static ValueKey<String> lineKey(ShareKind kind) =>
      ValueKey<String>('v3_partner_share_note_${kind.name}');

  final Widget header;
  final List<ShareKind> kinds;

  /// The page's view; the note shows only in [V3View.together].
  final V3View view;

  const V3PartnerShareNote({
    super.key,
    required this.header,
    required this.kinds,
    required this.view,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (view != V3View.together) return header;
    final states = ref.watch(v3PartnerShareStatesProvider).value ?? const {};
    final off = partnerKindsOff(states, kinds);
    if (off.isEmpty) return header;
    final name = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
    final who = name == null || name.isEmpty ? 'Your partner' : name;
    final style = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        for (final k in off) ...[
          const SizedBox(height: V3Space.sm),
          Text(
            V3PartnerShareNoteCopy.line(who, k),
            key: lineKey(k),
            style: style,
          ),
        ],
      ],
    );
  }
}
