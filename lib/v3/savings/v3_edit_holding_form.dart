import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../commitments/commitment_providers.dart'
    show v3ViewerCommitmentRoleProvider;
import '../home/home_headline.dart';
import '../income/v3_income_pickers.dart'
    show V3IncomeAmountField, V3IncomeUnderlineTextField;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_data.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'saving_who_put_in.dart';
import 'v3_saving_pickers.dart' show showV3SavingToast;
import 'v3_who_put_in_picker.dart';
import 'v3_saving_sheets.dart'
    show resolveSavingHouseholdContext, v3EmbeddedFormPadding;

/// **Edit `<kind>`** inside a holding's item sheet (V3.14e, change 27; Figma
/// `692:31175` "Edit Mutual funds"; prototype `wave6.js` `SHEETS.editHolding`).
///
/// Held with, Put in so far, Worth today and Who put it in, the tiles of
/// `V3.15c` (You / Ancy / Both, `V3.15h`). Both shows the holding's split as
/// it stands (a Set amounts split from Bring in), or half each. Setting new
/// amounts here is not built: it would split an existing brought-in entry in
/// two, a write Cove does not have yet; Bring in sets them. The frame's SIP rows (Still putting in?) are
/// each SIP's own Edit SIP, one tap away in the view.
///
/// PROPOSED (no schema change, schema stays v22): a holding has no row of
/// its own, so the form writes where the numbers already live:
/// - **Worth today** is a typed value as of today, as Update values does
///   (rate kinds work it out from the rate and do not show it).
/// - **Put in so far** moves the holding's brought-in entry ("what you had
///   before Cove") by the difference; with none, a raise brings one in.
///   It cannot go below what the SIPs and one-time savings put in.
/// - **Held with** goes on the brought-in entry and the kind's SIPs.
/// - **Who put it in** goes on the brought-in entry and the kind's running
///   SIPs, from today. Past one-time savings keep their own.
class V3EditHoldingForm extends ConsumerStatefulWidget {
  static const ValueKey<String> formKey =
      ValueKey<String>('v3_edit_holding_form');
  static const ValueKey<String> heldWithInputKey =
      ValueKey<String>('v3_edit_holding_held_with');
  static const ValueKey<String> putInInputKey =
      ValueKey<String>('v3_edit_holding_put_in');
  static const ValueKey<String> worthInputKey =
      ValueKey<String>('v3_edit_holding_worth');
  /// The line under Who put it in, and its tiles (`V3.15h`).
  static const ValueKey<String> halfEachLineKey = V3WhoPutInKeys.line;
  static ValueKey<String> whoChipKey(SavingPutInBy who) =>
      V3WhoPutInKeys.tile(who);

  final String kindKey;
  final V3ItemForm form;

  const V3EditHoldingForm({
    super.key,
    required this.kindKey,
    required this.form,
  });

  @override
  ConsumerState<V3EditHoldingForm> createState() => _V3EditHoldingFormState();
}

class _V3EditHoldingFormState extends ConsumerState<V3EditHoldingForm> {
  late final TextEditingController _heldWith;
  late final TextEditingController _putIn;
  late final TextEditingController _worth;
  final FocusNode _heldWithFocus = FocusNode();
  final FocusNode _putInFocus = FocusNode();
  final FocusNode _worthFocus = FocusNode();

  late final String _initialHeldWith;
  late final String _initialPutIn;
  late final String _initialWorth;
  late final SavingPutInBy _initialWho;
  late SavingPutInBy _who;
  bool _busy = false;

  V3HoldingByKind get _holding =>
      ref.read(v3HoldingForKindProvider(widget.kindKey));

  /// The newest brought-in entry: the holding's own "what you had".
  LocalSavingEntry? _base(V3HoldingByKind h) {
    LocalSavingEntry? best;
    for (final e in h.entries) {
      if (e.source != SavingEntrySource.bringIn.wireValue || e.amount <= 0) {
        continue;
      }
      if (best == null || e.onDate.compareTo(best.onDate) > 0) best = e;
    }
    return best;
  }

  @override
  void initState() {
    super.initState();
    final h = _holding;
    final base = _base(h);
    _initialHeldWith = base?.heldWith.trim().isNotEmpty == true
        ? base!.heldWith.trim()
        : h.heldWithSummary;
    _initialPutIn = h.netPutInPaise > 0 ? formatSavingAmountForField(h.putIn) : '';
    _initialWorth =
        h.worthNowPaise > 0 ? formatSavingAmountForField(h.worthNow) : '';
    // The form speaks from the phone's side (`V3.15a`). A holding with a
    // real split reads as Both (`V3.15h`).
    final role = ref.read(v3ViewerCommitmentRoleProvider);
    _initialWho = computeHoldingWho(entries: h.entries, viewerRole: role).kind ==
            V3HoldingWhoKind.split
        ? SavingPutInBy.both
        : savingPutInByForViewerRole(
      base != null
          ? SavingPutInBy.fromWire(base.putInBy)
          : (h.activeSips.isNotEmpty
              ? h.activeSips.first.whoPutsIn
              : SavingPutInBy.both),
      role,
    );
    _who = _initialWho;
    _heldWith = TextEditingController(text: _initialHeldWith);
    _putIn = TextEditingController(text: _initialPutIn);
    _worth = TextEditingController(text: _initialWorth);
  }

  @override
  void dispose() {
    _heldWith.dispose();
    _putIn.dispose();
    _worth.dispose();
    _heldWithFocus.dispose();
    _putInFocus.dispose();
    _worthFocus.dispose();
    super.dispose();
  }

  bool get _heldWithChanged => _heldWith.text.trim() != _initialHeldWith;
  bool get _putInChanged => _putIn.text.trim() != _initialPutIn;
  bool get _worthChanged => _worth.text.trim() != _initialWorth;
  bool get _whoChanged => _who != _initialWho;

  /// [_who] as the household's word, for saving (`V3.15a`).
  SavingPutInBy get _storedWho => savingPutInByForViewerRole(
        _who,
        ref.read(v3ViewerCommitmentRoleProvider),
      );
  bool get _changed =>
      _heldWithChanged || _putInChanged || _worthChanged || _whoChanged;

  /// What the SIPs and one-time savings put in: Put in so far cannot go
  /// under it.
  double _floor(V3HoldingByKind h) {
    final base = _base(h);
    return h.putIn - (base?.amount ?? 0);
  }

  bool _valid(V3HoldingByKind h) {
    final putIn = parsePositiveSavingFieldAmount(_putIn.text);
    if (_putInChanged && (putIn == null || putIn < _floor(h))) return false;
    if (_putInChanged && _base(h) == null && putIn! <= h.putIn) return false;
    if (_worthChanged &&
        !h.kind.isRateBased &&
        parsePositiveSavingFieldAmount(_worth.text) == null) {
      return false;
    }
    return true;
  }

  Future<void> _save() async {
    if (_busy) return;
    final h = _holding;
    if (!_changed) {
      widget.form.saved();
      return;
    }
    if (!_valid(h)) return;
    setState(() => _busy = true);
    final repo = ref.read(savingsRepositoryProvider);
    final now = ref.homeNow();
    final today = formatSavingDateKey(DateTime(now.year, now.month, now.day));
    final undos = <Future<void> Function()>[];
    try {
      final base = _base(h);
      final heldWith = _heldWith.text.trim();
      final putIn = parsePositiveSavingFieldAmount(_putIn.text);
      final worth = parsePositiveSavingFieldAmount(_worth.text);
      var worthWritten = false;

      if (base != null && (_putInChanged || _heldWithChanged || _whoChanged)) {
        final res = await repo.editOneTimeSaving(
          id: base.id,
          heldWith: _heldWithChanged ? heldWith : null,
          amount: _putInChanged ? base.amount + (putIn! - h.putIn) : null,
          putInBy: _whoChanged ? _storedWho : null,
          nowOverride: now,
        );
        undos.add(res.undo);
        // The other brought-in entries (a Set amounts split, `V3.15h`) follow
        // the new Who put it in.
        if (_whoChanged) {
          for (final e in h.entries) {
            if (e.id == base.id ||
                e.amount <= 0 ||
                e.source != SavingEntrySource.bringIn.wireValue) {
              continue;
            }
            final more = await repo.editOneTimeSaving(
              id: e.id,
              putInBy: _storedWho,
              nowOverride: now,
            );
            undos.add(more.undo);
          }
        }
      } else if (base == null && _putInChanged) {
        final res = await repo.bringInHoldings(
          onDate: today,
          items: [
            BringInKindInput(
              kindKey: widget.kindKey,
              heldWith: heldWith,
              putInAmount: putIn! - h.putIn,
              worthToday: h.kind.isRateBased ? null : (worth ?? h.worthNow),
              ratePct: h.kind.isRateBased ? h.kind.ratePct : null,
              putInBy: _storedWho,
            ),
          ],
          nowOverride: now,
        );
        worthWritten = !h.kind.isRateBased;
        undos.add(res.undo);
      }

      if (_heldWithChanged || _whoChanged) {
        for (final sip in h.activeSips) {
          final res = await repo.editSip(
            subscriptionId: sip.subscriptionId,
            heldWith: _heldWithChanged ? heldWith : null,
            whoPutsIn: _whoChanged ? _storedWho : null,
            nowOverride: now,
          );
          undos.add(res.undo);
        }
      }

      if (_worthChanged && worth != null && !worthWritten &&
          !h.kind.isRateBased) {
        final res = await repo.recordTypedValues(
          asOn: today,
          items: [TypedKindValueInput(kindKey: widget.kindKey, worth: worth)],
          nowOverride: now,
        );
        undos.add(res.undo);
      }

      if (!mounted) return;
      final host = widget.form.toastHost;
      widget.form.saved();
      showV3SavingToast(
        context: null,
        toastHost: host,
        message: kSavedChangesToastMessage,
        onUndo: () => unawaited(() async {
          for (final undo in undos.reversed) {
            await undo();
          }
        }()),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int? _typedPutInPaise(V3HoldingByKind h) {
    final v = parsePositiveSavingFieldAmount(_putIn.text);
    return v == null ? null : savingAmountInPaise(v);
  }

  /// Under Both: the holding's real split while it stands, else half each.
  ({int viewerPaise, int partnerPaise})? _shownSplit(V3HoldingByKind h) {
    if (_who != SavingPutInBy.both || _putInChanged) return null;
    final who = computeHoldingWho(
      entries: h.entries,
      viewerRole: ref.read(v3ViewerCommitmentRoleProvider),
    );
    if (who.kind != V3HoldingWhoKind.split) return null;
    return (
      viewerPaise: who.breakdown.youPaise,
      partnerPaise: who.breakdown.ancyPaise,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(v3HoldingForKindProvider(widget.kindKey));
    final household = resolveSavingHouseholdContext(ref);
    final form = widget.form;
    form.isChanged = () => _changed;
    form.setSave(_busy || !_valid(h) ? null : () => unawaited(_save()));

    return KeyedSubtree(
      key: V3EditHoldingForm.formKey,
      child: v3EmbeddedFormPadding(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Figma 692:31175: the line under the bar.
            Text(
              'Changes count from today. Past months stay.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.lg),
            V3IncomeUnderlineTextField(
              fieldKey: V3EditHoldingForm.heldWithInputKey,
              capsLabel: 'HELD WITH',
              semanticLabel: 'Held with',
              hintText: 'Groww',
              controller: _heldWith,
              focusNode: _heldWithFocus,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: V3Space.md),
            V3IncomeAmountField(
              fieldKey: V3EditHoldingForm.putInInputKey,
              capsLabel: 'PUT IN SO FAR',
              semanticLabel: 'Put in so far',
              controller: _putIn,
              focusNode: _putInFocus,
              onChanged: (_) => setState(() {}),
            ),
            if (!h.kind.isRateBased) ...[
              const SizedBox(height: V3Space.md),
              V3IncomeAmountField(
                fieldKey: V3EditHoldingForm.worthInputKey,
                capsLabel: 'WORTH TODAY',
                semanticLabel: 'Worth today',
                controller: _worth,
                focusNode: _worthFocus,
                onChanged: (_) => setState(() {}),
              ),
            ],
            if (household.hasPartner) ...[
              const SizedBox(height: V3Space.lg),
              V3WhoPutInPicker(
                draft: V3WhoPutInDraft(who: _who),
                totalPaise: _typedPutInPaise(h),
                partnerName: household.partnerName,
                allowSetAmounts: false,
                shownSplit: _shownSplit(h),
                onChanged: (d) => setState(() => _who = d.who),
              ),
            ],
            const SizedBox(height: V3Space.lg),
          ],
        ),
      ),
    );
  }
}
