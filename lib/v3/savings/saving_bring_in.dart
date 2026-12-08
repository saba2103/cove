import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../../core/utils/uuid_generator.dart';
import '../commitments/commitment_backfill.dart'
    show CommitmentWhoPays, kCommitmentLastDayOfMonth;
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_sheet_helpers.dart';
import 'saving_who_put_in.dart';

/// "Bring in what you have" (`V3.6g`; Figma `486:25903`, `486:25949`,
/// `486:26022`). Pure draft state, the step 3 summary and the single write.

/// One picked kind (step 1 chip).
@immutable
class V3BringInPick {
  final String kindKey;
  final String name;
  final bool isRateBased;
  final double? ratePct;

  /// A `+ New` kind that only exists in this run until Done writes it.
  final bool isCustom;

  /// Worth now of a kind that already has money (`"Add to what's there?"`),
  /// in paise; `0` for a kind that is not yet in.
  final int existingWorthPaise;

  /// Put in so far on that kind, in paise (the line of Add to what's
  /// there?).
  final int existingPutInPaise;

  const V3BringInPick({
    required this.kindKey,
    required this.name,
    this.isRateBased = false,
    this.ratePct,
    this.isCustom = false,
    this.existingWorthPaise = 0,
    this.existingPutInPaise = 0,
  });

  bool get hasMoney => existingWorthPaise > 0;

  factory V3BringInPick.fromKind(
    ResolvedSavingKind kind, {
    int existingWorthPaise = 0,
    int existingPutInPaise = 0,
  }) =>
      V3BringInPick(
        kindKey: kind.key,
        name: kind.name,
        isRateBased: kind.isRateBased,
        ratePct: kind.ratePct,
        existingWorthPaise: existingWorthPaise,
        existingPutInPaise: existingPutInPaise,
      );

  /// A `+ New` kind typed in the flow (a fresh id, written on Done).
  factory V3BringInPick.custom({required String name, double? ratePct}) =>
      V3BringInPick(
        kindKey: generateCoveUuid(),
        name: name,
        isRateBased: ratePct != null && ratePct > 0,
        ratePct: ratePct,
        isCustom: true,
      );
}

/// One entry for a kind (step 2). "Add funds one by one" adds another.
@immutable
class V3BringInEntryDraft {
  final String heldWith;
  final String rawPutIn;
  final String rawWorth;
  final String rawRate;
  final String? maturesOn;

  /// `null` until "Yes, an SIP" or "No, stopped" is tapped.
  final bool? stillPuttingIn;
  final String rawSipAmount;
  final int dueDay;
  final bool lastDay;
  final SavingHowItGoesIn howItGoesIn;
  final String? accountRef;
  final String? goalId;

  /// Who put it in, from the viewer's side (`V3.15h`). Both, half each, by
  /// default.
  final V3WhoPutInDraft who;

  const V3BringInEntryDraft({
    this.heldWith = '',
    this.rawPutIn = '',
    this.rawWorth = '',
    this.rawRate = '',
    this.maturesOn,
    this.stillPuttingIn,
    this.rawSipAmount = '',
    this.dueDay = kDefaultSipDueDay,
    this.lastDay = false,
    this.howItGoesIn = SavingHowItGoesIn.auto,
    this.accountRef,
    this.goalId,
    this.who = const V3WhoPutInDraft(),
  });

  /// A blank entry; rate kinds start with the kind's rate.
  factory V3BringInEntryDraft.blankFor(V3BringInPick pick) =>
      V3BringInEntryDraft(
        rawRate: pick.isRateBased && pick.ratePct != null
            ? formatCleanSavingRate(pick.ratePct!)
            : '',
      );

  V3BringInEntryDraft copyWith({
    String? heldWith,
    String? rawPutIn,
    String? rawWorth,
    String? rawRate,
    String? maturesOn,
    bool clearMaturesOn = false,
    bool? stillPuttingIn,
    String? rawSipAmount,
    int? dueDay,
    bool? lastDay,
    SavingHowItGoesIn? howItGoesIn,
    String? accountRef,
    bool clearAccountRef = false,
    String? goalId,
    bool clearGoalId = false,
    V3WhoPutInDraft? who,
  }) =>
      V3BringInEntryDraft(
        heldWith: heldWith ?? this.heldWith,
        rawPutIn: rawPutIn ?? this.rawPutIn,
        rawWorth: rawWorth ?? this.rawWorth,
        rawRate: rawRate ?? this.rawRate,
        maturesOn: clearMaturesOn ? null : (maturesOn ?? this.maturesOn),
        stillPuttingIn: stillPuttingIn ?? this.stillPuttingIn,
        rawSipAmount: rawSipAmount ?? this.rawSipAmount,
        dueDay: dueDay ?? this.dueDay,
        lastDay: lastDay ?? this.lastDay,
        howItGoesIn: howItGoesIn ?? this.howItGoesIn,
        accountRef: clearAccountRef ? null : (accountRef ?? this.accountRef),
        goalId: clearGoalId ? null : (goalId ?? this.goalId),
        who: who ?? this.who,
      );

  int? get putInPaise => _paise(rawPutIn);
  int? get worthPaise => _paise(rawWorth);
  int? get sipPaise => _paise(rawSipAmount);

  double? get ratePct {
    final v = double.tryParse(rawRate.replaceAll('%', '').trim());
    if (v == null || !v.isFinite || v <= 0 || v > 100) return null;
    return sanitizeSavingRatePct(v);
  }

  bool get wantsSip => stillPuttingIn == true;

  /// Anything typed or chosen (rule 6).
  bool hasInputComparedTo(V3BringInEntryDraft blank) =>
      heldWith.trim().isNotEmpty ||
      rawPutIn.trim().isNotEmpty ||
      rawWorth.trim().isNotEmpty ||
      rawRate.trim() != blank.rawRate.trim() ||
      maturesOn != null ||
      stillPuttingIn != null ||
      who != blank.who;

  /// Put in > 0; worth > 0 (typed kinds) or a rate (rate kinds); an amount
  /// when still putting in.
  bool isCompleteFor(V3BringInPick pick) {
    if (putInPaise == null) return false;
    if (pick.isRateBased) {
      if (ratePct == null) return false;
    } else if (worthPaise == null) {
      return false;
    }
    if (wantsSip && sipPaise == null) return false;
    // Set amounts: yours can't be more than what was put in (`V3.15h`).
    if (who.isTooMuchFor(putInPaise!)) return false;
    return true;
  }

  /// The live chip for typed kinds (`"−₹16,000 · −13%"`), or `null`.
  V3TypedWorthPreview? previewFor(V3BringInPick pick) {
    if (pick.isRateBased) return null;
    final put = putInPaise;
    final worth = worthPaise;
    if (put == null || worth == null) return null;
    return computeTypedValuePreview(putInPaise: put, typedWorthPaise: worth);
  }

  /// Worth today in paise: typed, or the put in for a rate kind (it grows
  /// from today at its rate, `V3.6b`).
  int worthTodayPaiseFor(V3BringInPick pick) =>
      pick.isRateBased ? (putInPaise ?? 0) : (worthPaise ?? 0);

  static int? _paise(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    if (clean.isEmpty) return null;
    final v = double.tryParse(clean);
    if (v == null || !v.isFinite || v <= 0) return null;
    return savingAmountInPaise(v);
  }
}

/// `7.1` / `7` without trailing zeros.
String formatCleanSavingRate(double rate) {
  final s = rate.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// "Next · 4 to add" (`486:25903`).
String formatBringInNextLabel(int pickCount) => 'Next · $pickCount to add';

/// "1 of 4. Add them as one, or fund by fund." (`486:25949`).
String formatBringInKindLine(int kindIndex, int kindCount) =>
    '${kindIndex + 1} of $kindCount. Add them as one, or fund by fund.';

/// "Next · Indian stocks", or "Next · Done" on the last kind (prototype
/// `money.js` `bringIn`).
String formatBringInStepTwoNextLabel(String? nextKindName) =>
    'Next · ${nextKindName ?? 'Done'}';

/// "5th, auto-debit" / "5th, by you" (`486:25949` Due on row).
String formatBringInDueOnValue(V3BringInEntryDraft d) {
  final day = formatSavingDayOrdinal(d.dueDay, lastDay: d.lastDay);
  final how = d.howItGoesIn == SavingHowItGoesIn.auto ? 'auto-debit' : 'by you';
  return '$day, $how';
}

const String kBringInRateLine = 'Cove works the worth out from the rate.';
const String kBringInNegativeLine =
    'Down for now. That’s normal for markets. Cove tracks it from today.';
const String kBringInToastMessage = 'Brought in. Cove keeps count from today';

/// One kind's row on step 3.
@immutable
class V3BringInKindSummary {
  final V3BringInPick pick;
  final int putInPaise;
  final int worthPaise;
  final String heldWith;

  const V3BringInKindSummary({
    required this.pick,
    required this.putInPaise,
    required this.worthPaise,
    required this.heldWith,
  });

  int get grownPaise => worthPaise - putInPaise;

  /// "Put in ₹1,20,000 · Groww".
  String get subLine {
    final put = 'Put in ₹${formatCoveAmount(paiseToSavingRupees(putInPaise))}';
    return heldWith.isEmpty ? put : '$put · $heldWith';
  }

  /// "−₹16,000 · −13%".
  String get growthLine =>
      formatHoldingGrowthLine(grownPaise: grownPaise, putInPaise: putInPaise);
}

/// Step 3 "Here's where you stand" (`486:26022`).
@immutable
class V3BringInSummary {
  final List<V3BringInKindSummary> kinds;
  final int putInPaise;
  final int worthPaise;

  /// Monthly total of the SIPs this run starts.
  final int sipMonthlyPaise;

  const V3BringInSummary({
    required this.kinds,
    required this.putInPaise,
    required this.worthPaise,
    required this.sipMonthlyPaise,
  });

  int get grownPaise => worthPaise - putInPaise;
  bool get isDown => grownPaise < 0;
  bool get isUp => grownPaise > 0;

  /// "You've put away ₹3,20,000. That's the part that's yours to grow."
  String get putAwayLine =>
      'You’ve put away ₹${formatCoveAmount(paiseToSavingRupees(putInPaise))}. '
      'That’s the part that’s yours to grow.';

  /// "−₹35,000 · −11% down, for now" / "+₹5,000 · +9% up" / "+₹0 · 0%".
  String get resultLine {
    final line =
        formatHoldingGrowthLine(grownPaise: grownPaise, putInPaise: putInPaise);
    if (isDown) return '$line down, for now';
    if (isUp) return '$line up';
    return line;
  }

  /// The calm line under the result. The down line with SIPs is the frame's;
  /// the others are new wording (flagged in the `V3.6g` report).
  String get calmLine {
    final sipLine = sipMonthlyPaise > 0
        ? 'You keep putting in '
            '₹${formatCoveAmount(paiseToSavingRupees(sipMonthlyPaise))} a month, '
            'and Cove shows the climb from today.'
        : null;
    if (isDown) {
      return 'Markets are down right now. '
          '${sipLine ?? 'Cove shows the climb from today.'}';
    }
    return sipLine ?? 'Cove keeps count from today.';
  }
}

/// Builds step 3 from the drafts, in pick order. Kinds with no complete entry
/// are left out.
V3BringInSummary computeBringInSummary({
  required List<V3BringInPick> picks,
  required Map<String, List<V3BringInEntryDraft>> drafts,
}) {
  final kinds = <V3BringInKindSummary>[];
  var put = 0;
  var worth = 0;
  var sip = 0;
  for (final pick in picks) {
    final entries = (drafts[pick.kindKey] ?? const <V3BringInEntryDraft>[])
        .where((d) => d.isCompleteFor(pick))
        .toList(growable: false);
    if (entries.isEmpty) continue;
    var kPut = 0;
    var kWorth = 0;
    final held = <String>[];
    for (final d in entries) {
      kPut += d.putInPaise!;
      kWorth += d.worthTodayPaiseFor(pick);
      final hw = d.heldWith.trim();
      if (hw.isNotEmpty && !held.contains(hw)) held.add(hw);
      if (d.wantsSip) sip += d.sipPaise!;
    }
    kinds.add(
      V3BringInKindSummary(
        pick: pick,
        putInPaise: kPut,
        worthPaise: kWorth,
        heldWith: held.join(', '),
      ),
    );
    put += kPut;
    worth += kWorth;
  }
  return V3BringInSummary(
    kinds: kinds,
    putInPaise: put,
    worthPaise: worth,
    sipMonthlyPaise: sip,
  );
}

/// Everything one Done wrote; [undo] removes it all in one step.
@immutable
class V3BringInCommitResult {
  final List<String> customKindKeys;
  final BringInHoldingsResult holdings;
  final List<String> sipIds;
  final Future<void> Function() onUndo;

  const V3BringInCommitResult({
    required this.customKindKeys,
    required this.holdings,
    required this.sipIds,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

/// Writes the run (`V3.6g` item 3): the `+ New` kinds, one bring-in entry per
/// entry and one value snapshot per typed kind (one event), then the SIPs
/// through `addSip` (the `V3.6c` rules).
Future<V3BringInCommitResult> commitBringIn({
  required SavingsRepository repo,
  required List<V3BringInPick> picks,
  required Map<String, List<V3BringInEntryDraft>> drafts,
  required DateTime now,
  required bool hasPartner,
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
}) async {
  final today = DateTime(now.year, now.month, now.day);
  final onDate = formatSavingDateKey(today);
  // The draft speaks from the phone's side; the data in household words
  // (`V3.15a`).
  SavingPutInBy stored(SavingPutInBy w) =>
      savingPutInByForViewerRole(w, viewerRole);

  final undos = <Future<void> Function()>[];
  Future<void> undoAll() async {
    for (final u in undos.reversed) {
      await u();
    }
  }

  try {
    final customKeys = <String>[];
    final items = <BringInKindInput>[];
    final sipEntries = <(V3BringInPick, V3BringInEntryDraft)>[];
    for (final pick in picks) {
      final entries = (drafts[pick.kindKey] ?? const <V3BringInEntryDraft>[])
          .where((d) => d.isCompleteFor(pick))
          .toList(growable: false);
      if (entries.isEmpty) continue;
      if (pick.isCustom) {
        final rate = pick.isRateBased ? entries.first.ratePct : null;
        final res = await repo.addCustomKind(
          id: pick.kindKey,
          name: pick.name,
          ratePct: rate,
          nowOverride: now,
        );
        undos.add(res.undo);
        customKeys.add(pick.kindKey);
      }
      for (final d in entries) {
        final who = hasPartner ? d.who.who : SavingPutInBy.you;
        BringInKindInput item(int putPaise, int? worthPaise, SavingPutInBy w) =>
            BringInKindInput(
              kindKey: pick.kindKey,
              heldWith: d.heldWith.trim(),
              putInAmount: paiseToSavingRupees(putPaise),
              worthToday: worthPaise == null
                  ? null
                  : paiseToSavingRupees(worthPaise),
              ratePct: pick.isRateBased ? d.ratePct : null,
              maturesOn: pick.isRateBased ? d.maturesOn : null,
              putInBy: stored(w),
            );
        final put = d.putInPaise!;
        final worth = pick.isRateBased ? null : d.worthPaise!;
        if (hasPartner && d.who.isSetAmounts) {
          // Set amounts: one brought-in entry for each of you, the worth
          // shared the same way, so each is counted separately from today.
          final split = d.who.splitOf(put);
          final yourWorth = worth == null
              ? null
              : split.partnerPaise == 0
                  ? worth
                  : split.viewerPaise == 0
                      ? 0
                      : (worth * split.viewerPaise / put)
                          .round()
                          .clamp(1, worth - 1);
          if (split.viewerPaise > 0) {
            items.add(item(split.viewerPaise, yourWorth, SavingPutInBy.you));
          }
          if (split.partnerPaise > 0) {
            items.add(
              item(
                split.partnerPaise,
                worth == null ? null : worth - yourWorth!,
                SavingPutInBy.ancy,
              ),
            );
          }
        } else {
          items.add(item(put, worth, who));
        }
        if (d.wantsSip) sipEntries.add((pick, d));
      }
    }

    final holdings = await repo.bringInHoldings(
      onDate: onDate,
      items: items,
      nowOverride: now,
    );
    undos.add(holdings.undo);

    final sipIds = <String>[];
    for (final (pick, d) in sipEntries) {
      final dueDay = d.lastDay ? kCommitmentLastDayOfMonth : d.dueDay;
      final res = await repo.addSip(
        kindKey: pick.kindKey,
        heldWith: d.heldWith.trim(),
        amount: paiseToSavingRupees(d.sipPaise!),
        dueDay: dueDay,
        howItGoesIn: d.howItGoesIn,
        accountRef: d.accountRef,
        whoPutsIn:
            hasPartner ? stored(d.who.who) : SavingPutInBy.you,
        startsOn: computeDefaultSipStartsOnDateKey(
          dueDay: d.dueDay,
          lastDay: d.lastDay,
          today: today,
        ),
        remindDaysBefore: kDefaultSipRemindDaysBefore,
        goalRef: d.goalId,
        nowOverride: now,
      );
      undos.add(res.undo);
      sipIds.add(res.id);
    }

    return V3BringInCommitResult(
      customKindKeys: customKeys,
      holdings: holdings,
      sipIds: sipIds,
      onUndo: undoAll,
    );
  } catch (_) {
    // Never leave half a run behind.
    await undoAll();
    rethrow;
  }
}

/// The frames' sample run (`486:25949`, `486:26022`) for the dev gallery and
/// goldens: four kinds, two still putting in (₹14,000 a month).
abstract final class V3BringInSamples {
  static const V3BringInPick mutualFunds =
      V3BringInPick(kindKey: 'mutual_funds', name: 'Mutual funds');
  static const V3BringInPick indianStocks =
      V3BringInPick(kindKey: 'indian_stocks', name: 'Indian stocks');
  static const V3BringInPick gold = V3BringInPick(kindKey: 'gold', name: 'Gold');
  static const V3BringInPick crypto =
      V3BringInPick(kindKey: 'crypto', name: 'Crypto');
  static const V3BringInPick ppf = V3BringInPick(
    kindKey: 'ppf',
    name: 'PPF',
    isRateBased: true,
    ratePct: 7.1,
  );

  static const List<V3BringInPick> picks = <V3BringInPick>[
    mutualFunds,
    indianStocks,
    gold,
    crypto,
  ];

  static Map<String, List<V3BringInEntryDraft>> drafts({
    String? accountRef,
  }) =>
      <String, List<V3BringInEntryDraft>>{
        'mutual_funds': [
          V3BringInEntryDraft(
            heldWith: 'Groww',
            rawPutIn: '1,20,000',
            rawWorth: '1,04,000',
            stillPuttingIn: true,
            rawSipAmount: '5,000',
            dueDay: 5,
            accountRef: accountRef,
          ),
        ],
        'indian_stocks': const [
          V3BringInEntryDraft(
            heldWith: 'Zerodha',
            rawPutIn: '1,00,000',
            rawWorth: '92,000',
            stillPuttingIn: true,
            rawSipAmount: '9,000',
            dueDay: 10,
          ),
        ],
        'gold': const [
          V3BringInEntryDraft(
            heldWith: 'Digital gold',
            rawPutIn: '56,000',
            rawWorth: '61,000',
            stillPuttingIn: false,
          ),
        ],
        'crypto': const [
          V3BringInEntryDraft(
            heldWith: 'CoinDCX',
            rawPutIn: '44,000',
            rawWorth: '28,000',
            stillPuttingIn: false,
          ),
        ],
      };
}
