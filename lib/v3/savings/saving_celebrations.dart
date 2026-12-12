import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/providers/active_home_provider.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/commitment_backfill.dart' show CommitmentWhoPays;
import '../home/home_headline.dart' show HomeNowWidgetRef;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';

// =============================================================================
// Savings celebrations: goal reached and emergency fund full (`V3.6h`).
// Pure rules and read models; the pages live in v3_saving_celebration_page.dart.
// =============================================================================

/// `true` for a gift-type goal ("Amma & Appa’s gift"), whose celebration and
/// reached card use the gift wording (`486:26221`, `486:24808`).
bool isV3GiftGoalName(String name) =>
    RegExp(r'\bgift\b', caseSensitive: false).hasMatch(name);

enum V3SavingCelebrationKind { goalReached, fundFull }

/// Everything the celebration page and its top card say (`486:26221`,
/// `486:26244`). The card fields are `null` when there is nothing to act on
/// (a fund already sized for three months).
@immutable
class V3SavingCelebrationData {
  final String goalId;
  final V3SavingCelebrationKind kind;
  final String goalName;
  final String? localPhotoPath;
  final String eyebrow;
  final String title;
  final String proofLine;
  final String? cardTitle;
  final String? cardBody;
  final String? primaryLabel;
  final String? secondaryLabel;
  final String? footer;

  /// What "Mark it used" takes out of Savings.
  final double usedAmount;

  /// What "Raise it to" sets the fund's amount to.
  final double? raiseTo;

  /// Identifies this reaching of this goal: a raised amount reached again
  /// gets a new key, so "Not yet" only hides the card for this one.
  final String actedKey;

  const V3SavingCelebrationData({
    required this.goalId,
    required this.kind,
    required this.goalName,
    required this.localPhotoPath,
    required this.eyebrow,
    required this.title,
    required this.proofLine,
    required this.cardTitle,
    required this.cardBody,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.footer,
    required this.usedAmount,
    required this.raiseTo,
    required this.actedKey,
  });

  bool get isFundFull => kind == V3SavingCelebrationKind.fundFull;
  bool get hasCard => cardTitle != null && primaryLabel != null;
}

String _fullAmount(double rupees) =>
    '₹${formatCoveAmount(rupees, compact: false)}';
String _shortAmount(double rupees) =>
    '₹${formatCoveAmount(rupees, compact: true)}';

int _monthIndex(String key) =>
    int.parse(key.substring(0, 4)) * 12 + int.parse(key.substring(5, 7));

/// Months from the first put in to the month the goal was reached, both
/// counted ("put in over 10 months", Apr 2026 to Jan 2027).
int savingGoalMonthsToReach(V3GoalMaths goal) {
  final reached = goal.reachedOnDateKey;
  if (reached == null || reached.length < 7) return 0;
  String? first;
  for (final e in goal.entries) {
    if (e.amount <= 0 || e.source == SavingEntrySource.used.wireValue) continue;
    if (e.onDate.length < 7) continue;
    if (first == null || e.onDate.compareTo(first) < 0) first = e.onDate;
  }
  if (first == null) return 0;
  final n = _monthIndex(reached) - _monthIndex(first) + 1;
  return n < 1 ? 1 : n;
}

/// Builds the celebration for a reached, open goal, or `null` when the goal
/// is not reached or already closed (`V3.6h` items 1 and 3).
V3SavingCelebrationData? computeSavingCelebrationData({
  required V3GoalMaths goal,
  V3EmergencyFundSummary? fund,
  required bool hasPartner,
  required String partnerName,
  required SavingPutInBy viewer,
}) {
  if (!goal.isReached || goal.isClosed) return null;
  final reachedKey = goal.reachedOnDateKey ?? goal.goal.reachedOn;
  final dateCaps = reachedKey != null && isValidSavingDateKey(reachedKey)
      ? formatSavingDayMonthFullYear(reachedKey).toUpperCase()
      : null;
  final actedKey = '${goal.id}|${goal.targetPaise}|${reachedKey ?? ''}';

  if (goal.isEmergencyFund) {
    final f = (fund != null && fund.goal.id == goal.id) ? fund : null;
    final about = f?.fundFullAboutCoverageLine;
    final suggest = f != null && f.shouldSuggestRaise;
    String? body;
    if (suggest) {
      final forWho = hasPartner ? ' for you two' : '';
      body = 'Three months is ${_shortAmount(f.sizedForYou)}$forWho.';
      if (goal.everyMonthPaise > 0) {
        body +=
            ' Keep the same ${_fullAmount(goal.everyMonth)} SIP and '
            'Cove moves the goal.';
      }
    }
    return V3SavingCelebrationData(
      goalId: goal.id,
      kind: V3SavingCelebrationKind.fundFull,
      goalName: goal.name,
      localPhotoPath: null,
      eyebrow: dateCaps == null
          ? 'EMERGENCY FUND'
          : 'EMERGENCY FUND · $dateCaps',
      title: 'Your emergency fund is full',
      proofLine:
          '${_fullAmount(goal.putIn)} put away.'
          '${about != null ? ' $about' : ''}',
      cardTitle: suggest ? 'Go for three months?' : null,
      cardBody: body,
      primaryLabel: suggest ? f.celebrationRaiseButtonLabel : null,
      secondaryLabel: suggest ? f.keepButtonLabel : null,
      footer: hasPartner ? '$partnerName sees this too.' : null,
      usedAmount: goal.putIn,
      raiseTo: suggest ? f.sizedForYou : null,
      actedKey: actedKey,
    );
  }

  final gift = isV3GiftGoalName(goal.name);
  final months = savingGoalMonthsToReach(goal);
  final over = months > 0
      ? ' over $months ${months == 1 ? 'month' : 'months'}'
      : '';
  String? footer;
  if (hasPartner) {
    final owner = SavingPutInBy.fromWire(goal.goal.putInBy);
    footer = switch (owner) {
      SavingPutInBy.both => 'You both see this.',
      _ when owner == viewer => 'Your goal. You both see this.',
      _ => '$partnerName’s goal. You both see this.',
    };
  }
  return V3SavingCelebrationData(
    goalId: goal.id,
    kind: V3SavingCelebrationKind.goalReached,
    goalName: goal.name,
    localPhotoPath: goal.localPhotoPath,
    eyebrow: dateCaps == null ? 'GOAL REACHED' : 'GOAL REACHED · $dateCaps',
    title: gift ? 'The gift is ready' : 'You did it',
    proofLine: '${goal.name}: ${_fullAmount(goal.putIn)} put in$over.',
    cardTitle: gift ? 'Bought it?' : 'Done with it?',
    cardBody:
        'Mark it used. Cove closes the goal and takes '
        '${_fullAmount(goal.putIn)} out of Savings.',
    primaryLabel: 'Mark it used',
    secondaryLabel: 'Not yet',
    footer: footer,
    usedAmount: goal.putIn,
    raiseTo: null,
    actedKey: actedKey,
  );
}

// =============================================================================
// "Not yet" / "Keep ₹3L": acted on, kept on this phone
// =============================================================================

/// Celebrations a person has answered with "Not yet", "Keep it saved" or
/// "Keep ₹3L" on this phone, keyed by [V3SavingCelebrationData.actedKey].
/// "Mark it used" and "Raise it" need no entry: they close or un-reach the
/// goal through V3.6a, which syncs.
class V3SavingCelebrationActedNotifier extends Notifier<Set<String>> {
  static const String prefKeyPrefix = 'v3_saving_celebration_acted_';
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};

  static void resetTestState() => _cache.clear();

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    unawaited(_hydrate(homeId));
    return _cache[homeId] ?? const <String>{};
  }

  Future<Set<String>> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('$prefKeyPrefix$homeId');
      // Read the cache after the await: a key marked meanwhile must stay.
      final merged = Set<String>.unmodifiable(<String>{
        ...?_cache[homeId],
        ...?saved,
      });
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) state = merged;
      return merged;
    } catch (_) {
      return _cache[homeId] ?? const <String>{};
    }
  }

  Future<void> markActed(String key) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<String>.unmodifiable(<String>{
      ...(_cache[homeId] ?? state),
      key,
    });
    _cache[homeId] = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$prefKeyPrefix$homeId', next.toList());
    } catch (_) {}
  }
}

final v3SavingCelebrationActedProvider =
    NotifierProvider<V3SavingCelebrationActedNotifier, Set<String>>(
      V3SavingCelebrationActedNotifier.new,
    );

/// The viewer as a Savings putter ("you" or "ancy").
SavingPutInBy _viewerPutInBy(CommitmentWhoPays role) =>
    role == CommitmentWhoPays.ancy ? SavingPutInBy.ancy : SavingPutInBy.you;

/// The celebration for one goal, whether or not it was acted on.
final v3SavingCelebrationForGoalProvider =
    Provider.family<V3SavingCelebrationData?, String>((ref, goalId) {
      final goal = ref.watch(v3GoalMathsByIdProvider(goalId));
      if (goal == null) return null;
      final partnerRaw = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
      return computeSavingCelebrationData(
        goal: goal,
        fund: goal.isEmergencyFund
            ? ref.watch(v3EmergencyFundSummaryProvider)
            : null,
        hasPartner: ref.watch(activeHomeHasPartnerProvider),
        partnerName: (partnerRaw != null && partnerRaw.isNotEmpty)
            ? partnerRaw
            : 'Ancy',
        viewer: _viewerPutInBy(ref.watch(v3ViewerCommitmentRoleProvider)),
      );
    });

/// The card on top of a goal page until acted on (`V3.6h` item 5).
final v3SavingCelebrationCardForGoalProvider =
    Provider.family<V3SavingCelebrationData?, String>((ref, goalId) {
      final data = ref.watch(v3SavingCelebrationForGoalProvider(goalId));
      if (data == null || !data.hasCard) return null;
      if (ref.watch(v3SavingCelebrationActedProvider).contains(data.actedKey)) {
        return null;
      }
      return data;
    });

/// The one celebration card on top of Savings: the first reached goal not
/// yet acted on, in the goals' order (`V3.6h` item 5).
final v3SavingCelebrationCardProvider = Provider<V3SavingCelebrationData?>((
  ref,
) {
  for (final goal in ref.watch(v3ActiveGoalsMathsProvider)) {
    if (!goal.isReached) continue;
    final data = ref.watch(v3SavingCelebrationCardForGoalProvider(goal.id));
    if (data != null) return data;
  }
  return null;
});

// =============================================================================
// The trigger, after a write (`V3.6h` item 4)
// =============================================================================

/// Goals a write took across their amount, waiting for the page that opened
/// the sheet to present them once the sheet has closed.
abstract final class V3SavingCrossings {
  static final List<String> _pending = <String>[];

  static List<String> get pendingGoalIds => List.unmodifiable(_pending);

  static void resetTestState() => _pending.clear();

  static void note(String goalId) {
    if (!_pending.contains(goalId)) _pending.add(goalId);
  }

  static List<String> take() {
    final out = List<String>.of(_pending);
    _pending.clear();
    return out;
  }
}

/// Call after an instalment, a one-time saving or a typed put-in amount is
/// written for [goalId]. When put in went from [beforePaise] to [afterPaise]
/// across the amount, writes the shown-on record (`reachedOn`, synced, which
/// also sends the partner the goal-reached notice) and notes the goal for
/// its celebration. A goal another phone already recorded is not raised again.
Future<SavingMutationResult?> recordSavingGoalCrossing({
  required WidgetRef ref,
  required String goalId,
  required int beforePaise,
  required int afterPaise,
}) async {
  final goal = ref.read(v3GoalMathsByIdProvider(goalId));
  if (goal == null) return null;
  return recordSavingGoalCrossingFor(
    repo: ref.read(savingsRepositoryProvider),
    goal: goal,
    beforePaise: beforePaise,
    afterPaise: afterPaise,
    now: ref.homeNow(),
  );
}

/// [recordSavingGoalCrossing] for a goal already read.
Future<SavingMutationResult?> recordSavingGoalCrossingFor({
  required SavingsRepository repo,
  required V3GoalMaths goal,
  required int beforePaise,
  required int afterPaise,
  required DateTime now,
}) async {
  final crossed = savingGoalCrossesLine(
    targetPaise: goal.targetPaise,
    beforePaise: beforePaise,
    afterPaise: afterPaise,
    alreadyShown: goal.goal.reachedOn != null,
    isClosed: goal.isClosed,
  );
  if (!crossed) return null;
  final result = await repo.closeGoal(
    id: goal.id,
    closeGoalNow: false,
    reachedOn: formatSavingDateKey(DateTime(now.year, now.month, now.day)),
    reachedPutInAmount: paiseToSavingRupees(afterPaise),
    nowOverride: now,
  );
  V3SavingCrossings.note(goal.id);
  return result;
}
