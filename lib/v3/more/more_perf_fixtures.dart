import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../../sync/db/app_database.dart';
import 'more_data.dart';
import 'more_fixtures.dart';

/// Heavy More data for the Phase 8 performance benchmarks (`V3.8l` item 4).
///
/// PLACEHOLDER: names, dates and figures are made up to load the pages, not
/// copy. "Today" is [V3MoreFixture.now] (Wed 21 Oct 2026, 8:30 PM).
class V3MorePerfFixtures {
  static const String _home = V3MoreFixture.homeId;
  static const String _you = V3MoreFixture.youId;
  static const String _ancy = V3MoreFixture.ancyId;

  /// To-dos in General (the list the page opens on).
  static const int todoCount = 300;

  /// Of [todoCount], how many are done.
  static const int todoDone = 60;

  /// Days of mood check-ins, both of you (today and the 364 before).
  static const int moodDays = 365;

  /// Papers, all visible to Saba.
  static const int paperCount = 100;

  /// Of [paperCount], how many sit in Insurance (the folder benchmark).
  static const int insurancePapers = 37;

  /// The export's "now": the year's last evening, so "This year" is all of
  /// 2026.
  static final DateTime exportNow = DateTime(2026, 12, 31, 20);

  static final DateTime _created = DateTime(2026, 1, 1, 9);

  static V3MoreFixture _with({
    List<LocalList>? lists,
    List<LocalListItem> items = const [],
    List<LocalMoodEntry> moodEntries = const [],
    List<LocalGoodThing> goodThings = const [],
    List<LocalPaper> papers = const [],
    List<LocalPaperVersion> paperVersions = const [],
  }) {
    final base = V3MoreFixture.dayOne();
    return V3MoreFixture(
      lists: lists ?? V3MoreFixture.today().lists,
      items: items,
      moodEntries: moodEntries,
      goodThings: goodThings,
      moodAttachments: const [],
      folders: base.folders,
      papers: papers,
      paperVersions: paperVersions,
      paperFiles: const [],
    );
  }

  static String? _owner(int i) => switch (i % 4) {
    0 => _you,
    1 => _ancy,
    2 => 'both',
    _ => null,
  };

  /// 300 to-dos in General: 240 open (owners, estimates, due dates mixed),
  /// 60 done.
  static V3MoreFixture todos() {
    final items = <LocalListItem>[
      for (var i = 0; i < todoCount; i++)
        LocalListItem(
          id: 'perf_todo_$i',
          homeId: _home,
          listId: 'list_general',
          title: 'To-do number $i',
          dueDate: i % 5 == 0
              ? DateTime(2026, 10, 22).add(Duration(days: i % 40))
              : null,
          isCompleted: i >= todoCount - todoDone,
          completedAt: i >= todoCount - todoDone
              ? V3MoreFixture.now.subtract(Duration(hours: i % 48))
              : null,
          completedBy: i >= todoCount - todoDone ? _you : null,
          createdAt: DateTime(2026, 10, 1, 9).add(Duration(minutes: i)),
          createdBy: i.isEven ? _you : _ancy,
          owner: _owner(i),
          estimateMinutes: i % 3 == 0 ? 5 + (i % 7) * 5 : null,
          sortOrder: i,
        ),
    ];
    return _with(items: items);
  }

  static const List<List<String>> _words = [
    ['Calm'],
    ['Tired'],
    ['Grateful', 'Calm'],
    ['Motivated'],
    ['Anxious'],
    ['Happy', 'Grateful'],
    ['Stressed', 'Tired'],
  ];

  /// A year of check-ins for both of you (730 entries), a line on every
  /// fifth day, three good things on every third of yours.
  static V3MoreFixture moodYear() {
    final entries = <LocalMoodEntry>[];
    final goods = <LocalGoodThing>[];
    final today = DateTime(2026, 10, 21);
    for (var d = 0; d < moodDays; d++) {
      final day = DateTime(today.year, today.month, today.day - d);
      final date = formatTimeDateKey(day);
      final at = DateTime(day.year, day.month, day.day, 21);
      for (final (m, member) in [(0, _you), (1, _ancy)]) {
        final id = 'mood_${member}_$date';
        final level = 1 + (d * 3 + m * 2 + d ~/ 7) % 5;
        entries.add(
          LocalMoodEntry(
            id: id,
            homeId: _home,
            memberId: member,
            date: date,
            level: level,
            fine: level * 20 - 10,
            feelingsJson: jsonEncode(_words[(d + m) % _words.length]),
            line: d % 5 == 0 ? 'Line for day $d.' : null,
            isShared: (d + m) % 4 != 3,
            createdAt: at,
            updatedAt: at,
          ),
        );
        if (m == 0 && d % 3 == 0) {
          for (var pos = 1; pos <= 3; pos++) {
            goods.add(
              LocalGoodThing(
                id: goodThingId(id, pos),
                entryId: id,
                position: pos,
                body: 'Good thing $pos on day $d',
              ),
            );
          }
        }
      }
    }
    return _with(moodEntries: entries, goodThings: goods);
  }

  /// 100 papers: 37 in Insurance, the rest over the other folders; every
  /// other paper ends on a date (21 within 90 days or past, for "Coming
  /// up"); every fifth of Saba's is private.
  static V3MoreFixture papers() {
    final papers = <LocalPaper>[];
    final versions = <LocalPaperVersion>[];
    final added = DateTime(2025, 12, 2, 10);
    for (var i = 0; i < paperCount; i++) {
      final key = i < insurancePapers
          ? 'insurance'
          : kDefaultDocFolders[i % kDefaultDocFolders.length].$1;
      final owner = i % 4 == 1 ? _ancy : _you;
      final ends = i.isEven
          ? formatTimeDateKey(DateTime(2026, 10, 21 + i * 3 - 30))
          : null;
      papers.add(
        LocalPaper(
          id: 'perf_paper_$i',
          homeId: _home,
          folderId: defaultDocFolderId(_home, key),
          name: 'Document number $i',
          ownerMemberId: owner,
          visibility: owner == _you && i % 5 == 0 ? 'justOwner' : 'both',
          endsOn: ends,
          kind: i % 3 == 0 ? 'renews' : 'ends',
          remindDaysJson: jsonEncode(const [30, 7]),
          detailsJson: jsonEncode(const <String, Object?>{}),
          createdAt: added,
          updatedAt: added,
        ),
      );
      versions.add(
        LocalPaperVersion(
          id: 'perf_paper_${i}_v1',
          paperId: 'perf_paper_$i',
          isCurrent: true,
          addedAt: added,
          endsOn: ends,
        ),
      );
    }
    return _with(papers: papers, paperVersions: versions);
  }

  /// Writes a year (2026) of every exported kind into [db] for one home:
  /// 1460 spends, 12 bills with 12 payments each, 2 monthly and 4 one-time
  /// incomes, 48 savings entries, 300 to-dos, 730 plans, 100 papers, and a
  /// year of mood (which the export never reads).
  static Future<void> insertExportYear(AppDatabase db) async {
    final todo = todos();
    final paper = papers();
    final mood = moodYear();
    await db
        .into(db.localHomes)
        .insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Our home',
            createdAt: _created,
            createdBy: _you,
          ),
        );
    await V3MoreFixture(
      lists: todo.lists,
      items: todo.items,
      moodEntries: mood.moodEntries,
      goodThings: mood.goodThings,
      moodAttachments: const [],
      folders: paper.folders,
      papers: paper.papers,
      paperVersions: paper.paperVersions,
      paperFiles: const [],
    ).insertInto(db);

    const categories = ['groceries', 'eatingOut', 'travel', 'shopping'];
    await db.batch((b) {
      var n = 0;
      for (var d = 0; d < 365; d++) {
        final day = DateTime(2026, 1, 1 + d, 12);
        for (var k = 0; k < 4; k++) {
          b.insert(
            db.localExpenses,
            LocalExpensesCompanion.insert(
              id: 'perf_spend_${n++}',
              homeId: _home,
              title: 'Spend $k, day $d',
              amount: 120.0 + (d * 37 + k * 11) % 900,
              paidBy: k.isEven ? _you : _ancy,
              expenseDate: day.add(Duration(hours: k)),
              createdAt: day,
              category: Value(categories[k]),
              paymentMethod: const Value('upi'),
            ),
          );
        }
      }
      for (var s = 0; s < 12; s++) {
        b.insert(
          db.localSubscriptions,
          LocalSubscriptionsCompanion.insert(
            id: 'perf_bill_$s',
            homeId: _home,
            name: 'Bill $s',
            amount: 499.0 + s * 250,
            nextBillingDate: DateTime(2027, 1, 1 + s),
            createdAt: _created,
            kind: Value(s < 3 ? 'loan' : 'bill'),
          ),
        );
        for (var m = 1; m <= 12; m++) {
          b.insert(
            db.localCommitmentPayments,
            LocalCommitmentPaymentsCompanion.insert(
              id: 'perf_pay_${s}_$m',
              subscriptionId: 'perf_bill_$s',
              dueOn: formatTimeDateKey(DateTime(2026, m, 1 + s)),
              state: 'paid',
              paidOn: Value(formatTimeDateKey(DateTime(2026, m, 1 + s))),
              source: 'exact',
              markedAt: _created,
            ),
          );
        }
      }
      for (final (id, who, kind, starts) in [
        ('perf_salary_you', _you, 'monthly', '2026-01-01'),
        ('perf_salary_ancy', _ancy, 'monthly', '2026-01-01'),
        for (var k = 0; k < 4; k++)
          (
            'perf_one_off_$k',
            k.isEven ? _you : _ancy,
            'one_time',
            formatTimeDateKey(DateTime(2026, 2 + k * 3, 10)),
          ),
      ]) {
        final monthly = kind == 'monthly';
        b.insert(
          db.localIncomes,
          LocalIncomesCompanion.insert(
            id: id,
            homeId: _home,
            name: monthly ? 'Salary' : 'One-off',
            kind: kind,
            category: monthly ? 'salary' : 'other',
            whoUserId: who,
            startsOn: Value(monthly ? starts : null),
            receivedOn: Value(monthly ? null : starts),
            dayOfMonth: Value(monthly ? 1 : null),
            createdAt: _created,
            createdBy: who,
            updatedAt: _created,
            updatedBy: who,
          ),
        );
        b.insert(
          db.localIncomeAmounts,
          LocalIncomeAmountsCompanion.insert(
            incomeId: id,
            effectiveFrom: starts,
            amount: monthly ? 120000 : 25000,
          ),
        );
      }
      for (var m = 1; m <= 12; m++) {
        for (var k = 0; k < 4; k++) {
          b.insert(
            db.localSavingEntries,
            LocalSavingEntriesCompanion.insert(
              id: 'perf_saving_${m}_$k',
              homeId: _home,
              kindKey: const ['ppf', 'sip', 'fd', 'rd'][k],
              amount: 5000.0 + k * 1000,
              onDate: formatTimeDateKey(DateTime(2026, m, 5 + k)),
              source: 'monthly',
              createdAt: _created,
              createdBy: _you,
            ),
          );
        }
      }
      for (var d = 0; d < 365; d++) {
        for (var k = 0; k < 2; k++) {
          final start = DateTime(2026, 1, 1 + d, 9 + k * 8);
          b.insert(
            db.localCalendarEvents,
            LocalCalendarEventsCompanion.insert(
              id: 'perf_plan_${d}_$k',
              homeId: _home,
              title: 'Plan $k, day $d',
              startTime: start,
              endTime: start.add(const Duration(minutes: 45)),
              createdAt: _created,
              createdBy: k.isEven ? _you : _ancy,
            ),
          );
        }
      }
    });
  }
}
