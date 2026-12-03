import '../../../core/utils/cove_currency_formatter.dart';
import '../../../sync/db/app_database.dart';
import '../../commitments/commitment_backfill.dart';
import '../../commitments/commitment_data.dart';
import '../time_bought.dart';

// Time bought words (`V3.7j`): the Routines block (486:31291) and the bill
// sheet card (486:31978). Time bought is a reading of the same bills, never a
// new amount, so nothing here changes Money's totals. Every figure is an
// estimate a person typed; the copy says "about".

/// The hint a bill's name earns (decisions list: 22 hours for a cook, 18 for
/// house help), or null. Only offered as a tap-to-use chip; never filled in.
int? timeBoughtHintHours(String name) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return null;
  if (n.contains('cook')) return 22;
  if (n.contains('house help') ||
      n.contains('househelp') ||
      n.contains('maid')) {
    return 18;
  }
  return null;
}

/// `22 hours` (a hint chip's label).
String timeBoughtHintLabel(int hours) =>
    '$hours ${hours == 1 ? 'hour' : 'hours'}';

/// A bill's name inside a sentence: the kinds Cove knows ("House help") read
/// in lower case ("the house help"); anything else as typed.
String timeBoughtNameInSentence(String name) {
  final clean = name.trim();
  return timeBoughtHintHours(clean) != null ? clean.toLowerCase() : clean;
}

String _joinAnd(List<String> parts) => switch (parts.length) {
  0 => '',
  1 => parts.single,
  _ => '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}',
};

/// The bills that buy time, from every bill row on this phone: active ones
/// with typed hours, the most costly first.
TimeBought timeBoughtFromRows(Iterable<LocalSubscription> rows) {
  final bills = [for (final s in rows) ?TimeBoughtBill.fromRow(s)]
    ..sort((a, b) {
      final c = b.monthlyAmount.compareTo(a.monthlyAmount);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
  return TimeBought.of(bills);
}

/// `Cook and house help` (the block's right-hand line), by name.
String timeBoughtNamesLine(TimeBought t) {
  final names = [for (final b in t.bills) b.name.trim()]
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  if (names.isEmpty) return '';
  final parts = [
    names.first,
    for (final n in names.skip(1)) timeBoughtNameInSentence(n),
  ];
  return _joinAnd(parts);
}

/// `₹9,000` for one row (full, like the block's `₹16,500`, so one block never
/// mixes full and short).
String timeBoughtRowAmount(TimeBoughtBill b) =>
    formatCoveAmount(b.monthlyAmount, symbol: '₹');

/// Whether the bill is shared, so the card says "back to you both": a bill
/// not kept private and paid by both. Anything else is "back to you".
bool timeBoughtIsShared(LocalSubscription s, {String? homeCreatorId}) =>
    !s.isPrivate &&
    resolveEffectiveWhoPays(s, homeCreatorId: homeCreatorId) ==
        CommitmentWhoPays.both;

/// The bill sheet's TIME BOUGHT card.
class TimeBoughtCardWords {
  /// `About 22 hours a month, back to you both.`
  final String headline;

  /// `With the house help, ₹16,500 buys you 40 hours.`; null when this is the
  /// only bill that buys time (the headline already says it).
  final String? withOthers;

  const TimeBoughtCardWords({required this.headline, this.withOthers});
}

/// The card for [bill], or null when it buys no time. [all] is every bill
/// that buys time (the sum).
TimeBoughtCardWords? timeBoughtCardWords({
  required LocalSubscription bill,
  required TimeBought all,
  String? homeCreatorId,
}) {
  final own = TimeBoughtBill.fromRow(bill);
  if (own == null) return null;
  final back = timeBoughtIsShared(bill, homeCreatorId: homeCreatorId)
      ? 'back to you both.'
      : 'back to you.';
  final others = [
    for (final b in all.bills)
      if (b.id != bill.id) timeBoughtNameInSentence(b.name),
  ];
  final sum = TimeBought.of([
    own,
    for (final b in all.bills)
      if (b.id != bill.id) b,
  ]);
  return TimeBoughtCardWords(
    headline: '${own.aboutLine}, $back',
    withOthers: others.isEmpty
        ? null
        : 'With the ${_joinAnd(others)}, ${sum.buysLine}.',
  );
}

/// Whether a commitment of [kind] that can buy time (bills only: not loans or
/// subscriptions).
bool canBuyTime(CommitmentKind kind) => kind == CommitmentKind.bill;
