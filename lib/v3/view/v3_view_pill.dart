import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_avatar_stack.dart';
import '../widgets/v3_dropdown_menu.dart';
import '../widgets/v3_icons.dart';
import 'v3_view.dart';

/// Keys of the view switch.
abstract final class V3ViewKeys {
  static const ValueKey<String> pill = ValueKey<String>('v3_view_pill');
  static const ValueKey<String> menu = ValueKey<String>('v3_view_menu');
  static ValueKey<String> row(V3View view) =>
      ValueKey<String>('v3_view_row_${view.name}');
}

/// The view switch (`V3.15b`, change log 16 and 25): a white pill with the
/// view's photo(s) and a down arrow, 40 high. No name on it; the page's
/// sub-line names the view ([viewSub]). Tap it and a small menu drops down
/// under it: Together, then each person by name.
///
/// With no [view], it reads and sets the tab's view ([v3ViewProvider]); a
/// page that keeps its own (Habits) passes [view] and [onChanged]. A page
/// mounts it in its header's trailing row, left of the +.
class V3ViewPill extends ConsumerStatefulWidget {
  final V3View? view;
  final ValueChanged<V3View>? onChanged;

  const V3ViewPill({super.key = V3ViewKeys.pill, this.view, this.onChanged});

  @override
  ConsumerState<V3ViewPill> createState() => _V3ViewPillState();
}

class _V3ViewPillState extends ConsumerState<V3ViewPill> {
  final GlobalKey _anchorKey = GlobalKey();

  V3View get _view => widget.view ?? ref.read(v3ViewProvider);

  Future<void> _open(BuildContext context) async {
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final rect = box == null || !box.hasSize
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final header = ref.read(v3HomeHeaderProvider);
    final current = _view;
    final picked = await V3MenuHost.show<V3View>(
      context: context,
      anchor: rect,
      width: V3Size.whoMenuWidth,
      duration: V3Motion.menu,
      builder: (menuContext) => V3ViewMenu(
        current: current,
        viewer: header.viewer,
        partner: header.partner,
        onPick: (v) => Navigator.of(menuContext).pop(v),
      ),
    );
    if (picked == null || picked == current || !mounted) return;
    if (widget.onChanged != null) {
      widget.onChanged!(picked);
    } else {
      ref.read(v3ViewProvider.notifier).pick(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final V3View view = widget.view ?? ref.watch(v3ViewProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final label = viewLabel(
      view,
      viewerName: header.viewer.name,
      partnerName: header.partner?.name ?? 'Your partner',
    );
    return Semantics(
      button: true,
      label: 'View, $label',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        // The tap area is 48 high and at least 48 wide; the pill draws 40.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: V3Size.minTapTarget,
            minWidth: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              key: _anchorKey,
              height: V3Size.viewPillHeight,
              padding: const EdgeInsets.fromLTRB(V3Space.xs, 0, V3Space.sm, 0),
              decoration: CoveShape.decoration(
                V3Radius.pill,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3AvatarStack(
                    people: viewPeople(view, header.viewer, header.partner),
                    size: V3AvatarSize.s28,
                    ringColor: V3Colors.paper,
                  ),
                  const SizedBox(width: V3Space.xxs),
                  V3Icons.of(
                    V3IconKey.chevronDown,
                    size: V3Size.viewPillArrow,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The photo(s) of a view: both for Together, one for a person.
List<V3AvatarPerson> viewPeople(
  V3View view,
  V3AvatarPerson viewer,
  V3AvatarPerson? partner,
) => switch (view) {
  V3View.together => [viewer, ?partner],
  V3View.viewer => [viewer],
  V3View.partner => [partner ?? viewer],
};

/// The menu's three rows (`.vw-menu`): photo(s) 28, the name, and a check on
/// the one showing, which sits on `mist`. The card itself is
/// [V3DropdownCard] (paper, radius 20, padding 6, soft shadow).
class V3ViewMenu extends StatelessWidget {
  final V3View current;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final ValueChanged<V3View> onPick;

  const V3ViewMenu({
    super.key,
    required this.current,
    required this.viewer,
    required this.partner,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    Widget row(V3View view) {
      final on = view == current;
      final label = viewLabel(
        view,
        viewerName: viewer.name,
        partnerName: partner?.name ?? 'Your partner',
      );
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: () => onPick(view),
        child: GestureDetector(
          key: V3ViewKeys.row(view),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(view),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: V3Size.viewMenuRowHeight,
            ),
            padding: const EdgeInsets.fromLTRB(
              V3Space.sm,
              0,
              V3Space.gridGap,
              0,
            ),
            decoration: on
                ? CoveShape.decoration(
                    V3Radius.card,
                    color: V3Colors.mist,
                    smoothing: V3Radius.smoothing,
                  )
                : null,
            child: Row(
              children: [
                V3AvatarStack(
                  people: viewPeople(view, viewer, partner),
                  size: V3AvatarSize.s28,
                  ringColor: on ? V3Colors.mist : V3Colors.paper,
                ),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(
                  child: Text(
                    label,
                    style: V3Text.pill.copyWith(color: V3Colors.ink),
                  ),
                ),
                if (on)
                  V3Icons.of(
                    V3IconKey.check,
                    size: V3Size.viewMenuCheck,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    // The rows scroll if large text makes them taller than the room left.
    return SingleChildScrollView(
      key: V3ViewKeys.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(V3View.together),
          row(V3View.viewer),
          row(V3View.partner),
        ],
      ),
    );
  }
}
