import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../documents/documents_copy.dart';
import '../documents/documents_providers.dart' show v3PaperViewerIdProvider;
import '../documents/papers_repository.dart';
import '../more/mood/mood_data.dart';
import '../more/mood/mood_providers.dart';
import '../more/more_page_providers.dart' show v3MorePapersProvider;
import '../widgets/v3_avatar_stack.dart' show V3AvatarPerson;
import 'home_headline.dart' show homeClockNowProvider;

// Data for the Mood and Documents Home widgets (`V3.12i`, change 18). Pure
// builders, so the widgets, the Add a widget previews and the tests read the
// same words.

/// The Mood widget (Figma 692:12910): today's face for you and your partner.
@immutable
class V3MoodWidgetData {
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;

  /// Your level today (1 to 5), or null before you check in.
  final int? myLevel;

  /// Your partner's level today, only when they shared it; otherwise null.
  final int? partnerLevel;

  const V3MoodWidgetData({
    required this.viewer,
    this.partner,
    this.myLevel,
    this.partnerLevel,
  });

  bool get checkedIn => myLevel != null;
  bool get hasPartner => partner != null;
  String get _partnerName => partner?.name ?? '';

  /// "How was today?" (burnt) until you check in, then "Today".
  String get line => checkedIn ? 'Today' : 'How was today?';

  /// The caps label, before upper-casing: "Ancy: Good", "You Good · Ancy
  /// Good". With nothing to say: "Check in tonight" (PROPOSED, prototype
  /// `moodWidget()`; NO-FRAME).
  String get label {
    final mine = myLevel == null ? null : moodLevelName(myLevel!);
    final theirs = partnerLevel == null ? null : moodLevelName(partnerLevel!);
    // NO-FRAME: Mood widget, nobody checked in / no partner yet (PROPOSED).
    if (!hasPartner) return mine == null ? 'Check in tonight' : 'You $mine';
    if (mine == null && theirs == null) return 'Check in tonight';
    if (mine == null) return '$_partnerName: $theirs';
    return 'You $mine · $_partnerName ${theirs ?? 'not yet'}';
  }

  /// "Mood: you good, Ancy good." Spelled out, never only the colour.
  String get semanticLabel {
    String word(int? l) => l == null ? 'not yet' : moodLevelName(l).toLowerCase();
    final you = 'you ${word(myLevel)}';
    if (!hasPartner) return 'Mood: $you.';
    return 'Mood: $you, $_partnerName ${word(partnerLevel)}.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3MoodWidgetData &&
      other.viewer.name == viewer.name &&
      other.viewer.avatarUrl == viewer.avatarUrl &&
      other.partner?.name == partner?.name &&
      other.partner?.avatarUrl == partner?.avatarUrl &&
      other.myLevel == myLevel &&
      other.partnerLevel == partnerLevel;

  @override
  int get hashCode => Object.hash(
        viewer.name,
        viewer.avatarUrl,
        partner?.name,
        partner?.avatarUrl,
        myLevel,
        partnerLevel,
      );
}

/// Today's faces from the mood entries on this phone. A partner's face is
/// shown only while their entry for today is shared (the Mood page's rule,
/// `buildMoodWeek`); an entry with no face yet counts as not yet.
V3MoodWidgetData buildMoodWidgetData({
  required List<LocalMoodEntry> entries,
  required String viewerId,
  required String? partnerId,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
  required DateTime today,
}) {
  final key = moodDateKey(today);
  int? mine;
  int? theirs;
  for (final e in entries) {
    if (e.date != key || !moodHasLevel(e.level)) continue;
    if (e.memberId == viewerId) {
      mine = e.level;
    } else if (partner != null &&
        partnerId != null &&
        e.memberId == partnerId &&
        e.isShared) {
      theirs = e.level;
    }
  }
  return V3MoodWidgetData(
    viewer: viewer,
    partner: partner,
    myLevel: mine,
    partnerLevel: theirs,
  );
}

/// The Mood widget's data; null while the entries load.
final v3MoodWidgetDataProvider = Provider<V3MoodWidgetData?>((ref) {
  final entries = ref.watch(v3MoodEntriesProvider).value;
  if (entries == null) return null;
  final people = ref.watch(v3MoodPeopleProvider);
  return buildMoodWidgetData(
    entries: entries,
    viewerId: people.viewerId,
    partnerId: people.hasPartner ? people.partnerId : null,
    viewer: people.viewer,
    partner: people.hasPartner ? people.partner : null,
    today: ref.watch(homeClockNowProvider),
  );
});

/// The Documents widget (Figma 692:12911). Only a paper's name and date come
/// onto Home: nothing from inside a paper (no file, no photo, no details).
@immutable
class V3DocumentsWidgetData {
  /// Papers the viewer can see.
  final int papers;

  /// Papers "Coming up" on the Documents page: within 90 days or past.
  final int dueSoon;

  /// The soonest of them, when [dueSoon] > 0.
  final String? nextName;
  final DateTime? nextDate;
  final int? nextDaysLeft;

  /// "RENEWS" / "ENDS" / "RAN OUT", the Documents page's own word.
  final String? nextVerbCaps;

  const V3DocumentsWidgetData({
    required this.papers,
    this.dueSoon = 0,
    this.nextName,
    this.nextDate,
    this.nextDaysLeft,
    this.nextVerbCaps,
  });

  bool get hasNext => nextDate != null;

  /// "2 due soon · in 32 days". Nothing due: "3 papers"; no papers:
  /// "Nothing here yet" (PROPOSED, prototype `docsWidget()`; NO-FRAME).
  String get line {
    if (hasNext) {
      return '$dueSoon due soon · ${paperDaysCaps(nextDaysLeft!).toLowerCase()}';
    }
    // NO-FRAME: Documents widget, no papers / nothing due soon (PROPOSED).
    return papers == 0 ? 'Nothing here yet' : folderPapersLine(papers);
  }

  /// "CAR INSURANCE RENEWS". Nothing due: "Nothing due soon"; no papers:
  /// "Add a document" (PROPOSED, prototype; NO-FRAME). Upper-cased by the widget.
  String get label {
    if (hasNext) return '$nextName ${nextVerbCaps!}';
    return papers == 0 ? 'Add a document' : 'Nothing due soon';
  }

  String get semanticLabel {
    if (!hasNext) return 'Documents: ${line.toLowerCase()}. ${label.toLowerCase()}.';
    final verb = nextVerbCaps!.toLowerCase();
    final when = paperDaysCaps(nextDaysLeft!).toLowerCase();
    return 'Documents: $nextName $verb ${paperFullDate(nextDate!)}, $when. '
        '$dueSoon due soon.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3DocumentsWidgetData &&
      other.papers == papers &&
      other.dueSoon == dueSoon &&
      other.nextName == nextName &&
      other.nextDate == nextDate &&
      other.nextDaysLeft == nextDaysLeft &&
      other.nextVerbCaps == nextVerbCaps;

  @override
  int get hashCode => Object.hash(
        papers,
        dueSoon,
        nextName,
        nextDate,
        nextDaysLeft,
        nextVerbCaps,
      );
}

/// Uses the Documents page's "Coming up" rule ([papersComingUp]: visible to
/// the viewer, ending within 90 days or already past, soonest first).
V3DocumentsWidgetData buildDocumentsWidgetData({
  required List<LocalPaper> papers,
  required String viewerId,
  required DateTime today,
}) {
  final visible = papers.where((p) => paperVisibleTo(p, viewerId)).length;
  final soon = papersComingUp(papers, viewerId: viewerId, today: today);
  if (soon.isEmpty) return V3DocumentsWidgetData(papers: visible);
  final next = soon.first;
  final date = parsePaperDate(next.endsOn);
  if (date == null) return V3DocumentsWidgetData(papers: visible);
  final days = paperDaysLeft(date, today);
  return V3DocumentsWidgetData(
    papers: visible,
    dueSoon: soon.length,
    nextName: next.name,
    nextDate: date,
    nextDaysLeft: days,
    nextVerbCaps: paperDateCaps(next, days),
  );
}

/// The Documents widget's data; null while the papers load.
final v3DocumentsWidgetDataProvider = Provider<V3DocumentsWidgetData?>((ref) {
  final papers = ref.watch(v3MorePapersProvider).value;
  if (papers == null) return null;
  return buildDocumentsWidgetData(
    papers: papers,
    viewerId: ref.watch(v3PaperViewerIdProvider),
    today: ref.watch(homeClockNowProvider),
  );
});
