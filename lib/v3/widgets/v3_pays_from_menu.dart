import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../income/v3_income_pickers.dart' show V3IncomeActionRow;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_avatar_stack.dart';
import 'v3_dropdown_menu.dart';
import 'v3_icons.dart';

// Pays from as a menu under its row (change 67; Figma `692:46103`, its Sheet
// `692:46106`; prototype `wave10.js` `pfMenu`, `ACT.pfToggle` / `pfPick` /
// `pfAdd`, style.css `.pf-*`). It lives in the SIP form under Due on and in
// Bring in; bills and subscriptions keep their Paid with chips.

/// One account in the Pays from menu.
class V3PaysFromAccount {
  final String id;

  /// The bank, `HDFC Bank`.
  final String bank;

  /// What kind of account it is, `Savings`.
  final String kind;
  final String last4;

  /// The owner's photo; two for a joint account.
  final List<V3AvatarPerson> owners;

  const V3PaysFromAccount({
    required this.id,
    required this.bank,
    required this.kind,
    required this.last4,
    required this.owners,
  });

  /// The row's value: `HDFC Bank ••7781`.
  String get label => '$bank ••$last4';
}

/// What the menu gives back: an account, or + Add an account.
class V3PaysFromPick {
  final String? accountId;
  const V3PaysFromPick(this.accountId);
  bool get addAccount => accountId == null;
}

/// The Pays from row: tapping it opens the menu right under it, the chevron
/// turns up while it is open. Tap an account and it is set; tap anywhere
/// else and the menu closes; + Add an account runs [onAddAccount] and picks
/// what it made.
class V3PaysFromRow extends StatefulWidget {
  static const ValueKey<String> menuKey = ValueKey<String>('v3_pays_from_menu');
  static const ValueKey<String> addKey = ValueKey<String>('v3_pays_from_add');
  static ValueKey<String> accountKey(String id) =>
      ValueKey<String>('v3_pays_from_$id');

  final Key? rowKey;
  final List<V3PaysFromAccount> accounts;
  final String? selectedId;
  final ValueChanged<String> onPicked;
  final Future<String?> Function(BuildContext context) onAddAccount;
  final bool showTopBorder;

  const V3PaysFromRow({
    super.key,
    this.rowKey,
    required this.accounts,
    required this.selectedId,
    required this.onPicked,
    required this.onAddAccount,
    this.showTopBorder = true,
  });

  @override
  State<V3PaysFromRow> createState() => _V3PaysFromRowState();
}

class _V3PaysFromRowState extends State<V3PaysFromRow> {
  bool _open = false;

  V3PaysFromAccount? get _picked {
    for (final a in widget.accounts) {
      if (a.id == widget.selectedId) return a;
    }
    return null;
  }

  Future<void> _toggle() async {
    if (_open) {
      V3MenuHost.close();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    final picked = await V3MenuHost.show<V3PaysFromPick>(
      context: context,
      anchor: anchor,
      width: V3Size.paysFromMenuWidth,
      barrierLabel: 'Close Pays from',
      builder: (_) => V3PaysFromMenu(
        accounts: widget.accounts,
        selectedId: widget.selectedId,
      ),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked == null) return;
    if (picked.addAccount) {
      final id = await widget.onAddAccount(context);
      if (id != null && id.isNotEmpty && mounted) widget.onPicked(id);
      return;
    }
    widget.onPicked(picked.accountId!);
  }

  @override
  Widget build(BuildContext context) {
    final a = _picked;
    return Semantics(
      expanded: _open,
      child: V3IncomeActionRow(
        rowKey: widget.rowKey,
        label: 'Pays from',
        valueText: a == null ? 'Add' : a.label,
        isPlaceholder: a == null,
        showTopBorder: widget.showTopBorder,
        chevronUp: _open,
        onTap: _toggle,
      ),
    );
  }
}

/// The menu card's content: caps PAYS FROM, a row per account, the picked
/// one on `mist` with a check, then + Add an account under a hairline.
class V3PaysFromMenu extends StatelessWidget {
  final List<V3PaysFromAccount> accounts;
  final String? selectedId;

  const V3PaysFromMenu({
    super.key,
    required this.accounts,
    required this.selectedId,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: V3PaysFromRow.menuKey,
      explicitChildNodes: true,
      label: 'Pays from',
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  V3Space.sheetTopPadding,
                  V3Space.sm,
                  V3Space.sheetTopPadding,
                  V3Space.xs,
                ),
                child: ExcludeSemantics(
                  child: Text(
                    'PAYS FROM',
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              for (final a in accounts) _row(context, a),
              Container(
                margin: const EdgeInsets.only(top: V3Space.xs),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: V3Colors.line,
                      width: V3Size.hairline,
                    ),
                  ),
                ),
                child: Semantics(
                  button: true,
                  label: 'Add an account',
                  excludeSemantics: true,
                  onTap: () =>
                      Navigator.of(context).pop(const V3PaysFromPick(null)),
                  child: InkWell(
                    key: V3PaysFromRow.addKey,
                    onTap: () =>
                        Navigator.of(context).pop(const V3PaysFromPick(null)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: V3Size.minTapTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: V3Space.sheetTopPadding,
                          vertical: V3Space.sheetTopPadding,
                        ),
                        child: Row(
                          children: [
                            const V3Icon(
                              icon: V3IconKey.plus,
                              size: V3Space.md,
                              color: V3Colors.ink,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: V3Space.sheetTopPadding),
                            Flexible(
                              child: Text(
                                'Add an account',
                                style: V3Text.pill.copyWith(
                                  color: V3Colors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, V3PaysFromAccount a) {
    final on = a.id == selectedId;
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );
    void pick() => Navigator.of(context).pop(V3PaysFromPick(a.id));
    final sub = '${a.kind} · ••${a.last4}';
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: '${a.bank}, ${a.kind}, ending ${a.last4}',
      excludeSemantics: true,
      onTap: pick,
      child: Material(
        color: on ? V3Colors.mist : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: V3PaysFromRow.accountKey(a.id),
          customBorder: shape,
          onTap: pick,
          child: Padding(
            padding: const EdgeInsets.all(V3Space.sheetTopPadding),
            child: Row(
              children: [
                V3AvatarStack(
                  people: a.owners,
                  size: V3AvatarSize.s28,
                  overlap: V3Space.sheetTopPadding,
                  ringColor: on ? V3Colors.mist : V3Colors.paper,
                ),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.bank,
                        style: V3Text.pill.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xxs),
                      V3InlineMonoText(
                        text: sub,
                        proseStyle: V3Text.small.copyWith(
                          color: V3Colors.graphite,
                        ),
                        monoStyle: V3Text.monoSmall.copyWith(
                          color: V3Colors.graphite,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                if (on) ...[
                  const SizedBox(width: V3Space.sm),
                  const V3Icon(
                    icon: V3IconKey.check,
                    size: V3Space.pickerGap,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
