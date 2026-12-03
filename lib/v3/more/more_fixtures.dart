import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../commitments/commitment_fixtures.dart';
import 'more_data.dart';

/// Deterministic More data for Phase 8 (`V3.8a` item 8), shaped like the
/// frames: To-do General (486:33064), To-do Goa packing (486:33108), Mood
/// (486:33228), Mood insights (486:33348), Documents (486:33563), Insurance
/// (486:33676) and Car insurance (486:33719).
///
/// PLACEHOLDER: every name, date, word and figure here comes from the frames,
/// which hold placeholder data (decision 11). They describe the kind of record,
/// not real values. Records the frames do not name (the Groceries item, the
/// papers behind each folder's count, the good things, the expired PUC paper)
/// are placeholder fixture names, not copy.
@immutable
class V3MoreFixture {
  static const String homeId = V3CommitmentFixture.homeId;
  static const String youId = V3CommitmentFixture.viewerUserId;
  static const String ancyId = V3CommitmentFixture.partnerUserId;

  /// "Today" in the frames: Wednesday 21 October 2026 (placeholder).
  static final DateTime now = DateTime(2026, 10, 21, 20, 30);

  final List<LocalList> lists;
  final List<LocalListItem> items;
  final List<LocalMoodEntry> moodEntries;
  final List<LocalGoodThing> goodThings;
  final List<LocalMoodAttachment> moodAttachments;
  final List<LocalDocFolder> folders;
  final List<LocalPaper> papers;
  final List<LocalPaperVersion> paperVersions;
  final List<LocalPaperFile> paperFiles;

  const V3MoreFixture({
    required this.lists,
    required this.items,
    required this.moodEntries,
    required this.goodThings,
    required this.moodAttachments,
    required this.folders,
    required this.papers,
    required this.paperVersions,
    required this.paperFiles,
  });

  /// Day one: no lists, no check-ins, no papers; the eight default folders
  /// exist because every home has them.
  factory V3MoreFixture.dayOne() => V3MoreFixture(
        lists: const [],
        items: const [],
        moodEntries: const [],
        goodThings: const [],
        moodAttachments: const [],
        folders: _defaultFolders(),
        papers: const [],
        paperVersions: const [],
        paperFiles: const [],
      );

  /// The full household on Wed 21 Oct 2026 (placeholder figures).
  factory V3MoreFixture.today() {
    final created = DateTime(2026, 10, 1, 9);

    // --- To-do lists ------------------------------------------------------
    LocalList list(String id, String name, int order) => LocalList(
          id: id,
          homeId: homeId,
          name: name,
          isArchived: false,
          createdAt: created.add(Duration(minutes: order)),
          createdBy: youId,
          sortOrder: order,
        );
    LocalListItem item(
      String id,
      String listId,
      String title,
      int order, {
      String? owner,
      int? estimate,
      bool done = false,
      String by = youId,
    }) =>
        LocalListItem(
          id: id,
          homeId: homeId,
          listId: listId,
          title: title,
          isCompleted: done,
          completedAt: done ? now.subtract(const Duration(hours: 3)) : null,
          completedBy: done ? by : null,
          createdAt: created.add(Duration(hours: order)),
          createdBy: by,
          owner: owner,
          estimateMinutes: estimate,
          sortOrder: order,
        );

    final lists = [
      list('list_general', 'General', 0),
      list('list_groceries', 'Groceries', 1),
      list('list_goa', 'Goa packing', 2),
    ];
    final items = [
      // General: one open with an estimate and an owner, one done.
      item('todo_gas', 'list_general', 'Gas cylinder', 0,
          owner: youId, estimate: 5),
      item('todo_parcel', 'list_general', 'Return the Myntra parcel', 1,
          done: true),
      // Groceries: one open, estimated, no owner (placeholder title).
      item('todo_atta', 'list_groceries', 'Atta, 5 kg', 0,
          estimate: 15, by: ancyId),
      // Goa packing: two open with owners, two done ("2 of 4").
      item('todo_swimwear', 'list_goa', 'Swimwear', 0,
          owner: ancyId, by: ancyId),
      item('todo_powerbank', 'list_goa', 'Power bank', 1, owner: youId),
      item('todo_sunscreen', 'list_goa', 'Sunscreen', 2,
          done: true, by: ancyId),
      item('todo_flipflops', 'list_goa', 'Flip-flops', 3, done: true),
    ];

    // --- Mood: Thu 15 to Wed 21 Oct, both of you ---------------------------
    // Levels follow the frame's "This week" dots; which days are shared is a
    // fixture choice so every state is covered.
    const youLevels = [4, 3, 4, 4, 2, 4, 4];
    const ancyLevels = [3, 4, 4, 4, 3, 4, 4];
    const youShared = [true, true, false, true, true, false, true];
    const ancyShared = [true, false, true, true, true, true, true];
    const words = [
      ['Calm'],
      ['Tired'],
      ['Grateful', 'Calm'],
      ['Motivated'],
      ['Tired'],
      ['Calm'],
      ['Grateful'],
    ];
    final moodEntries = <LocalMoodEntry>[];
    final goodThings = <LocalGoodThing>[];
    for (var i = 0; i < 7; i++) {
      final day = DateTime(2026, 10, 15 + i);
      final date = formatTimeDateKey(day);
      final at = DateTime(2026, 10, 15 + i, 21);
      for (final (member, levels, shared) in [
        (youId, youLevels, youShared),
        (ancyId, ancyLevels, ancyShared),
      ]) {
        final id = 'mood_${member}_$date';
        moodEntries.add(
          LocalMoodEntry(
            id: id,
            homeId: homeId,
            memberId: member,
            date: date,
            level: levels[i],
            fine: levels[i] * 20 - 10,
            feelingsJson: jsonEncode(words[i]),
            line: i == 6 && member == youId ? 'Long day, good evening.' : null,
            isShared: shared[i],
            createdAt: at,
            updatedAt: at,
          ),
        );
        if (i == 6) {
          for (final (pos, text) in [
            (1, 'Cooked lunch at home together'),
            (2, 'Walk after dinner'),
          ]) {
            goodThings.add(
              LocalGoodThing(
                id: goodThingId(id, pos),
                entryId: id,
                position: pos,
                body: text,
              ),
            );
          }
        }
      }
    }
    // A photo on today's line: a local path only (never synced).
    final moodAttachments = [
      LocalMoodAttachment(
        id: 'att_today_photo',
        entryId: 'mood_${youId}_2026-10-21',
        kind: 'photo',
        localPath: 'mood/att_today_photo.enc',
      ),
    ];

    // --- Documents: 19 papers across the eight folders ---------------------
    // Counts and "private" counts follow the Documents frame.
    final folders = _defaultFolders();
    String folder(String key) => defaultDocFolderId(homeId, key);
    final papers = <LocalPaper>[];
    final versions = <LocalPaperVersion>[];
    final files = <LocalPaperFile>[];
    void paper(
      String id,
      String folderKey,
      String name, {
      String owner = youId,
      bool private = false,
      String? endsOn,
      String kind = 'ends',
      List<int> remind = const [30, 7],
      Map<String, Object?> details = const {},
      int pages = 1,
    }) {
      final added = DateTime(2025, 12, 2, 10);
      papers.add(
        LocalPaper(
          id: id,
          homeId: homeId,
          folderId: folder(folderKey),
          name: name,
          ownerMemberId: owner,
          visibility: private ? 'justOwner' : 'both',
          endsOn: endsOn,
          kind: kind,
          remindDaysJson: jsonEncode(remind),
          detailsJson: jsonEncode(details),
          createdAt: added,
          updatedAt: added,
        ),
      );
      final versionId = '${id}_v1';
      versions.add(
        LocalPaperVersion(
          id: versionId,
          paperId: id,
          isCurrent: true,
          addedAt: added,
          endsOn: endsOn,
        ),
      );
      for (var p = 1; p <= pages; p++) {
        files.add(
          LocalPaperFile(
            id: '${versionId}_p$p',
            versionId: versionId,
            position: p,
            localPath: 'papers/${versionId}_p$p.enc',
            bytes: 240000,
            mime: 'application/pdf',
          ),
        );
      }
    }

    // IDs: 4 papers, 1 private.
    paper('paper_ancy_passport', 'ids', "Ancy's passport",
        owner: ancyId, endsOn: '2027-03-04', kind: 'renews');
    paper('paper_your_passport', 'ids', 'Your passport',
        endsOn: '2031-06-12', kind: 'renews');
    paper('paper_aadhaar', 'ids', 'Aadhaar');
    paper('paper_pan', 'ids', 'PAN card', private: true);
    // Insurance: 3 papers, 1 private (the Insurance frame).
    paper('paper_car_insurance', 'insurance', 'Car insurance',
        endsOn: '2026-11-22',
        kind: 'renews',
        remind: const [14],
        pages: 3,
        details: const {
          'insurer': 'ACKO',
          'policyLast4': '4417',
          'covers': 'Hyundai i20',
        });
    paper('paper_health', 'insurance', 'Health insurance, family',
        endsOn: '2027-03-14', kind: 'renews');
    paper('paper_term_life', 'insurance', 'Term life cover',
        private: true, endsOn: '2051-06-30');
    // Education: 2 papers, 1 private.
    paper('paper_degree', 'education', 'Degree certificate');
    paper('paper_marksheet', 'education', 'Marksheets',
        owner: ancyId, private: true);
    // Medical: 3 papers, 1 private.
    paper('paper_blood_report', 'medical', 'Blood report');
    paper('paper_vaccines', 'medical', 'Vaccination record');
    paper('paper_prescription', 'medical', 'Prescription',
        owner: ancyId, private: true);
    // Work: 1 paper, private.
    paper('paper_offer', 'work', 'Offer letter', private: true);
    // Home: 2 papers.
    paper('paper_rent', 'home', 'Rent agreement',
        endsOn: '2027-01-31', kind: 'renews');
    paper('paper_electricity', 'home', 'Electricity connection');
    // Vehicle: 2 papers; the PUC ran out last week (expired).
    paper('paper_rc', 'vehicle', 'Car RC');
    paper('paper_puc', 'vehicle', 'Pollution certificate',
        endsOn: '2026-10-14', kind: 'renews');
    // Warranties: 2 papers; the fridge ends in 54 days (soon).
    paper('paper_fridge', 'warranties', 'Fridge warranty',
        endsOn: '2026-12-14');
    paper('paper_laptop', 'warranties', 'Laptop warranty',
        endsOn: '2026-05-01');

    return V3MoreFixture(
      lists: lists,
      items: items,
      moodEntries: moodEntries,
      goodThings: goodThings,
      moodAttachments: moodAttachments,
      folders: folders,
      papers: papers,
      paperVersions: versions,
      paperFiles: files,
    );
  }

  /// Mood insights as in its frame (486:33348): [today] with Saturday 17
  /// Great for both of you, and three good things on Thu 15 (you), Sat 17
  /// (Ancy) and Mon 19 (you) instead of today's.
  factory V3MoreFixture.moodInsights() {
    final base = V3MoreFixture.today();
    const sat = '2026-10-17';
    final entries = [
      for (final e in base.moodEntries)
        e.date == sat ? e.copyWith(level: 5, fine: 90) : e,
    ];
    LocalGoodThing good(String member, String date, String body) {
      final id = 'mood_${member}_$date';
      return LocalGoodThing(
        id: goodThingId(id, 1),
        entryId: id,
        position: 1,
        body: body,
      );
    }

    return V3MoreFixture(
      lists: base.lists,
      items: base.items,
      moodEntries: entries,
      goodThings: [
        good(youId, '2026-10-15', 'Lyla finally sat on command'),
        good(ancyId, sat, 'Pancakes on the balcony'),
        good(youId, '2026-10-19', 'Amma\u2019s call ran an hour'),
      ],
      moodAttachments: base.moodAttachments,
      folders: base.folders,
      papers: base.papers,
      paperVersions: base.paperVersions,
      paperFiles: base.paperFiles,
    );
  }

  static List<LocalDocFolder> _defaultFolders() => [
        for (var i = 0; i < kDefaultDocFolders.length; i++)
          LocalDocFolder(
            id: defaultDocFolderId(homeId, kDefaultDocFolders[i].$1),
            homeId: homeId,
            name: kDefaultDocFolders[i].$2,
            sortOrder: i,
            isDefault: true,
          ),
      ];

  /// Writes every row into [db] (tests and the gallery).
  Future<void> insertInto(AppDatabase db) async {
    await db.batch((b) {
      b.insertAllOnConflictUpdate(db.localLists, lists);
      b.insertAllOnConflictUpdate(db.localListItems, items);
      b.insertAllOnConflictUpdate(db.localMoodEntries, moodEntries);
      b.insertAllOnConflictUpdate(db.localGoodThings, goodThings);
      b.insertAllOnConflictUpdate(db.localMoodAttachments, moodAttachments);
      b.insertAllOnConflictUpdate(db.localDocFolders, folders);
      b.insertAllOnConflictUpdate(db.localPapers, papers);
      b.insertAllOnConflictUpdate(db.localPaperVersions, paperVersions);
      b.insertAllOnConflictUpdate(db.localPaperFiles, paperFiles);
    });
  }
}
