// V3.21g: no screen shows "Partner" as if it were a name. Before a partner
// joins, or while their name is empty, sentences say "your partner".

/// What stands in for a partner with no name, alone or at a sentence start.
const String kYourPartner = 'Your partner';

/// The partner's name, or '' when there is none. The partner profile's
/// placeholder 'Partner' is not a name; the stored value is left as it is.
String partnerNameOf(String? raw) {
  final t = raw?.trim() ?? '';
  return t == 'Partner' ? '' : t;
}

/// The name, or "Your partner" (a sentence start, a label, a value).
String partnerOrYourPartner(String? raw) {
  final name = partnerNameOf(raw);
  return name.isEmpty ? kYourPartner : name;
}

/// [name] inside a sentence: "your partner" in place of "Your partner".
String partnerMidSentence(String name) =>
    name == kYourPartner ? 'your partner' : name;
