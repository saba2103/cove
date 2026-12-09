import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_chip.dart';
import '../widgets/v3_toast.dart';
import 'account_maths.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';
import 'v3_account_sheets.dart';
import 'v3_accounts_and_cards_page.dart';

/// Paints a `1dp` dashed squircle border (`V3Radius.chip`) in [V3Colors.midMark]
/// (`>= 3:1` WCAG 1.4.11 non-text contrast) for the trailing `"+ Add account"`
/// chip (`486:16459`, `486:12385`, `02-design/components.md` line 15).
class _DashedAccountChipBorderPainter extends CustomPainter {
  final Color color;

  const _DashedAccountChipBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.hairline;
    const inset = strokeW / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - strokeW),
      math.max(0.0, size.height - strokeW),
    );
    final outline = smoothCornerPath(
      rect,
      radius: V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashLength = V3Space.xs;
    const gapLength = V3Space.xs;

    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedAccountChipBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Dashed `36dp` `"+ Add account"` chip (`486:16459`, `486:12385`) wrapped in a
/// `48×48dp` ([V3Size.minTapTarget]) accessible hit area, allowing multi-line
/// wrapping at `200%` text scale without overflow.
class V3AddAccountChip extends StatelessWidget {
  static const ValueKey<String> defaultKey =
      ValueKey<String>('v3_account_chips_add_account');

  final String label;
  final String semanticLabel;
  final VoidCallback? onTap;

  const V3AddAccountChip({
    super.key,
    this.label = '+ Add account',
    this.semanticLabel = 'Add account',
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final shape = CoveShape.border(
      V3Radius.chip,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: V3Size.minTapTarget,
                minHeight: V3Size.minTapTarget,
              ),
              child: Center(
                widthFactor: 1.0,
                heightFactor: 1.0,
                child: CustomPaint(
                  painter: const _DashedAccountChipBorderPainter(
                    color: V3Colors.midMark,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.chipHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: V3Space.cardPadding,
                        vertical: V3Space.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              style: V3Text.secondary
                                  .copyWith(color: V3Colors.graphite)
                                  .resolveBold(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable `36dp` selectable chip for a single [V3AccountChipEntry]
/// (`"Bank ··7781"`, `"HDFC Regalia ··4521"`, screen-reader label
/// `"Bank, ending 7781, selected"`, `V3.5b` item 1).
class V3AccountChipItem extends StatelessWidget {
  final V3AccountChipEntry entry;
  final VoidCallback? onTap;

  const V3AccountChipItem({
    super.key,
    required this.entry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return V3Chip(
      label: entry.label,
      selected: entry.isSelected,
      monoFigures: true,
      semanticLabel: entry.semanticsLabel,
      onSelected: onTap == null ? null : (_) => onTap!(),
    );
  }
}

/// Reusable account and card chip row used across Spends (`V3.5c`), Bills,
/// Subscriptions, Loans, Card EMIs, and Income (`V3.5d`) (`V3.5b` item 1;
/// Figma `486:16384`, `486:23450`, `486:12310`, `486:15535`):
///
/// - Uppercase label (`"PAID WITH"`, `"PAID FROM"`, `"GOES INTO"`, `"CARD"`).
/// - Chips filtered to the right [AccountKind]s for [place] (`cards + banks` on
///   spends and manual bills, `banks` on auto-debits and income, `cards` on
///   card EMIs), formatted via [formatAccountDisplayLabel] (`"Bank ··7781"`,
///   `"HDFC Regalia ··4521"`, deduplicating digits when the nickname already
///   ends with `last4`).
/// - Selected chip rendered in the `on` state (`paper` fill + `1.5dp` `ink`
///   inside border), announcing `"Bank, ending 7781, selected"` to screen
///   readers.
/// - Trailing dashed `"+ Add account"` chip that opens [openAddAccount] and
///   automatically selects the newly added account when eligible for [place].
/// - With no accounts yet, shows only `"+ Add account"`.
/// - `36dp` visual chip height (`48×48dp` accessible target); wraps cleanly at
///   `200%` text scale without overflow.
class V3AccountChips extends ConsumerWidget {
  static const ValueKey<String> labelKey =
      ValueKey<String>('v3_account_chips_label');
  static const ValueKey<String> wrapKey =
      ValueKey<String>('v3_account_chips_wrap');
  static const ValueKey<String> addAccountChipKey =
      V3AddAccountChip.defaultKey;

  static ValueKey<String> accountChipKey(String accountId) =>
      ValueKey<String>('v3_account_chip_$accountId');

  final AccountChipPlace place;

  /// Optional custom uppercase label (`"PAID WITH"`, `"PAID FROM"`,
  /// `"GOES INTO"`, `"CARD"`, `"PAYS FROM"`). Defaults to
  /// [defaultAccountChipsLabelForPlace].
  final String? label;

  /// Whether to render the uppercase label above the chip wrap (`true` by default).
  final bool showLabel;

  final String? selectedAccountId;
  final ValueChanged<String?>? onSelected;

  /// When `true` (default), tapping an already-selected account chip clears the
  /// selection (`onSelected(null)`).
  final bool allowDeselect;

  /// Optional explicit account list (used by deterministic gallery previews and
  /// isolated unit/golden mounts; live screens leave this `null` to watch
  /// [v3FilteredAccountsProvider]).
  final List<LocalAccount>? accountsOverride;

  /// Optional custom handler for `"+ Add account"` (defaults to calling
  /// [openAddAccount] with [defaultAddAccountKindForPlace]).
  final Future<String?> Function(
    BuildContext context,
    AccountKind defaultKind,
  )? onAddAccountOverride;

  /// Optional chips rendered before the account chips (e.g. `UPI`).
  final List<Widget> leadingChips;

  /// Optional chips rendered after the account chips and before `"+ Add account"`
  /// (e.g. `Cash`, `Bank transfer`).
  final List<Widget> beforeAddAccountChips;

  /// Whether saving a new account from `"+ Add account"` pushes that account's
  /// detail page immediately (`V3.5e` item 5).
  ///
  /// Defaults to `onSelected == null` so standalone `"+ Add account"` chips open
  /// the newly saved account page directly while form pickers (`onSelected != null`)
  /// select the newly added chip inside the open form.
  final bool? openAccountPageOnSave;

  final V3ToastHostState? toastHost;

  const V3AccountChips({
    super.key,
    required this.place,
    this.label,
    this.showLabel = true,
    this.selectedAccountId,
    this.onSelected,
    this.allowDeselect = true,
    this.accountsOverride,
    this.onAddAccountOverride,
    this.leadingChips = const <Widget>[],
    this.beforeAddAccountChips = const <Widget>[],
    this.openAccountPageOnSave,
    this.toastHost,
  });

  Future<AccountKind?> _resolveAddedAccountKind(
    BuildContext context,
    String accountId,
  ) async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final fromProvider = container.read(v3RawAccountByIdProvider(accountId));
      if (fromProvider != null) {
        return AccountKind.tryFromWire(fromProvider.kind);
      }
      final db = container.read(appDatabaseProvider);
      final fromDb = await db.getAccountById(accountId);
      if (fromDb != null) {
        return AccountKind.tryFromWire(fromDb.kind);
      }
    } catch (_) {
      // Standalone widget tests without an open SQLite database or ProviderScope
      // fall through cleanly.
    }
    return null;
  }

  Future<void> _handleAddAccountTap(BuildContext context) async {
    final defaultKind = defaultAddAccountKindForPlace(place);
    final String? createdId;
    if (onAddAccountOverride != null) {
      createdId = await onAddAccountOverride!(context, defaultKind);
    } else {
      // V3.16g: where both fit, the + asks "A card / An account" first.
      final both = place.acceptsBanks && place.acceptsCards;
      createdId = await openAddAccount(
        context,
        kind: both ? null : defaultKind,
        toastHost: toastHost,
      );
    }
    if (createdId == null || createdId.isEmpty || !context.mounted) {
      return;
    }

    final addedKind = await _resolveAddedAccountKind(context, createdId);
    if (addedKind == null || place.acceptsKind(addedKind)) {
      onSelected?.call(createdId);
    }

    final shouldOpenPage = openAccountPageOnSave ?? (onSelected == null);
    if (shouldOpenPage && context.mounted) {
      await openAccountPage(
        context,
        createdId,
        fallbackKind: addedKind ?? defaultKind,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<LocalAccount> accounts =
        accountsOverride ?? ref.watch(v3FilteredAccountsProvider);
    final entries = buildAccountChipsForPlace(
      place: place,
      accounts: accounts,
      selectedAccountId: selectedAccountId,
    );

    final resolvedLabel =
        (label ?? defaultAccountChipsLabelForPlace(place)).trim().toUpperCase();

    final chipWidgets = <Widget>[
      ...leadingChips,
      for (final entry in entries)
        if (!entry.isAddAccountChip && entry.account != null)
          V3AccountChipItem(
            key: accountChipKey(entry.account!.id),
            entry: entry,
            onTap: onSelected == null
                ? null
                : () {
                    if (entry.isSelected) {
                      if (allowDeselect) {
                        onSelected!(null);
                      } else {
                        onSelected!(entry.account!.id);
                      }
                    } else {
                      onSelected!(entry.account!.id);
                    }
                  },
          ),
      ...beforeAddAccountChips,
      V3AddAccountChip(
        key: addAccountChipKey,
        onTap: () => _handleAddAccountTap(context),
      ),
    ];

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final wrapWidget = Wrap(
      key: wrapKey,
      spacing: V3Space.sm,
      runSpacing: textScale > 1.2 ? V3Space.navPadding : 0.0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: chipWidgets,
    );

    if (!showLabel || resolvedLabel.isEmpty) {
      return wrapWidget;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          resolvedLabel,
          key: labelKey,
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.sm),
        wrapWidget,
      ],
    );
  }
}
