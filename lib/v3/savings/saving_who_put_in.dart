import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart' show CommitmentWhoPays;
import 'saving_maths.dart';
import 'saving_models.dart';
import '../view/partner_words.dart';

// Each holding says who put in what (`V3.15h`, change log 24).
//
// A holding has no row of its own, so its split is what its put-ins say:
// every entry carries `putInBy` (household words, `you` = the home creator).
// Bring in's "Set amounts" writes one brought-in entry for each person, so a
// real split needs no new column. A joint (`both`) entry counts half each, as
// before. Everything here speaks from the phone's side (`V3.15a`).

/// What a holding's put-ins say about who put them in.
enum V3HoldingWhoKind {
  /// Nothing put in yet.
  none,

  /// Every put-in is the viewer's.
  you,

  /// Every put-in is the other person's.
  ancy,

  /// Every put-in is joint: half each.
  bothHalf,

  /// The two of you put in different amounts (the real split).
  split,
}

/// A holding's Who put it in, from the viewer's side.
@immutable
class V3HoldingWho {
  final V3HoldingWhoKind kind;

  /// What each of you put in (adds up to the holding's Put in).
  final V3WhoPutInBreakdown breakdown;

  const V3HoldingWho({required this.kind, required this.breakdown});

  /// The Details row value: "Both, ₹5,000 each", "You", "Ancy".
  String detailsValue(String partnerName) => switch (kind) {
        V3HoldingWhoKind.you => 'You',
        V3HoldingWhoKind.ancy => partnerName,
        V3HoldingWhoKind.bothHalf =>
          'Both, ₹${formatCoveAmount(breakdown.youAmount)} each',
        V3HoldingWhoKind.split || V3HoldingWhoKind.none => 'Both',
      };
}

SavingPutInBy _viewerWho(String raw, CommitmentWhoPays viewerRole) =>
    savingPutInByForViewerRole(SavingPutInBy.fromWire(raw), viewerRole);

/// Who put [entries] (one holding's) in, from the side of [viewerRole].
V3HoldingWho computeHoldingWho({
  required Iterable<LocalSavingEntry> entries,
  required CommitmentWhoPays viewerRole,
}) {
  final seen = <SavingPutInBy>{};
  for (final e in entries) {
    if (savingAmountInPaise(e.amount) <= 0) continue;
    seen.add(_viewerWho(e.putInBy, viewerRole));
  }
  final breakdown =
      computeWhoPutInBreakdown(entries: entries).forViewerRole(viewerRole);
  final kind = seen.isEmpty || breakdown.totalPaise <= 0
      ? V3HoldingWhoKind.none
      : seen.length > 1
          ? V3HoldingWhoKind.split
          : switch (seen.single) {
              SavingPutInBy.you => V3HoldingWhoKind.you,
              SavingPutInBy.ancy => V3HoldingWhoKind.ancy,
              SavingPutInBy.both => V3HoldingWhoKind.bothHalf,
            };
  return V3HoldingWho(kind: kind, breakdown: breakdown);
}

/// One fund in a person's section of a holding (Figma 692:31141).
@immutable
class V3HoldingFundRow {
  final String title;

  /// "your half", "Ancy’s half", or how it went in ("One-time", "SIP",
  /// "Brought in").
  final String note;
  final int putInPaise;

  /// This fund's part of the holding's worth. Cove keeps one worth per
  /// holding, so a fund's is its share of what was put in.
  final int worthPaise;

  const V3HoldingFundRow({
    required this.title,
    required this.note,
    required this.putInPaise,
    required this.worthPaise,
  });

  int get grownPaise => worthPaise - putInPaise;

  /// "Put in ₹75,000 · your half".
  String get subtitle =>
      'Put in ₹${formatCoveAmount(paiseToSavingRupees(putInPaise))} · $note';

  @override
  bool operator ==(Object other) =>
      other is V3HoldingFundRow &&
      title == other.title &&
      note == other.note &&
      putInPaise == other.putInPaise &&
      worthPaise == other.worthPaise;

  @override
  int get hashCode => Object.hash(title, note, putInPaise, worthPaise);
}

/// One person's section of a holding: "You · 2", "₹1,39,750 now".
@immutable
class V3HoldingPersonFunds {
  final List<V3HoldingFundRow> rows;

  const V3HoldingPersonFunds(this.rows);

  int get worthPaise => rows.fold(0, (s, r) => s + r.worthPaise);
  int get putInPaise => rows.fold(0, (s, r) => s + r.putInPaise);
}

/// The funds each of you holds in [holding], from the side of [viewerRole]:
/// a joint put-in goes half into each section (the home creator takes the odd
/// paisa, as Who put it in does), worth shared by put-in so the two sections
/// add up to the holding's worth.
({V3HoldingPersonFunds viewer, V3HoldingPersonFunds partner})
    computeHoldingPersonFunds({
  required V3HoldingByKind holding,
  required Iterable<ResolvedSavingSip> sips,
  required CommitmentWhoPays viewerRole,
  required String partnerName,
}) {
  final sipById = <String, ResolvedSavingSip>{
    for (final s in sips) s.subscriptionId: s,
  };
  // Household sides: 0 = home creator, 1 = the other person.
  final groups = <int, Map<String, (String, String, int)>>{0: {}, 1: {}};
  final viewerSide = viewerRole == CommitmentWhoPays.ancy ? 1 : 0;

  for (final e in holding.entries) {
    final p = savingAmountInPaise(e.amount);
    if (p <= 0) continue;
    final sip = e.subscriptionRef != null ? sipById[e.subscriptionRef!] : null;
    final note = e.note?.trim() ?? '';
    final title = sip != null && sip.name.trim().isNotEmpty
        ? sip.name.trim()
        : note.isNotEmpty
            ? note
            : e.heldWith.trim().isNotEmpty
                ? e.heldWith.trim()
                : holding.kind.name;
    final who = SavingPutInBy.fromWire(e.putInBy);
    final source = formatSavingEntrySourceLabel(e.source);

    void put(int side, int paise, String rowNote) {
      final key = '$title\u0000$rowNote';
      final prev = groups[side]![key];
      groups[side]![key] = (title, rowNote, (prev?.$3 ?? 0) + paise);
    }

    String halfNote(int side) =>
        side == viewerSide ? 'your half' : '$partnerName’s half';

    switch (who) {
      case SavingPutInBy.you:
        put(0, p, source);
      case SavingPutInBy.ancy:
        put(1, p, source);
      case SavingPutInBy.both:
        final half = p ~/ 2;
        put(0, half + (p - half * 2), halfNote(0));
        put(1, half, halfNote(1));
    }
  }

  final totalPut = groups.values
      .expand((g) => g.values)
      .fold<int>(0, (s, g) => s + g.$3);
  final worth = holding.worthNowPaise;
  var given = 0;
  final rowsBySide = <int, List<V3HoldingFundRow>>{0: [], 1: []};
  final flat = <(int, (String, String, int))>[
    for (final side in [0, 1])
      for (final g in groups[side]!.values) (side, g),
  ];
  for (var i = 0; i < flat.length; i++) {
    final (side, g) = flat[i];
    final w = totalPut <= 0
        ? 0
        : i == flat.length - 1
            ? worth - given
            // Whole rupees; the last fund takes what is left.
            : (g.$3 * worth / totalPut / 100).round() * 100;
    given += w;
    rowsBySide[side]!.add(
      V3HoldingFundRow(
        title: g.$1,
        note: g.$2,
        putInPaise: g.$3,
        worthPaise: w,
      ),
    );
  }
  for (final rows in rowsBySide.values) {
    rows.sort((a, b) => b.putInPaise.compareTo(a.putInPaise));
  }
  final creator = V3HoldingPersonFunds(List.unmodifiable(rowsBySide[0]!));
  final other = V3HoldingPersonFunds(List.unmodifiable(rowsBySide[1]!));
  return viewerSide == 0
      ? (viewer: creator, partner: other)
      : (viewer: other, partner: creator);
}

/// Both: half each, or set amounts (type yours, the other's is the rest).
enum V3PutInSplit { halfEach, setAmounts }

/// Who put a brought-in holding in, from the viewer's side (Bring in › one
/// kind, Figma 692:32197).
@immutable
class V3WhoPutInDraft {
  final SavingPutInBy who;
  final V3PutInSplit split;

  /// What the viewer typed under Set amounts.
  final String rawYours;

  const V3WhoPutInDraft({
    this.who = SavingPutInBy.both,
    this.split = V3PutInSplit.halfEach,
    this.rawYours = '',
  });

  V3WhoPutInDraft copyWith({
    SavingPutInBy? who,
    V3PutInSplit? split,
    String? rawYours,
  }) =>
      V3WhoPutInDraft(
        who: who ?? this.who,
        split: split ?? this.split,
        rawYours: rawYours ?? this.rawYours,
      );

  bool get isSetAmounts =>
      who == SavingPutInBy.both && split == V3PutInSplit.setAmounts;

  /// What the viewer typed, in paise (`0` when empty).
  int get yoursPaise {
    final clean = rawYours.replaceAll(RegExp(r'[^0-9.]'), '');
    final v = double.tryParse(clean);
    if (v == null || !v.isFinite || v < 0) return 0;
    return savingAmountInPaise(v);
  }

  /// Typed more than the holding's put-in: refused.
  bool isTooMuchFor(int totalPaise) => isSetAmounts && yoursPaise > totalPaise;

  /// The viewer's part and the other person's of [totalPaise].
  ({int viewerPaise, int partnerPaise}) splitOf(int totalPaise) {
    switch (who) {
      case SavingPutInBy.you:
        return (viewerPaise: totalPaise, partnerPaise: 0);
      case SavingPutInBy.ancy:
        return (viewerPaise: 0, partnerPaise: totalPaise);
      case SavingPutInBy.both:
        final yours = split == V3PutInSplit.setAmounts
            ? (yoursPaise > totalPaise ? totalPaise : yoursPaise)
            : totalPaise ~/ 2;
        return (viewerPaise: yours, partnerPaise: totalPaise - yours);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is V3WhoPutInDraft &&
      who == other.who &&
      split == other.split &&
      rawYours == other.rawYours;

  @override
  int get hashCode => Object.hash(who, split, rawYours);
}

// NO-FRAME: the You / Ancy lines in Bring in, from the prototype (V3.15h).
/// The line under the You or Ancy tile (prototype `wave6.js` bringIn).
String whoPutInOneLine(SavingPutInBy who, String partnerName) =>
    who == SavingPutInBy.ancy
        ? 'All ${partnerMidSentence(partnerName)}’s. You see it too.'
        : 'All yours. $partnerName sees it too.';

/// The line under Both (Figma 692:32197; prototype for Half each).
String whoPutInBothLine(V3PutInSplit split, String partnerName) =>
    split == V3PutInSplit.setAmounts
        ? 'Type yours. $partnerName’s is the rest. '
            'Cove counts each of you separately from today.'
        : 'Half each of what you put in. '
            'Cove counts each of you separately from today.';

// NO-FRAME: the refusal line in Bring in › Set amounts (V3.15h).
/// PROPOSED (no frame): typing more than the put-in, worded like "Paid EMIs
/// can’t exceed …".
String whoPutInTooMuchLine(int totalPaise) =>
    'Yours can’t exceed ₹${formatCoveAmount(paiseToSavingRupees(totalPaise))}.';
