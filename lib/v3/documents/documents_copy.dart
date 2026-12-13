import '../../sync/db/app_database.dart';
import 'paper_file_store.dart' show PaperFileLimits;

// Words for the Documents pages (`V3.8h`). Copy comes from the frames
// (486:33563, 486:33676, 486:33719, 486:33795, 486:36175) and the handoff
// prototype (`03-prototype/src/wave2.js`). Lines marked NO-FRAME have neither
// and are listed in the report.

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Papers count as "coming up" this many days ahead (`V3.8g`).
const int kPaperComingUpDays = 90;

/// The date shows in burnt at this many days or fewer (`V3.8h` item 3).
const int kPaperUrgentDays = 30;

/// `'YYYY-MM-DD'` to a local date, or null.
DateTime? parsePaperDate(String? key) {
  if (key == null) return null;
  final p = key.split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// "22 Nov".
String paperDayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "22 Nov 2026".
String paperFullDate(DateTime d) => '${paperDayMonth(d)} ${d.year}';

/// Whole days from [today] to [endsOn] (negative once it has passed).
int paperDaysLeft(DateTime endsOn, DateTime today) {
  final a = DateTime.utc(today.year, today.month, today.day);
  final b = DateTime.utc(endsOn.year, endsOn.month, endsOn.day);
  return b.difference(a).inDays;
}

bool paperIsUrgent(int daysLeft) => daysLeft <= kPaperUrgentDays;

bool paperIsComingUp(int daysLeft) => daysLeft <= kPaperComingUpDays;

String _inDays(int n) => n == 1 ? 'in 1 day' : 'in $n days';

/// "19 papers · locked" (486:33563).
String paperCountLine(int n) =>
    '$n ${n == 1 ? 'document' : 'documents'} · locked';

/// "19 papers · 3 due" over the stack (692:44177); no due part when none is.
String paperStackCountLine(int n, int due) {
  final base = '$n ${n == 1 ? 'document' : 'documents'}';
  return due == 0 ? base : '$base · $due due';
}

/// "4 papers · 1 private" (486:33563); an empty folder says "Empty"
/// (prototype).
String folderCountLine(int papers, int private) {
  if (papers == 0) return 'Empty';
  final base = '$papers ${papers == 1 ? 'document' : 'documents'}';
  return private == 0 ? base : '$base · $private private';
}

/// "3 papers" under a folder's name (486:33676).
String folderPapersLine(int n) => '$n ${n == 1 ? 'document' : 'documents'}';

/// The plain line under a "Coming up" row (486:33563).
String paperComingUpLine(LocalPaper p, {required DateTime today}) {
  final ends = parsePaperDate(p.endsOn);
  if (ends == null) return '';
  final days = paperDaysLeft(ends, today);
  final renews = p.kind == 'renews';
  // NO-FRAME: the past and same-day lines.
  if (days < 0) return 'Ran out on ${paperFullDate(ends)}.';
  if (days == 0) return renews ? 'Renews today.' : 'Ends today.';
  if (renews) {
    final who = p.visibility == 'both' ? 'you both' : 'you';
    return 'Renews ${_inDays(days)}. Cove reminds $who.';
  }
  return 'Ends ${_inDays(days)}.';
}

/// "Both of you" / "Only you" (486:33676).
String paperSeesWords(LocalPaper p) =>
    p.visibility == 'both' ? 'Both of you' : 'Only you';

/// "Renews 22 Nov 2026 · Both of you" (486:33676). Soon or past: "Renews" /
/// "Ends"; later: "Valid till" (prototype).
String paperFolderRowLine(LocalPaper p, {required DateTime today}) {
  final ends = parsePaperDate(p.endsOn);
  final parts = <String>[];
  if (ends != null) {
    final days = paperDaysLeft(ends, today);
    final date = paperFullDate(ends);
    if (days < 0) {
      parts.add('Ran out on $date'); // NO-FRAME
    } else if (paperIsComingUp(days)) {
      parts.add('${p.kind == 'renews' ? 'Renews' : 'Ends'} $date');
    } else {
      parts.add('Valid till $date');
    }
  }
  parts.add(paperSeesWords(p));
  return parts.join(' · ');
}

/// "Both of you · Renews 22 Nov 2026" under a paper in an open folder
/// (692:44242, prototype `dkPaper`): who sees it, then the date with its
/// kind's word ("Renews" for a paper that renews, else "Ends").
String paperStackRowLine(LocalPaper p, {required DateTime today}) {
  final who = p.visibility == 'both' ? 'Both of you' : 'Just you';
  final ends = parsePaperDate(p.endsOn);
  if (ends == null) return who;
  final date = paperFullDate(ends);
  // NO-FRAME: a paper that has run out keeps the folder page's words.
  if (paperDaysLeft(ends, today) < 0) return '$who · Ran out on $date';
  return '$who · ${p.kind == 'renews' ? 'Renews' : 'Ends'} $date';
}

/// What a screen reader says for a paper in an open folder, one sentence:
/// "Car insurance, both of you, renews 22 Nov 2026, due soon" (`V3.19b`).
String paperStackRowSemantics(LocalPaper p, {required DateTime today, required bool dueSoon}) {
  String lower(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);
  return [
    p.name,
    for (final part in paperStackRowLine(p, today: today).split(' · ')) lower(part),
    if (dueSoon) 'due soon',
  ].join(', ');
}

/// The date block's caps label: "RENEWS" / "ENDS" (486:33719).
String paperDateCaps(LocalPaper p, int daysLeft) {
  if (daysLeft < 0) return 'RAN OUT'; // NO-FRAME
  return p.kind == 'renews' ? 'RENEWS' : 'ENDS';
}

/// The date block's count: "IN 32 DAYS" (486:33719).
String paperDaysCaps(int daysLeft) {
  // NO-FRAME: today and past.
  if (daysLeft == 0) return 'TODAY';
  if (daysLeft < 0) {
    final n = -daysLeft;
    return n == 1 ? '1 DAY AGO' : '$n DAYS AGO';
  }
  return _inDays(daysLeft).toUpperCase();
}

/// What a screen reader says for the date block: the days in words, never
/// only the colour.
String paperDateSemantics(LocalPaper p, DateTime ends, int daysLeft) {
  final caps = paperDateCaps(p, daysLeft);
  final label = caps[0] + caps.substring(1).toLowerCase();
  final when = daysLeft == 0
      ? 'today'
      : daysLeft < 0
          ? (daysLeft == -1 ? '1 day ago' : '${-daysLeft} days ago')
          : _inDays(daysLeft);
  return '$label ${paperFullDate(ends)}, $when';
}

/// The line under the date (prototype).
String? paperDateLine(LocalPaper p, int daysLeft) {
  if (p.kind == 'renews') {
    return 'Renew it, then add the new policy here. The old one moves to Earlier versions.';
  }
  return daysLeft < 0 ? null : 'Anything wrong with it? Claim before then.';
}

/// "Insurance · added by you, 2 Dec 2025" (486:33719).
String paperSubtitle({
  required String folderName,
  required LocalPaper paper,
  required String viewerId,
  required String partnerName,
}) {
  final by = paper.ownerMemberId == viewerId ? 'you' : partnerName;
  return '$folderName · added by $by, ${paperFullDate(paper.createdAt.toLocal())}';
}

/// "The file is on Saba's phone." (Phase 8 decisions). NO-FRAME.
String paperFileElsewhereLine(String ownerName) => "The file is on $ownerName's phone.";

/// "The file is on Ancy’s phone" (692:46763, `V3.19c`).
String paperFileElsewhereTitle(String ownerName) => 'The file is on $ownerName’s phone';

/// "It shows here once Ancy’s phone is online." (692:46763).
String paperFileElsewhereWhen(String ownerName) => 'It shows here once $ownerName’s phone is online.';

/// A policy that has run out (692:46763, prototype `dv_paperOut`).
const String kPaperRanOutTitle = 'This policy has ended.';
const String kPaperRanOutLine = 'Add the new one so Cove reminds you next year.';

/// "RAN OUT ON 22 NOV".
String paperRanOutCaps(DateTime ends) => 'RAN OUT ON ${paperDayMonth(ends).toUpperCase()}';

/// What a screen reader says for the caps: "Ran out on 22 Nov 2026."
String paperRanOutSentence(DateTime ends) => 'Ran out on ${paperFullDate(ends)}.';

/// The section of a paper's older versions (692:46904).
const String kPaperEarlierVersions = 'Earlier versions';

/// Under Add the new policy (692:46904).
const String kPaperRenewLine = 'The new one goes on top. This one moves to Earlier versions.';

/// "2025 policy": the year the version ran till (692:46904). PROPOSED: a
/// paper that does not renew, or a version with no date, keeps "Added
/// 2 Dec 2025".
String paperVersionTitle(LocalPaperVersion v, {required bool renews}) {
  final ends = parsePaperDate(v.endsOn);
  if (renews && ends != null) return '${ends.year} policy';
  return 'Added ${paperFullDate(v.addedAt.toLocal())}';
}

/// "22 Nov 2024 to 22 Nov 2025 · 3 pages" (692:46904). [startsOn] is the end
/// of the version before it; without one (the oldest) the line says
/// "Until 22 Nov 2024" (PROPOSED).
String paperVersionLine(LocalPaperVersion v, {DateTime? startsOn, required int pages}) {
  final ends = parsePaperDate(v.endsOn);
  return [
    if (ends != null)
      startsOn != null ? '${paperFullDate(startsOn)} to ${paperFullDate(ends)}' : 'Until ${paperFullDate(ends)}',
    if (pages > 0) '$pages ${pages == 1 ? 'page' : 'pages'}',
  ].join(' · ');
}

/// NO-FRAME: a file of this phone's paper missing after a restore (`V3.8g`).
const String kPaperFileDidNotComeBack = 'The file did not come back';

/// "Policy PDF · 3 pages" (486:33719); a photo says "Photo" (prototype).
String paperFileLabel(List<LocalPaperFile> files, {required bool insurance}) {
  final n = files.length;
  final pdf = files.any((f) => f.mime == PaperFileLimits.pdf);
  if (pdf) {
    final base = insurance ? 'Policy PDF' : 'PDF';
    return n > 1 ? '$base · $n pages' : base;
  }
  return n > 1 ? 'Photos · $n pages' : 'Photo'; // NO-FRAME: "Photos · N pages"
}

/// A file size: "860 KB", "1.2 MB" (`V3.10f`), with a no-break space so
/// the unit never wraps away from its number. NO-FRAME.
String paperSizeLabel(int bytes) {
  const kb = 1024, mb = 1024 * 1024;
  if (bytes < mb) return '${(bytes / kb).ceil()}\u00A0KB';
  final tenths = (bytes * 10 / mb).round();
  final whole = tenths ~/ 10, frac = tenths % 10;
  return frac == 0 ? '$whole\u00A0MB' : '$whole.$frac\u00A0MB';
}

/// The PDF card's title (`V3.10f` item 2): "Policy PDF" in Insurance.
String paperPdfTitle({required bool insurance}) => insurance ? 'Policy PDF' : 'PDF';

/// The PDF card's line under it: "3 pages · 704 KB". [pageCount] is the
/// PDF's own page count when the app can read it (one file); otherwise the
/// count is the number of files. NO-FRAME.
String paperPdfLine(List<LocalPaperFile> files, {int? pageCount}) {
  final n = files.length == 1 && pageCount != null ? pageCount : files.length;
  final size = paperSizeLabel(files.fold<int>(0, (a, f) => a + f.bytes));
  return n > 1 ? '$n pages · $size' : size;
}

/// "Remind me" choices. NO-FRAME except "2 weeks before" (486:33719).
const List<(List<int>, String)> kPaperRemindChoices = [
  ([30, 7], '30 and 7 days before'),
  ([14], '2 weeks before'),
  ([7], '1 week before'),
  (<int>[], "Don't remind me"),
];

String paperRemindLabel(List<int> days) {
  for (final (d, label) in kPaperRemindChoices) {
    if (d.length == days.length && d.every(days.contains)) return label;
  }
  if (days.length == 1) return '${days.first} days before';
  return '${days.join(' and ')} days before';
}

/// A paper name from a picked file's name: "car_insurance-2027.pdf" →
/// "Car insurance 2027".
String suggestPaperName(String? fileName) {
  if (fileName == null) return '';
  var s = fileName.trim();
  final dot = s.lastIndexOf('.');
  if (dot > 0) s = s.substring(0, dot);
  s = s.replaceAll(RegExp(r'[_\-]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty) return '';
  return s[0].toUpperCase() + s.substring(1);
}

/// The add sheet's lock line (486:33795; "you" for Just you, prototype).
String addPaperLockLine({required bool both}) =>
    "Locked with your phone's lock. Add a date and Cove reminds "
    '${both ? 'you both' : 'you'} before it runs out.';

/// An empty field on the read-only paper view (change 27).
const String kPaperNotAdded = 'Not added';
