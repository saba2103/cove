/// Kind of tracked household account or card (`V3.5a` item 1).
enum AccountKind {
  bank('bank'),
  card('card');

  final String wireValue;
  const AccountKind(this.wireValue);

  static AccountKind? tryFromWire(String? raw) {
    for (final k in AccountKind.values) {
      if (k.wireValue == raw) return k;
    }
    return null;
  }
}

// NO-FRAME: "Current account" (PROPOSED 4). The frames draw the Savings,
// Salary and Current chips and the passbook's "Savings account" and "Salary
// account"; "Current account" follows that pattern.

/// A bank account's Type chip in Add and Edit account (`V3.21q`, schema v25):
/// Savings, Salary or Current. Stored as [wireValue] in `account_type`.
enum AccountType {
  savings('savings', 'Savings account'),
  salary('salary', 'Salary account'),
  current('current', 'Current account');

  final String wireValue;

  /// What the passbook's top row says.
  final String passbookLabel;
  const AccountType(this.wireValue, this.passbookLabel);

  static AccountType? tryFromWire(String? raw) {
    for (final t in AccountType.values) {
      if (t.wireValue == raw) return t;
    }
    return null;
  }
}

/// The schema v25 fields of an `account_*` payload (`V3.21q`), read so that
/// nothing is lost between phones on different builds:
/// - a key that is missing (an alpha.12 phone's payload) keeps [existing*],
///   which is null for a new account;
/// - a key that is present sets the value, and null or an empty note clears
///   it; a type this build does not know keeps what is there.
({String? accountType, String? accountNote, bool? isJoint})
    readAccountV25Fields(
  Map<String, dynamic> payload, {
  String? existingType,
  String? existingNote,
  bool? existingJoint,
}) {
  var type = existingType;
  if (payload.containsKey('account_type')) {
    final raw = payload['account_type'];
    if (raw == null) {
      type = null;
    } else if (raw is String && AccountType.tryFromWire(raw) != null) {
      type = raw;
    }
  }
  var note = existingNote;
  if (payload.containsKey('account_note')) {
    final raw = payload['account_note'];
    note = raw is String && raw.trim().isNotEmpty ? raw.trim() : null;
  }
  var joint = existingJoint;
  if (payload.containsKey('is_joint')) {
    final raw = payload['is_joint'];
    joint = raw is bool ? raw : null;
  }
  return (accountType: type, accountNote: note, isJoint: joint);
}

/// Formats an account or card's chip/detail display label (`V3.5b` item 1 &
/// `V3.5c` items 1–4: `"Bank ··7781"` or `"HDFC Regalia ··4821"`; if [nickname]
/// already ends with [last4], shows the digits once).
String formatAccountDisplayLabel({
  required String nickname,
  required String last4,
  String maskPrefix = '··',
}) {
  final cleanNick = nickname.trim();
  final cleanLast4 = last4.trim();
  if (cleanNick.isEmpty) {
    return '$maskPrefix$cleanLast4';
  }
  for (final sep in <String>['··', '••']) {
    final suffix = '$sep$cleanLast4';
    if (cleanNick.endsWith(suffix)) {
      final stem =
          cleanNick.substring(0, cleanNick.length - suffix.length).trimRight();
      return stem.isEmpty ? '$maskPrefix$cleanLast4' : '$stem $maskPrefix$cleanLast4';
    }
  }
  if (cleanNick.endsWith(cleanLast4)) {
    final stem =
        cleanNick.substring(0, cleanNick.length - cleanLast4.length).trimRight();
    return stem.isEmpty ? '$maskPrefix$cleanLast4' : '$stem $maskPrefix$cleanLast4';
  }
  return '$cleanNick $maskPrefix$cleanLast4';
}

/// Formats the screen-reader accessibility label for an account chip (`V3.5b`
/// item 1: `"Bank, ending 7781, selected"`).
String formatAccountSemanticsLabel({
  required String nickname,
  required String last4,
  bool selected = false,
  bool stopped = false,
}) {
  var cleanNick = nickname.trim();
  for (final suffix in <String>['··$last4', '••$last4', last4]) {
    if (cleanNick.endsWith(suffix)) {
      cleanNick =
          cleanNick.substring(0, cleanNick.length - suffix.length).trimRight();
      break;
    }
  }
  final base = cleanNick.isEmpty
      ? 'Account, ending $last4'
      : '$cleanNick, ending $last4';
  final withStopped = stopped ? '$base, stopped' : base;
  return selected ? '$withStopped, selected' : withStopped;
}
