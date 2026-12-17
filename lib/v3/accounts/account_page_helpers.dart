import '../../sync/db/app_database.dart';
import '../income/income_data.dart';
import 'account_maths.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';

/// Pure copy & layout helpers for the Cove v3 Accounts and cards pages (`V3.5e`:
/// `486:33983`, `486:34073`, `486:34200`, `486:36226`).
abstract final class V3AccountPageHelpers {
  /// Picks the active bank account with the most auto-debits (`> 0`) for the
  /// `"KEEP IN <BANK>"` hero block on `Accounts and cards` (`486:33983` &
  /// `V3.5e` item 1).
  ///
  /// - Tie-breaks equal auto-debit counts by highest `keepInHerePaise`, then
  ///   original list order.
  /// - Returns `null` when there are no active bank accounts or when every
  ///   active bank account has `0` auto-debits (`V3.5e` item 1: *"with no
  ///   auto-debits, leave the block out"*).
  static V3AccountListEntry? pickTopAutoDebitBankEntry(
    Iterable<V3AccountListEntry> activeBanks,
  ) {
    V3AccountListEntry? best;
    var bestCount = 0;
    var bestPaise = 0;

    for (final entry in activeBanks) {
      if (!entry.isBank || entry.isStopped) continue;
      final summary = entry.bankAutoDebits;
      final count = summary?.autoDebitCount ?? 0;
      if (count <= 0) continue;
      final paise = summary?.keepInHerePaise ?? 0;
      if (best == null ||
          count > bestCount ||
          (count == bestCount && paise > bestPaise)) {
        best = entry;
        bestCount = count;
        bestPaise = paise;
      }
    }
    return best;
  }

  /// What to keep for auto-debits across [banks] this month, in paise
  /// (change 79's "KEEP FOR AUTO-DEBITS"; `V3.15f`: the banks in the view).
  static int keepForAutoDebitsPaise(Iterable<V3AccountListEntry> banks) =>
      banks.fold<int>(
        0,
        (sum, e) =>
            sum + (e.isStopped ? 0 : e.bankAutoDebits?.keepInHerePaise ?? 0),
      );

  /// One person's part of a joint account's keep-in-here (`V3.21r`, Phase
  /// 15's "their half"): half each; an odd paisa goes to the viewer so the
  /// two parts add up to the whole.
  static int jointSharePaise(int paise, {required bool viewer}) =>
      viewer ? paise - paise ~/ 2 : paise ~/ 2;

  /// What one person keeps for auto-debits (`V3.21r`): their own accounts in
  /// full and half of each joint one. [viewer] null is Together: every
  /// account in full (as before). Accounts without a Joint owner count as
  /// they always have.
  static int keepForViewPaise(
    Iterable<V3AccountListEntry> banks, {
    bool? viewer,
  }) {
    if (viewer == null) return keepForAutoDebitsPaise(banks);
    var sum = 0;
    for (final e in banks) {
      if (e.isStopped) continue;
      final keep = e.bankAutoDebits?.keepInHerePaise ?? 0;
      if (e.isJoint) {
        sum += jointSharePaise(keep, viewer: viewer);
      } else if (e.isPartnerOwned != viewer) {
        sum += keep;
      }
    }
    return sum;
  }

  /// The banks with auto-debits this month, in list order.
  static List<V3AccountListEntry> autoDebitBanks(
    Iterable<V3AccountListEntry> banks,
  ) => [
    for (final e in banks)
      if (e.isBank &&
          !e.isStopped &&
          (e.bankAutoDebits?.hasAutoDebits ?? false))
        e,
  ];

  /// The one line under the hero (change 79):
  /// - Together: "Yours ₹1,14,459 · Ancy's ₹16,511";
  /// - a person's view (or a home with no partner): "From HDFC ··7781. Salary
  ///   lands on 1 Nov." (the income line only when one bank holds every
  ///   auto-debit and an income covers it).
  static String formatAccountsHeroNote({
    required List<V3AccountListEntry> banks,
    required bool together,
    required String partnerName,
  }) {
    if (together) {
      // V3.21r: a joint account counts half for each of you.
      final mine = keepForViewPaise(banks, viewer: true);
      final theirs = keepForViewPaise(banks, viewer: false);
      return 'Yours ${formatAccountRupees(mine / 100)} · '
          "$partnerName's ${formatAccountRupees(theirs / 100)}";
    }
    final from = autoDebitBanks(banks);
    if (from.isEmpty) return '';
    // PROPOSED (V3.15f): more than one bank joins the names with "and".
    final names = from.map((e) => e.displayLabel).toList();
    final joined = names.length == 1
        ? names.single
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    final covering = from.length == 1
        ? from.single.bankAutoDebits!.firstCoveringIncome
        : null;
    // NO-FRAME: the hero note with more than one bank (V3.15f).
    if (covering == null) return 'From $joined.';
    final name = covering.income.name.trim();
    final isSalary =
        name.toLowerCase() == 'salary' ||
        covering.income.category.trim().toLowerCase() == 'salary';
    final subject = isSalary ? 'Salary' : (name.isEmpty ? 'Income' : name);
    final land =
        '${covering.landingDate.day} ${shortAccountMonthName(covering.landingDate.month)}';
    return 'From $joined. $subject lands on $land.';
  }

  /// Resolves whether [income] belongs to the partner (`Ancy`) rather than the
  /// viewer (`You`).
  static bool isPartnerOwnedIncome({
    required LocalIncome income,
    required String? currentUserId,
    required String? partnerUserId,
    required String? homeCreatorId,
  }) {
    final owner = income.whoUserId.trim();
    if (owner.isEmpty) return false;
    if (partnerUserId != null &&
        partnerUserId.isNotEmpty &&
        owner == partnerUserId) {
      return true;
    }
    final viewerId = currentUserId ?? homeCreatorId;
    if (viewerId != null && viewerId.isNotEmpty) {
      return owner != viewerId && owner != 'local_user';
    }
    return false;
  }

  /// Formats the subline beneath the `"KEEP IN <BANK>"` hero amount on
  /// `Accounts and cards` (`486:33997` & `V3.5e` item 1):
  /// - Covered (`summary.isCovered` with an income landing on or before the
  ///   first auto-debit): `"19 auto-debits. Your salary lands on 1 Nov, so
  ///   you’re covered."` (or `"Ancy’s salary..."` / `"`Name` lands on..."`).
  /// - No income into it (or income lands after the first auto-debit): neutral
  ///   line `"19 auto-debits. First one on 1 Nov."` (flagged in `V3.5e` report
  ///   for Saba/Ancy confirmation).
  static String formatAccountsHeroSubline({
    required BankMonthAutoDebitsSummary summary,
    required String partnerName,
    String? currentUserId,
    String? partnerUserId,
    String? homeCreatorId,
  }) {
    final count = summary.autoDebitCount;
    final countPart = '$count ${count == 1 ? 'auto-debit' : 'auto-debits'}';

    final covering = summary.isCovered ? summary.firstCoveringIncome : null;
    if (covering != null) {
      final landStr =
          '${covering.landingDate.day} ${shortAccountMonthName(covering.landingDate.month)}';
      final partnerInc = isPartnerOwnedIncome(
        income: covering.income,
        currentUserId: currentUserId,
        partnerUserId: partnerUserId,
        homeCreatorId: homeCreatorId,
      );
      final cleanName = covering.income.name.trim();
      final isSalary =
          cleanName.toLowerCase() == 'salary' ||
          covering.income.category.trim().toLowerCase() == 'salary';
      final subject = isSalary
          ? (partnerInc ? '$partnerName’s salary' : 'Your salary')
          : (cleanName.isEmpty ? 'Income' : cleanName);
      return '$countPart. $subject lands on $landStr, so you’re covered.';
    }

    final firstDate = summary.firstAutoDebitDate;
    if (firstDate != null) {
      final firstStr =
          '${firstDate.day} ${shortAccountMonthName(firstDate.month)}';
      return '$countPart. First one on $firstStr.';
    }
    return '$countPart.';
  }

  /// Formats the row subtitle for a bank account on `Accounts and cards`
  /// (`486:34008` `"Yours · 19 auto-debits"`, `486:34016` `"Ancy’s · 1 auto-debit · ₹16,511"`):
  /// - When `isTopHeroBank` is `true`, omits the trailing amount because it is
  ///   already shown in the hero block right above (`05-copy.md` *"Say each fact
  ///   once per page"*).
  /// - When `isTopHeroBank` is `false` and `autoDebitCount > 0`, appends
  ///   `" · ₹<keepInHere>"`.
  /// - When `autoDebitCount == 0`, returns `"Yours · No auto-debits"` (or
  ///   `"<Partner>’s · No auto-debits"`).
  static String formatBankListRowSubtitle({
    required V3AccountListEntry entry,
    required bool isTopHeroBank,
    String currencySymbol = '₹',
  }) {
    if (entry.isStopped) return 'Stopped';
    final ownerWord = entry.isPartnerOwned
        ? entry.ownerBadgeLabel.replaceAll("'", '’')
        : 'Yours';
    final summary = entry.bankAutoDebits;
    final count = summary?.autoDebitCount ?? 0;
    if (count <= 0) {
      return '$ownerWord · No auto-debits';
    }
    final countPart = '$count ${count == 1 ? 'auto-debit' : 'auto-debits'}';
    if (isTopHeroBank) {
      return '$ownerWord · $countPart';
    }
    final amtStr = formatAccountRupees(
      summary!.keepInHere,
      symbol: currencySymbol,
      compact: false,
    );
    return '$ownerWord · $countPart · $amtStr';
  }

  /// Resolves the card row title on `Accounts and cards` (`486:34026`:
  /// nickname by default, falling back to `<Nickname> ··<last4>` only when two
  /// cards share the same case-insensitive nickname).
  static String resolveCardListRowTitle({
    required V3AccountListEntry entry,
    required Iterable<V3AccountListEntry> peerCards,
  }) {
    final nick = entry.account.nickname.trim();
    if (nick.isEmpty) return entry.displayLabel;
    final normalized = nick.toLowerCase();
    var sameNicknameCount = 0;
    for (final peer in peerCards) {
      if (peer.account.nickname.trim().toLowerCase() == normalized) {
        sameNicknameCount++;
        if (sameNicknameCount > 1) return entry.displayLabel;
      }
    }
    return nick;
  }

  /// Formats the header subtitle on a card page (`486:34081` & `V3.5e` item 2:
  /// `"Your card · statement on the 12th"`, `"Ancy’s card · statement on the 12th"`,
  /// `"Your card · statement on the last day"`).
  static String formatCardPageSubtitle({
    required LocalAccount card,
    required bool isPartnerOwned,
    required String partnerName,
  }) {
    final ownerPart = isPartnerOwned ? '$partnerName’s card' : 'Your card';
    if (card.closedAt != null) {
      return '$ownerPart · Stopped';
    }
    final stmtDay = (card.statementDay ?? 1).clamp(0, 31);
    final whenPart = stmtDay == kCardStatementLastDay
        ? 'statement on the last day'
        : 'statement on the ${formatAccountDayOrdinal(stmtDay)}';
    return '$ownerPart · $whenPart';
  }

  /// Resolves `'You'` vs `<partnerName>` (`'Ancy'`) for a spend's `paidBy`
  /// user ID on a card page (`486:34110` `"Gifts · 21 Oct · Ancy"`,
  /// `486:34115` `"Eating out · 20 Oct · You"`).
  static String resolveSpendPayerLabel({
    required String paidByUserId,
    required String partnerName,
    String? currentUserId,
    String? partnerUserId,
    String? homeCreatorId,
  }) {
    final clean = paidByUserId.trim();
    if (clean.isEmpty) return 'You';
    if (partnerUserId != null &&
        partnerUserId.isNotEmpty &&
        clean == partnerUserId) {
      return partnerName;
    }
    final viewerId = currentUserId ?? homeCreatorId;
    if (viewerId != null &&
        viewerId.isNotEmpty &&
        clean != viewerId &&
        clean != 'local_user') {
      return partnerName;
    }
    return 'You';
  }

  /// Formats a spend row subtitle on a card page (`486:34115`:
  /// `"Eating out · 20 Oct · You"`).
  static String formatCardSpendRowSubtitle({
    required CardCycleSpendItem item,
    required String payerLabel,
  }) {
    final datePart =
        '${item.localDate.day} ${shortAccountMonthName(item.localDate.month)}';
    return '${item.cleanCategory} · $datePart · $payerLabel';
  }

  /// The bank account page's sub-line with the schema v25 fields (`V3.21r`,
  /// prototype `wave2.js` `SCREENS.bank`: "Joint, both of you · Joint
  /// savings · For the home"):
  /// - [base] is the line as before ("Yours · salary lands here on the 1st"
  ///   or "Yours · Savings"); with no income going in, a stored Type names
  ///   the type ("Yours · Current");
  /// - a joint account reads "Joint, both of you" in place of the owner;
  /// - a Note is added at the end.
  /// An account with none of them reads exactly as before.
  static String bankPageSubtitleWithFields({
    String? incomeSubtitle,
    required String ownerWord,
    String? storedType,
    bool joint = false,
    String? note,
  }) {
    final type = AccountType.tryFromWire(storedType);
    // NO-FRAME: "Yours · Current" / "Yours · Salary" (PROPOSED 4, V3.21r):
    // the prototype's "<whose> · <type>" with the stored Type.
    final typeWord = type == null ? 'Savings' : accountTypeChipLabel(type);
    final parts = (incomeSubtitle ?? '$ownerWord · $typeWord').split(' · ');
    if (joint) parts[0] = 'Joint, both of you';
    final cleanNote = note?.trim() ?? '';
    if (cleanNote.isNotEmpty) parts.add(cleanNote);
    return parts.join(' · ');
  }

  /// Formats the header subtitle on a bank account page (`486:34208` & `V3.5e`
  /// item 3: `"Yours · salary lands here on the 1st"` — shown **only** when an
  /// active income goes into it, or `"Yours · Stopped"` when stopped).
  static String? formatBankPageIncomeSubtitle({
    required V3AccountListEntry entry,
    required Iterable<LocalIncome> allActiveIncomes,
  }) {
    final ownerWord = entry.isPartnerOwned
        ? entry.ownerBadgeLabel.replaceAll("'", '’')
        : 'Yours';
    if (entry.isStopped) {
      return '$ownerWord · Stopped';
    }

    final summary = entry.bankAutoDebits;
    final landing = summary?.landingIncomes ?? const <BankLandingIncomeItem>[];
    if (landing.isNotEmpty) {
      final first = landing.first;
      final inc = first.income;
      final cleanName = inc.name.trim();
      final isSalary =
          cleanName.toLowerCase() == 'salary' ||
          inc.category.trim().toLowerCase() == 'salary';
      final label = isSalary
          ? 'salary'
          : (cleanName.isEmpty ? 'income' : cleanName);
      if (inc.kind == IncomeKind.monthly.wireValue) {
        final day = (inc.dayOfMonth ?? first.landingDate.day).clamp(1, 31);
        return '$ownerWord · $label lands here on the ${formatAccountDayOrdinal(day)}';
      }
      final dateStr =
          '${first.landingDate.day} ${shortAccountMonthName(first.landingDate.month)}';
      return '$ownerWord · $label lands here on $dateStr';
    }

    // Fallback when a recurring monthly income links to this bank account
    // (e.g. starting next month):
    for (final inc in allActiveIncomes) {
      if (inc.stoppedOn != null || inc.accountRef != entry.id) continue;
      if (inc.kind == IncomeKind.monthly.wireValue) {
        final cleanName = inc.name.trim();
        final isSalary =
            cleanName.toLowerCase() == 'salary' ||
            inc.category.trim().toLowerCase() == 'salary';
        final label = isSalary
            ? 'salary'
            : (cleanName.isEmpty ? 'income' : cleanName);
        final day = (inc.dayOfMonth ?? 1).clamp(1, 31);
        return '$ownerWord · $label lands here on the ${formatAccountDayOrdinal(day)}';
      }
    }

    return null;
  }

  /// Formats the subline beneath `"KEEP IN HERE"` on a bank account page
  /// (`486:34213`: `"for 19 auto-debits in November"`).
  static String formatBankKeepInHereSubline(
    BankMonthAutoDebitsSummary summary,
  ) {
    final count = summary.autoDebitCount;
    if (count <= 0) {
      return 'No auto-debits in ${summary.monthName}';
    }
    final word = count == 1 ? 'auto-debit' : 'auto-debits';
    return 'for $count $word in ${summary.monthName}';
  }

  /// Formats the footer on a bank account page (`486:34405` & `V3.5e` item 3:
  /// `"Cove can’t see the balance. It reminds you to top up on the 28th."`
  /// using the account's own `topUpDay`).
  static String formatBankFooterLine(int topUpDay) {
    final clamped = topUpDay.clamp(1, 31);
    return 'Cove can’t see the balance. '
        'It reminds you to top up on the ${formatAccountDayOrdinal(clamped)}.';
  }

  // ---------------------------------------------------------------------------
  // STATEMENT CHECK CARD, SHEET & CHECKED LINE (`V3.5f` items 1–3; `486:34087`,
  // `486:34128`)
  // ---------------------------------------------------------------------------

  /// Confirmation toast message after `"It matches"` (`V3.5f` item 2:
  /// `"Saved. Checked · Undo"`).
  static const String kStatementCheckedToastMessage = 'Saved. Checked';

  /// Formats the headline on the card-page Statement Check card (`486:34089`:
  /// `"The 12 Oct statement is in."`).
  static String formatStatementCheckCardTitle(CardCycleWindow cycle) =>
      'The ${cycle.statementDateLabel} statement is in.';

  /// Formats the body line on the card-page Statement Check card (`486:34090`:
  /// `"Cove has ₹26,872 for it. Does it match?"`).
  static String formatStatementCheckCardBody({
    required double total,
    String currencySymbol = '₹',
  }) {
    final formatted = formatAccountRupees(
      total,
      symbol: currencySymbol,
      compact: false,
    );
    return 'Cove has $formatted for it. Does it match?';
  }

  /// Formats the heading on the Statement Check sheet (`486:34189`:
  /// `"HDFC Regalia, 12 Oct"`).
  static String formatStatementCheckSheetTitle({
    required LocalAccount card,
    required CardCycleWindow cycle,
  }) {
    final nick = card.nickname.trim();
    final name = nick.isNotEmpty
        ? nick
        : formatAccountDisplayLabel(nickname: card.nickname, last4: card.last4);
    return '$name, ${cycle.statementDateLabel}';
  }

  /// Formats the small green `"Checked"` line replacing the Statement Check
  /// card once a check is settled (`V3.5f` item 3):
  /// - Matched directly: `"12 Oct statement checked · matched"`
  /// - Fixed after `'off'`: `"12 Oct statement checked · something was off, fixed"`
  static String formatStatementCheckedLine({
    required String statementDateLabel,
    required bool wasOffFixed,
  }) {
    final suffix = wasOffFixed ? 'something was off, fixed' : 'matched';
    return '$statementDateLabel statement checked · $suffix';
  }

  /// Resolves the small `"Checked"` line for [details] when its most recent
  /// past statement cycle is settled with `result == 'matches'`, or `null` when
  /// no settled check applies (`V3.5f` items 1 & 3).
  static String? resolveCardStatementCheckedLine(V3CardCycleDetails details) {
    if (details.card.closedAt != null || details.isStatementIn) {
      return null;
    }
    final status = details.statementInStatus;
    final check = status.existingCheck;
    final cycle = status.statementCycle;
    if (check == null || cycle == null) {
      return null;
    }
    if (check.result != StatementCheckResult.matches.wireValue) {
      return null;
    }
    return formatStatementCheckedLine(
      statementDateLabel: cycle.statementDateLabel,
      wasOffFixed: isStatementCheckOffFixed(check),
    );
  }
}
