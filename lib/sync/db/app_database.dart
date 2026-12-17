import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import '../../core/storage/app_file_stores.dart' show appDocumentsDirectory;
import 'background_sqlite.dart'
    if (dart.library.js_interop) 'background_sqlite_web.dart';

import '../../v3/commitments/commitment_backfill.dart';

part 'app_database.g.dart';

// --- DRIFT TABLES: SCOPED BY homeId ---

class LocalHomes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get icon => text().nullable()();
  TextColumn get currency => text().withDefault(const Constant('USD'))();
  RealColumn get monthlyBudget => real().nullable()();
  DateTimeColumn get anniversaryDate => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalLists extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();

  // --- Cove v3 More additive column (`V3.8a`, schema v21) ---
  /// Place among the home's lists; back-filled once by `createdAt`. Nullable
  /// with a default, like `owner`, so rows built by hand keep compiling;
  /// readers treat null as 0.
  IntColumn get sortOrder =>
      integer().nullable().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalListItems extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get listId => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get completedBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  TextColumn get owner => text().nullable()();

  // --- Cove v3 More additive columns (`V3.8a`, schema v21) ---
  /// About how long the to-do takes, in minutes; null means no estimate.
  IntColumn get estimateMinutes => integer().nullable()();

  /// Place within its list; back-filled once by `createdAt`. Nullable with a
  /// default (see [LocalLists.sortOrder]); readers treat null as 0.
  IntColumn get sortOrder =>
      integer().nullable().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalSubscriptions extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text().withDefault(const Constant('USD'))();
  TextColumn get billingCycle =>
      text().withDefault(const Constant('monthly'))(); // monthly or annual
  DateTimeColumn get nextBillingDate => dateTime()();
  TextColumn get category => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  TextColumn get paidBy => text().nullable()();
  TextColumn get financedThrough => text().nullable()();
  IntColumn get totalInstallments => integer().nullable()();
  IntColumn get paidInstallments => integer().nullable()();

  // --- Cove v3 Commitments additive columns (`V3.4a`, schema v17) ---
  TextColumn get kind =>
      text().nullable()(); // 'bill' | 'subscription' | 'loan'
  TextColumn get loanType =>
      text().nullable()(); // 'bank' | 'card_emi' | 'merchant_emi'
  TextColumn get lender => text().nullable()();
  IntColumn get dueDay => integer().nullable()(); // 1..31 (31 = last day)
  TextColumn get markedHow => text().nullable()(); // 'auto' | 'manual'
  TextColumn get whoPays => text().nullable()(); // 'you' | 'ancy' | 'both'
  TextColumn get splitJson => text().nullable()(); // custom split when 'both'
  IntColumn get remindDaysBefore => integer().nullable()(); // 0..7
  TextColumn get firstEmiMonth => text().nullable()(); // 'YYYY-MM'
  RealColumn get loanAmount => real().nullable()();
  RealColumn get interestRate => real().nullable()();
  TextColumn get interestKind => text().nullable()(); // 'rate' | 'no_cost'
  RealColumn get boughtFor => real().nullable()();
  TextColumn get loanAccountLast4 => text().nullable()();
  TextColumn get orderNumber => text().nullable()();
  DateTimeColumn get lastCheckedAt => dateTime().nullable()();
  RealColumn get lastAmount => real().nullable()();
  TextColumn get accountRef =>
      text().nullable()(); // Phase 5 (`V3.5a`, schema v18): LocalAccounts.id
  DateTimeColumn get closedAt => dateTime().nullable()();
  TextColumn get closedHow => text().nullable()(); // 'paid_off' | 'early'

  // --- Cove v3 Time additive column (`V3.7a`, schema v20) ---
  /// About how many minutes a month this bill buys back (typed by a person;
  /// null means the bill buys no time).
  IntColumn get timeBoughtMinutesPerMonth => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get title => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text().withDefault(const Constant('USD'))();
  TextColumn get paidBy => text()();
  RealColumn get splitRatio => real().withDefault(const Constant(0.5))();
  DateTimeColumn get expenseDate => dateTime()();
  TextColumn get category => text().nullable()();
  TextColumn get paymentMethod => text().nullable()(); // 'card', 'upi', 'cash'
  BoolColumn get isTransfer => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get accountRef =>
      text().nullable()(); // Phase 5 (`V3.5a`, schema v18): LocalAccounts.id

  @override
  Set<Column> get primaryKey => {id};
}

class LocalHabits extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  TextColumn get cadence => text().withDefault(const Constant('daily'))();
  IntColumn get targetDaysPerWeek => integer().withDefault(const Constant(7))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();

  // --- Cove v3 Time additive columns (`V3.7a`, schema v20) ---
  TextColumn get whenKind => text().nullable().withDefault(
        const Constant('anytime'),
      )(); // 'morning' | 'evening' | 'night' | 'anytime'
  IntColumn get whenMinutes => integer().nullable()(); // 0..1439
  IntColumn get reminderMinutes =>
      integer().nullable()(); // minutes before; 0 = at the time; null = none
  BoolColumn get withBoth =>
      boolean().nullable().withDefault(const Constant(false))();
  TextColumn get customDaysJson => text().nullable()(); // JSON [1..7], 1 = Mon
  TextColumn get startedOn =>
      text().nullable()(); // 'YYYY-MM-DD', back-filled from createdAt
  TextColumn get pausedUntil => text().nullable()(); // 'YYYY-MM-DD'
  DateTimeColumn get stoppedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalHabitCheckins extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get habitId => text()();
  TextColumn get checkinDate => text()(); // YYYY-MM-DD
  TextColumn get memberId => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalCalendarEvents extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime()();
  BoolColumn get isAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get location => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  TextColumn get recurrence => text().nullable()(); // 'daily', 'weekly', 'biweekly', 'monthly', 'yearly'
  TextColumn get owner =>
      text().nullable().withDefault(const Constant('both'))();

  // --- Cove v3 Time additive columns (`V3.7a`, schema v20) ---
  // Booleans and `whenKind` below are nullable with a default, like `owner`,
  // so the many places that build these rows by hand keep compiling; readers
  // treat null as the default.
  BoolColumn get isBigDay =>
      boolean().nullable().withDefault(const Constant(false))();
  IntColumn get reminderMinutes =>
      integer().nullable()(); // minutes before; null = no reminder
  /// Weekdays a `'weekly'` plan repeats on (JSON `[1..7]`, 1 = Mon). Null keeps
  /// the v2 meaning: the start date's weekday. "Weekdays" is `[1,2,3,4,5]`.
  TextColumn get daysJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalRoadmapItems extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalOutboxEvents extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get actorId => text()();
  TextColumn get eventType => text()();
  TextColumn get payloadJson => text()();
  TextColumn get encryptedPayload => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get syncStatus =>
      text().withDefault(const Constant('savedLocally'))(); // savedLocally, syncedToPartner
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalActivityEvents extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get actorId => text()();
  TextColumn get eventType => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get syncStatus =>
      text().withDefault(const Constant('savedLocally'))(); // savedLocally, syncedToPartner
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalNotificationPreferences extends Table {
  TextColumn get id => text().withDefault(const Constant('default'))();
  BoolColumn get muteSubscriptions =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get muteLists => boolean().withDefault(const Constant(false))();
  BoolColumn get muteExpenses =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get muteHabits => boolean().withDefault(const Constant(false))();
  BoolColumn get muteCalendar =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalRoutines extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  TextColumn get daysJson => text()(); // JSON array of day ints: 1=Mon .. 7=Sun
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalRoutineEvents extends Table {
  TextColumn get id => text()();
  TextColumn get routineId => text()();
  TextColumn get homeId => text()();
  TextColumn get title => text()();
  IntColumn get startMinutes => integer()(); // 0 to 1439 (minutes from midnight)
  IntColumn get endMinutes => integer()(); // 0 to 1439
  TextColumn get category => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get owner =>
      text().nullable().withDefault(const Constant('both'))();

  // --- Cove v3 Time additive columns (`V3.7a`, schema v20) ---
  /// `'daily' | 'days' | 'weekly' | 'monthly'`. Back-filled once from the
  /// parent [LocalRoutines.daysJson]; null only on rows a v2 phone writes after
  /// the upgrade, which the same back-fill fills on projection.
  TextColumn get frequency => text().nullable()();
  IntColumn get dayOfMonth => integer().nullable()(); // 1..31, monthly only
  IntColumn get reminderMinutes => integer().nullable()(); // null = none
  BoolColumn get reminderBoth =>
      boolean().nullable().withDefault(const Constant(false))();
  BoolColumn get showOnCalendar =>
      boolean().nullable().withDefault(const Constant(true))();
  BoolColumn get isActive =>
      boolean().nullable().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// One ask between the two of you (`V3.7a`, schema v20): a plan ("Ask Ancy")
/// or a routine handover ("Can you take this?"). Synced via `time_ask_*`.
@TableIndex(
  name: 'idx_local_time_asks_home_status',
  columns: {#homeId, #status},
)
class LocalTimeAsks extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get kind => text()(); // 'plan' | 'handover'
  TextColumn get subjectId => text()(); // plan id or routine event id
  TextColumn get fromMember => text()();
  TextColumn get toMember => text()();
  TextColumn get scope => text().nullable()(); // 'tonight' | 'fromNowOn'
  DateTimeColumn get proposedStart => dateTime().nullable()();
  DateTimeColumn get proposedEnd => dateTime().nullable()();
  TextColumn get status => text().withDefault(
        const Constant('waiting'),
      )(); // 'waiting' | 'accepted' | 'declined' | 'closed'
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get answeredAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// "Done for today" on a routine (`V3.7a`, schema v20). Synced via
/// `routine_tick_set` / `routine_tick_cleared`.
class LocalRoutineTicks extends Table {
  TextColumn get homeId => text()();
  TextColumn get routineEventId => text()();
  TextColumn get date => text()(); // 'YYYY-MM-DD'
  TextColumn get memberId => text()();
  DateTimeColumn get doneAt => dateTime()();

  @override
  Set<Column> get primaryKey => {routineEventId, date, memberId};
}

/// "Skip tonight" on a routine (`V3.7a`, schema v20). Synced via
/// `routine_skip_set` / `routine_skip_cleared`.
class LocalRoutineSkips extends Table {
  TextColumn get homeId => text()();
  TextColumn get routineEventId => text()();
  TextColumn get date => text()(); // 'YYYY-MM-DD'
  TextColumn get skippedBy => text()();
  DateTimeColumn get skippedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {routineEventId, date};
}

/// "Just tonight": the routine belongs to [memberId] on [date] only (`V3.7a`,
/// schema v20). Synced via `routine_owner_override_set` / `_cleared`.
class LocalRoutineOwnerOverrides extends Table {
  TextColumn get homeId => text()();
  TextColumn get routineEventId => text()();
  TextColumn get date => text()(); // 'YYYY-MM-DD'
  TextColumn get memberId => text()();
  DateTimeColumn get setAt => dateTime()();

  @override
  Set<Column> get primaryKey => {routineEventId, date};
}

/// A rest day one person spent on [date] (`V3.7a`, schema v20). Synced via
/// `habit_rest_day_used` / `habit_rest_day_cleared`.
class LocalHabitRestDays extends Table {
  TextColumn get homeId => text()();
  TextColumn get habitId => text().nullable()();
  TextColumn get memberId => text()();
  TextColumn get date => text()(); // 'YYYY-MM-DD'
  DateTimeColumn get usedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {homeId, memberId, date};
}

/// One mood check-in per person per date (`V3.8a`, schema v21). Private by
/// default: only a row with [isShared] true ever produces an outbox event
/// (`mood_entry_saved`); see `lib/v3/more/more_data.dart`.
@TableIndex(
  name: 'idx_local_mood_entries_person_date',
  columns: {#homeId, #memberId, #date},
  unique: true,
)
class LocalMoodEntries extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get memberId => text()();
  TextColumn get date => text()(); // 'YYYY-MM-DD'
  IntColumn get level => integer()(); // 1 (Low) .. 5 (Great)
  IntColumn get fine => integer()(); // 0..100, the slider
  TextColumn get feelingsJson =>
      text().withDefault(const Constant('[]'))(); // JSON list of words
  TextColumn get line => text().nullable()();
  BoolColumn get isShared => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The three good things of a mood entry (`V3.8a`, schema v21). Shared with
/// the entry or not at all.
@TableIndex(
  name: 'idx_local_good_things_entry_position',
  columns: {#entryId, #position},
  unique: true,
)
class LocalGoodThings extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text()();
  IntColumn get position => integer()(); // 1..3
  TextColumn get body => text()(); // the good thing's words

  @override
  Set<Column> get primaryKey => {id};
}

/// A photo or voice note on a mood entry's line (`V3.8a`, schema v21): a path
/// to an encrypted file in the app's private folder. Never synced, never in an
/// outbox event, shared entry or not; it travels only inside the backup.
class LocalMoodAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text()();
  TextColumn get kind => text()(); // 'photo' | 'voice'
  TextColumn get localPath => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A Documents folder (`V3.8a`, schema v21). The eight defaults are made once
/// per home with fixed ids (`AppDatabase.ensureDefaultDocFolders`), so both
/// phones agree on them without syncing.
class LocalDocFolders extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// A paper in Documents (`V3.8a`, schema v21). `visibility` `'both'` syncs its
/// details only (`paper_saved`); `'justOwner'` never syncs. Files live in
/// [LocalPaperVersions] / [LocalPaperFiles] and never sync.
@TableIndex(
  name: 'idx_local_papers_home_folder',
  columns: {#homeId, #folderId},
)
class LocalPapers extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get folderId => text()();
  TextColumn get name => text()();
  TextColumn get ownerMemberId => text()();
  TextColumn get visibility =>
      text().withDefault(const Constant('justOwner'))(); // 'both' | 'justOwner'
  TextColumn get endsOn => text().nullable()(); // 'YYYY-MM-DD'
  TextColumn get kind =>
      text().withDefault(const Constant('ends'))(); // 'ends' | 'renews'
  TextColumn get remindDaysJson =>
      text().withDefault(const Constant('[30,7]'))(); // days before endsOn
  TextColumn get detailsJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One version of a paper (`V3.8a`, schema v21): renewing adds a new current
/// version and keeps the old one as history. Local only.
class LocalPaperVersions extends Table {
  TextColumn get id => text()();
  TextColumn get paperId => text()();
  BoolColumn get isCurrent => boolean().withDefault(const Constant(true))();
  DateTimeColumn get addedAt => dateTime()();
  TextColumn get endsOn => text().nullable()(); // 'YYYY-MM-DD'

  @override
  Set<Column> get primaryKey => {id};
}

/// One page or file of a paper version (`V3.8a`, schema v21): the path of an
/// encrypted file in the app's private folder. Never synced.
class LocalPaperFiles extends Table {
  TextColumn get id => text()();
  TextColumn get versionId => text()();
  IntColumn get position => integer()();
  TextColumn get localPath => text()();
  IntColumn get bytes => integer()();
  TextColumn get mime => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Where one paper file or mood photo / voice note is in its trip between the
/// two phones (`V3.18b`, schema v23). `fileId` is the id of the
/// [LocalPaperFiles] or [LocalMoodAttachments] row. Local only: never in an
/// event, NOT in the backup and NOT in the export
/// ([AppDatabase.notBackedUpTables]). A restored phone starts with it empty
/// and builds its transfers again from the files on disk.
@TableIndex(
  name: 'idx_local_file_transfers_state_next',
  columns: {#state, #nextTryAt},
)
@TableIndex(name: 'idx_local_file_transfers_parent', columns: {#parentId})
class LocalFileTransfers extends Table {
  TextColumn get fileId => text()();
  TextColumn get owner => text()(); // 'paper' | 'mood'
  TextColumn get parentId => text()(); // paper id or mood entry id
  TextColumn get direction => text()(); // 'up' | 'down' | 'remove'
  TextColumn get state => text().withDefault(const Constant('waiting'))();
  // 'waiting' | 'working' | 'failed' | 'done' | 'refused'
  IntColumn get bytes => integer()();
  IntColumn get tries => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastTryAt => dateTime().nullable()();
  DateTimeColumn get nextTryAt => dateTime().nullable()();
  DateTimeColumn get storedAt => dateTime().nullable()(); // 'up' only
  DateTimeColumn get receivedAt => dateTime().nullable()(); // 'up' only
  TextColumn get reason => text().nullable()(); // short code, never user text
  // 'down' (`V3.18c`): the file facts from the `file_stored` event
  // (`StoredFileFacts`), never a name or a path on the phone. 'remove'
  // (`V3.18d`) and 'up' once stored (`V3.18h`):
  // `{"remote_name": "<home_id>/<file_id>"}`.
  TextColumn get factsJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {fileId};
}

class LocalAppliedEvents extends Table {
  TextColumn get id => text()();
  DateTimeColumn get appliedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalDeletedTombstones extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()(); // e.g. 'expense', 'subscription'
  DateTimeColumn get deletedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalCheckinReminders extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  IntColumn get hour => integer()();
  IntColumn get minute => integer()();
  TextColumn get message => text()();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalPets extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(
  name: 'idx_local_pet_tags_record',
  columns: {#recordKind, #recordId},
)
class LocalPetTags extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get petId => text()();
  TextColumn get recordKind =>
      text()(); // 'expense', 'event', 'task', 'habit', 'commitment', 'routine_event'
  TextColumn get recordId => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {petId, recordKind, recordId},
      ];
}

/// Per-person, per-home widget layout for Cove v3 Home (`V3.1e`, schema v13).
///
/// Strictly **LOCAL ONLY**: rows in this table never enter [LocalOutboxEvents]
/// and are never synced over the relay (`"Each of you has your own Home"`).
/// Included automatically in encrypted backups and restores via [allTables] in
/// `BackupSnapshotService`.
class LocalHomeLayouts extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get memberId => text()();
  TextColumn get layoutJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {homeId, memberId},
      ];
}

/// Per-month and per-category household spend budgets for Cove v3 (`V3.2a`,
/// schema v14).
///
/// Shared home data: rows travel through [LocalOutboxEvents],
/// [LocalAppliedEvents], and [LocalDeletedTombstones] across paired devices,
/// and are included automatically in encrypted backups and restores via
/// [allTables] in `BackupSnapshotService`.
class LocalBudgetMonths extends Table {
  TextColumn get homeId => text()();
  TextColumn get month => text()(); // 'YYYY-MM'
  RealColumn get total => real().nullable()();
  TextColumn get categoryJson =>
      text().withDefault(const Constant('{}'))(); // JSON map of categoryId -> amount
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get updatedBy => text()();

  @override
  Set<Column> get primaryKey => {homeId, month};
}

/// Household monthly and one-time income records for Cove v3 (`V3.3a`,
/// schema v15).
///
/// Synced in full across paired devices via [LocalOutboxEvents],
/// [LocalAppliedEvents], and [LocalDeletedTombstones]; `visibility`
/// (`'amount' | 'total'`) is a UI display preference read by V3.3b–V3.3d,
/// not a cryptographic boundary. `accountRef` (Phase 5) is the account the
/// pay goes into; `goalRef` (`V3.6i`) is the goal a one-time income put some
/// aside for ("Put some aside? Optional").
@TableIndex(
  name: 'idx_local_incomes_home',
  columns: {#homeId},
)
class LocalIncomes extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()(); // 'monthly' | 'one_time'
  TextColumn get category => text()(); // 6 canonical + custom categories
  TextColumn get source =>
      text().withDefault(const Constant(''))(); // the "From" text
  TextColumn get whoUserId => text()();
  IntColumn get dayOfMonth =>
      integer().nullable()(); // monthly: 1..31 (29..31 clamp to month end)
  TextColumn get markedHow =>
      text().withDefault(const Constant('auto'))(); // 'auto' | 'manual'
  TextColumn get startsOn => text().nullable()(); // 'YYYY-MM-DD' (monthly)
  TextColumn get stoppedOn => text().nullable()(); // 'YYYY-MM-DD' (nullable)
  TextColumn get receivedOn =>
      text().nullable()(); // 'YYYY-MM-DD' (one_time only)
  TextColumn get visibility =>
      text().withDefault(const Constant('amount'))(); // 'amount' | 'total'
  TextColumn get note => text().nullable()();
  TextColumn get accountRef =>
      text().nullable()(); // Phase 5 (`V3.5a`, schema v18): LocalAccounts.id
  TextColumn get goalRef =>
      text().nullable()(); // V3.6i: LocalSavingGoals.id ("Put some aside")
  // V3.10c (schema v22): which month's budget a monthly credit counts for.
  // 'same_month' (the month it arrives in) | 'next_month' (the month after).
  // Nullable so older rows and fixtures read as 'same_month'.
  TextColumn get paidFor =>
      text().nullable().withDefault(const Constant('same_month'))();
  // V3.10c: first budget month ('YYYY-MM') `paidFor` applies to; earlier
  // months use the other value. Null means every month.
  TextColumn get paidForFrom => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get updatedBy => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Dated effective amounts for [LocalIncomes] (`V3.3a`, schema v15).
///
/// A monthly income's amount for a month is the row with the latest
/// `effectiveFrom` (`'YYYY-MM-DD'`) on or before that month's payday; a
/// one-time income has one row. Changing a monthly amount writes a new row
/// dated from `"New amount from"` and never edits an older row.
class LocalIncomeAmounts extends Table {
  TextColumn get incomeId => text()();
  TextColumn get effectiveFrom => text()(); // 'YYYY-MM-DD'
  RealColumn get amount => real()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  TextColumn get updatedBy => text().nullable()();

  @override
  Set<Column> get primaryKey => {incomeId, effectiveFrom};
}

/// Per-month receipt overrides for [LocalIncomes] (`V3.3a`, schema v15).
///
/// Tracks explicit `'expected' | 'landed' | 'skipped'` states per
/// `(incomeId, month)` (`'YYYY-MM'`), actual `landedOn` (`'YYYY-MM-DD'`),
/// actual `amount` (which may differ from the scheduled amount), and `markedBy`.
class LocalIncomeReceipts extends Table {
  TextColumn get incomeId => text()();
  TextColumn get month => text()(); // 'YYYY-MM'
  TextColumn get state => text()(); // 'expected' | 'landed' | 'skipped'
  TextColumn get landedOn => text().nullable()(); // 'YYYY-MM-DD'
  RealColumn get amount => real().nullable()();
  TextColumn get markedBy => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {incomeId, month};
}

/// Per-person monthly report "Money date" seen marks (`V3.3f`, schema v16).
///
/// Each household member independently marks a `'YYYY-MM'` report as seen.
/// Synced across paired devices via `LocalOutboxEvents` (`money_date_mark_*`)
/// and included in `.covebackup` snapshots via [AppDatabase.allTables].
class LocalMoneyDateMarks extends Table {
  TextColumn get homeId => text()();
  TextColumn get month => text()(); // 'YYYY-MM'
  TextColumn get userId => text()();
  DateTimeColumn get seenAt => dateTime()();

  @override
  Set<Column> get primaryKey => {homeId, month, userId};
}

/// Monthly payday allocations ("Give it a job", `V3.3f`, schema v16).
///
/// Tracks monthly amounts set aside from unplanned regular pay (`status`:
/// `'active' | 'ended'`). `goalRef` is the savings goal the money went to
/// (`LocalSavingGoals.id`, `V3.6i`), `null` for "Pay loans faster". Built in `V3.3f`, written by `V3.3h`, and read by `computePayPlan`
/// / `v3PayPlanForMonthProvider`. Synced via `LocalOutboxEvents`
/// (`pay_allocation_*`) and included in `.covebackup` snapshots.
@TableIndex(
  name: 'idx_local_pay_allocations_home',
  columns: {#homeId},
)
class LocalPayAllocations extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get month => text()(); // 'YYYY-MM' start month
  TextColumn get goalRef =>
      text().nullable()(); // LocalSavingGoals.id, null for "Pay loans faster"
  TextColumn get label => text()();
  RealColumn get amountPerMonth => real()();
  TextColumn get status =>
      text().withDefault(const Constant('active'))(); // 'active' | 'ended'
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  TextColumn get updatedBy => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Per-month payment, missed, and skipped records for [LocalSubscriptions]
/// (`V3.4a`, schema v17).
///
/// Unique on `(subscriptionId, dueOn)` (`dueOn` & `paidOn` are `'YYYY-MM-DD'`
/// calendar date strings). Shared commitments sync rows via
/// `commitment_payment_updated` / `commitment_payment_deleted`; commitments
/// with `isPrivate == true` write rows strictly locally and never touch
/// [LocalOutboxEvents]. Included automatically in `.covebackup` snapshots via
/// [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_commitment_payments_sub',
  columns: {#subscriptionId},
)
class LocalCommitmentPayments extends Table {
  TextColumn get id => text()();
  TextColumn get subscriptionId => text()();
  TextColumn get dueOn => text()(); // 'YYYY-MM-DD'
  TextColumn get state => text()(); // 'paid' | 'missed' | 'skipped'
  TextColumn get paidOn => text().nullable()(); // 'YYYY-MM-DD'
  RealColumn get amount => real().nullable()();
  TextColumn get source => text()(); // 'exact' | 'inferred' | 'auto'
  TextColumn get markedBy => text().nullable()();
  DateTimeColumn get markedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {subscriptionId, dueOn},
      ];
}

/// Household bank accounts and cards for Cove v3 (`V3.5a`, schema v18).
///
/// Stores nickname and strictly the last four digits (`last4` enforced at both
/// SQLite `CHECK` and Dart data layers; never full card or account numbers).
/// Synced across paired devices via [LocalOutboxEvents] (`account_*`) and
/// included automatically in `.covebackup` snapshots via
/// [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_accounts_home',
  columns: {#homeId},
)
class LocalAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get kind => text()(); // 'bank' | 'card'
  TextColumn get nickname => text()();
  TextColumn get last4 => text().check(
        const CustomExpression<bool>(
          "last4 GLOB '[0-9][0-9][0-9][0-9]'",
        ),
      )();
  TextColumn get ownerUserId => text()();
  IntColumn get statementDay =>
      integer().nullable()(); // cards: 1..31, 0 for last day
  IntColumn get dueDay => integer().nullable()(); // cards: optional
  IntColumn get topUpDay =>
      integer().withDefault(const Constant(28))(); // banks: default 28
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get closedAt =>
      dateTime().nullable()(); // nullable, for "stop tracking"

  // Schema v25 (`V3.21q`): what the Add and Edit account sheets ask for a
  // bank account. Null on every account made before v25, and on cards.
  /// The Type chip: 'savings' | 'salary' | 'current' ([AccountType]). Null
  /// means the type is worked out as before (salary goes in, else savings).
  TextColumn get accountType => text().nullable()();

  /// The Note ("For the home", "Salary lands here"). Shared with the partner
  /// like the rest of the account; never logged.
  TextColumn get accountNote => text().nullable()();

  /// Whose = Joint: the account belongs to both people of the home (a yes or
  /// no, not a person). Null or false means the one owner in [ownerUserId].
  BoolColumn get isJoint => boolean().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Monthly card statement reconciliation snapshots for [LocalAccounts]
/// (`V3.5a`, schema v18).
///
/// Unique on `(accountId, statementOn)` where `statementOn`, `cycleFrom`, and
/// `cycleTo` are canonical `'YYYY-MM-DD'` calendar dates. Synced across paired
/// devices via `statement_checked` / `statement_check_deleted` and included
/// automatically in `.covebackup` snapshots via [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_statement_checks_account',
  columns: {#accountId},
)
class LocalStatementChecks extends Table {
  TextColumn get id => text()();
  TextColumn get accountId => text()();
  TextColumn get statementOn => text()(); // 'YYYY-MM-DD'
  TextColumn get cycleFrom => text()(); // 'YYYY-MM-DD'
  TextColumn get cycleTo => text()(); // 'YYYY-MM-DD'
  RealColumn get coveTotal => real()(); // snapshot shown
  IntColumn get spendCount => integer()();
  IntColumn get emiCount => integer()();
  TextColumn get result => text()(); // 'matches' | 'off'
  DateTimeColumn get checkedAt => dateTime()();
  TextColumn get checkedBy => text()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {accountId, statementOn},
      ];
}

/// Saving kinds for Cove v3 Savings (`V3.6a`, schema v19).
///
/// The nine built-in kinds (`'mutual_funds'`, `'indian_stocks'`,
/// `'international_stocks'`, `'gold'`, `'silver'`, `'crypto'`,
/// `'fixed_deposit'`, `'ppf'`, `'nps'`) use fixed keys and only write a row
/// here when a household customises `ratePct`; custom kinds added via `"+ New"`
/// get their own `id` and `key`. Synced via `saving_kind_*` events and included
/// automatically in `.covebackup` snapshots via [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_saving_kinds_home',
  columns: {#homeId},
)
class LocalSavingKinds extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get key => text()();
  TextColumn get name => text()();
  RealColumn get ratePct => real().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get archivedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {homeId, key},
      ];
}

/// Household savings goals for Cove v3 Savings (`V3.6a`, schema v19).
///
/// Goal photos are strictly device-local paths in the local photo store and
/// never appear here or traverse the sync relay. Synced via `saving_goal_*`
/// events and included automatically in `.covebackup` snapshots via
/// [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_saving_goals_home',
  columns: {#homeId},
)
class LocalSavingGoals extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get name => text()();
  RealColumn get targetAmount => real()();
  TextColumn get targetMonth => text().nullable()(); // 'YYYY-MM'
  TextColumn get putInBy =>
      text().withDefault(const Constant('both'))(); // 'both' | 'you' | 'ancy'
  BoolColumn get isEmergencyFund =>
      boolean().withDefault(const Constant(false))();
  TextColumn get startedOn => text()(); // 'YYYY-MM-DD'
  TextColumn get note => text().nullable()();
  TextColumn get reachedOn => text().nullable()(); // 'YYYY-MM-DD'
  TextColumn get usedOn => text().nullable()(); // 'YYYY-MM-DD'
  DateTimeColumn get closedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Per-SIP detail row keyed 1:1 to a [LocalSubscriptions] row that satisfies
/// `isSavingsCommitment` (`V3.6a`, schema v19).
///
/// Pre-existing savings commitments gain a row only when opened and edited;
/// until then they read as `"SIP, kind not set"`. `folio` stores strictly the
/// last four digits (`0000`..`9999`) or `NULL`, enforced in SQLite and Dart.
/// Shared SIPs sync via `saving_plan_*`; private SIP commitments stay strictly
/// local and never touch [LocalOutboxEvents].
@TableIndex(
  name: 'idx_local_saving_plans_goal',
  columns: {#goalRef},
)
class LocalSavingPlans extends Table {
  TextColumn get subscriptionId => text()();
  TextColumn get kindKey => text()();
  TextColumn get heldWith => text().withDefault(const Constant(''))();
  TextColumn get goalRef => text().nullable()();
  TextColumn get howItGoesIn =>
      text().withDefault(const Constant('auto'))(); // 'auto' | 'by_you'
  TextColumn get startsOn => text()(); // 'YYYY-MM-DD'
  TextColumn get fundName => text().withDefault(const Constant(''))();
  TextColumn get folio => text().nullable().check(
        const CustomExpression<bool>(
          "folio IS NULL OR folio GLOB '[0-9][0-9][0-9][0-9]'",
        ),
      )();
  TextColumn get whoPutsIn =>
      text().withDefault(const Constant('both'))(); // 'both' | 'you' | 'ancy'

  @override
  Set<Column> get primaryKey => {subscriptionId};
}

/// Saving ledger entries (`'sip' | 'one_time' | 'bring_in' | 'used'`) for Cove
/// v3 Savings (`V3.6a`, schema v19).
///
/// `amount` is positive for put-in entries and negative when a reached goal is
/// marked `'used'`. SIP instalments populate `(subscriptionRef, dueOn)` which
/// are unique together. Shared entries sync via `saving_entry_*`; entries tied
/// to a private SIP commitment stay strictly local.
@TableIndex(
  name: 'idx_local_saving_entries_home_date',
  columns: {#homeId, #onDate},
)
@TableIndex(
  name: 'idx_local_saving_entries_goal',
  columns: {#goalRef},
)
class LocalSavingEntries extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get kindKey => text()();
  TextColumn get heldWith => text().withDefault(const Constant(''))();
  RealColumn get amount => real()();
  TextColumn get onDate => text()(); // 'YYYY-MM-DD'
  TextColumn get source =>
      text()(); // 'sip' | 'one_time' | 'bring_in' | 'used'
  TextColumn get subscriptionRef => text().nullable()();
  TextColumn get dueOn => text().nullable()(); // 'YYYY-MM-DD'
  TextColumn get accountRef => text().nullable()();
  TextColumn get goalRef => text().nullable()();
  TextColumn get putInBy =>
      text().withDefault(const Constant('both'))(); // 'you' | 'ancy' | 'both'
  TextColumn get maturesOn => text().nullable()(); // 'YYYY-MM-DD'
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {subscriptionRef, dueOn},
      ];
}

/// Dated typed-worth snapshots per saving kind for Cove v3 Savings (`V3.6a`,
/// schema v19).
///
/// Rate-based kinds (`'ppf'`, `'fixed_deposit'`) compound from their `ratePct`
/// and do not require snapshots here. Synced via `saving_values_*` /
/// `saving_value_*` events and included automatically in `.covebackup`
/// snapshots via [AppDatabase.allTables].
@TableIndex(
  name: 'idx_local_saving_values_home_kind',
  columns: {#homeId, #kindKey, #asOn},
)
class LocalSavingValues extends Table {
  TextColumn get id => text()();
  TextColumn get homeId => text()();
  TextColumn get kindKey => text()();
  RealColumn get worth => real()();
  TextColumn get asOn => text()(); // 'YYYY-MM-DD'
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Entries made on this phone while their privacy switch was off (`V3.20g`,
/// schema v24): the id of a spend or a savings put-in that was never sent.
/// Local only, never synced; kept in backups so a restored phone still
/// holds them back and still leaves them out of Together.
class LocalUnsharedEntries extends Table {
  TextColumn get id => text()(); // LocalExpenses.id or LocalSavingEntries.id
  TextColumn get homeId => text()();
  TextColumn get kind => text()(); // 'spends' | 'savings'
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class FirstRunCounts {
  final int expenses;
  final int events;
  final int habits;
  final int habitCheckins;
  final int listItems;
  final int commitments;
  final int routineEvents;
  final int activity;
  final bool hasPartnerInDb;

  const FirstRunCounts({
    this.expenses = 0,
    this.events = 0,
    this.habits = 0,
    this.habitCheckins = 0,
    this.listItems = 0,
    this.commitments = 0,
    this.routineEvents = 0,
    this.activity = 0,
    this.hasPartnerInDb = false,
  });

  static const empty = FirstRunCounts();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FirstRunCounts &&
          expenses == other.expenses &&
          events == other.events &&
          habits == other.habits &&
          habitCheckins == other.habitCheckins &&
          listItems == other.listItems &&
          commitments == other.commitments &&
          routineEvents == other.routineEvents &&
          activity == other.activity &&
          hasPartnerInDb == other.hasPartnerInDb;

  @override
  int get hashCode => Object.hash(
        expenses,
        events,
        habits,
        habitCheckins,
        listItems,
        commitments,
        routineEvents,
        activity,
        hasPartnerInDb,
      );
}

@DriftDatabase(tables: [
  LocalHomes,
  LocalLists,
  LocalListItems,
  LocalSubscriptions,
  LocalExpenses,
  LocalHabits,
  LocalHabitCheckins,
  LocalCalendarEvents,
  LocalOutboxEvents,
  LocalActivityEvents,
  LocalNotificationPreferences,
  LocalRoadmapItems,
  LocalRoutines,
  LocalRoutineEvents,
  LocalAppliedEvents,
  LocalDeletedTombstones,
  LocalCheckinReminders,
  LocalPets,
  LocalPetTags,
  LocalHomeLayouts,
  LocalBudgetMonths,
  LocalIncomes,
  LocalIncomeAmounts,
  LocalIncomeReceipts,
  LocalMoneyDateMarks,
  LocalPayAllocations,
  LocalCommitmentPayments,
  LocalAccounts,
  LocalStatementChecks,
  LocalSavingKinds,
  LocalSavingGoals,
  LocalSavingPlans,
  LocalSavingEntries,
  LocalSavingValues,
  LocalTimeAsks,
  LocalRoutineTicks,
  LocalRoutineSkips,
  LocalRoutineOwnerOverrides,
  LocalHabitRestDays,
  LocalMoodEntries,
  LocalGoodThings,
  LocalMoodAttachments,
  LocalDocFolders,
  LocalPapers,
  LocalPaperVersions,
  LocalPaperFiles,
  LocalFileTransfers,
  LocalUnsharedEntries,
])
class AppDatabase extends _$AppDatabase {
  bool _isClosed = false;

  AppDatabase([QueryExecutor? executor])
      : super(executor ??
            driftDatabase(
              name: 'cove_db',
              native: DriftNativeOptions(
                setup: (db) {
                  db.execute('PRAGMA busy_timeout = 5000;');
                },
              ),
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ));

  @override
  Future<void> close() async {
    _isClosed = true;
    await super.close();
  }

  /// Opens an unshared, strictly read-only SQLite connection (`OpenMode.readOnly`
  /// + `PRAGMA busy_timeout = 5000`, `enableMigrations: false`) to [file]
  /// (or the default `cove_db.sqlite` file in the application documents directory).
  ///
  /// Used only when the main app is not running. Never shares across isolates,
  /// never runs migrations, and never writes.
  static QueryExecutor openReadOnlySqliteExecutor({
    File? file,
    Future<File> Function()? resolveFile,
  }) {
    return LazyDatabase(() async {
      final targetFile = file ??
          (resolveFile != null
              ? await resolveFile()
              : File(
                  '${(await appDocumentsDirectory()).path}${Platform.pathSeparator}cove_db.sqlite',
                ));
      if (!targetFile.existsSync()) {
        targetFile.parent.createSync(recursive: true);
        targetFile.createSync();
      }
      return openReadOnlySqliteFile(targetFile.path);
    });
  }

  /// Opens a strictly read-only database handle for the background notification
  /// isolate when the main app is not running (`design/specs/15-notifications.md` / 3.14c).
  ///
  /// Opens its own, separate, unshared connection to the database file with
  /// `OpenMode.readOnly` + `busy_timeout = 5000` (`enableMigrations: false`),
  /// wrapped in [ReadOnlyQueryExecutor] as an extra Dart-level guard.
  factory AppDatabase.readOnly({
    QueryExecutor? inner,
    File? file,
    Future<File> Function()? resolveFile,
  }) {
    final base = inner ??
        openReadOnlySqliteExecutor(
          file: file,
          resolveFile: resolveFile,
        );
    return AppDatabase(ReadOnlyQueryExecutor(base));
  }

  /// Current Drift schema version (`PRAGMA user_version`).
  static const int currentSchemaVersion = 25;

  /// Tables that are never written into a backup and never restored from
  /// one (`V3.18b`). A restore empties them, so a new phone starts its file
  /// transfers again from the files on disk.
  static const Set<String> notBackedUpTables = {'local_file_transfers'};

  /// Opens an unshared, strictly read-only SQLite connection (`OpenMode.readOnly` +
  /// `PRAGMA busy_timeout = 5000`, `enableMigrations: false`) for a background
  /// notification isolate (`design/specs/15-notifications.md` / 4.7a).
  ///
  /// Refuses to run (closes the handle and returns `null`) if the database file
  /// does not exist or its `PRAGMA user_version` does not match
  /// [currentSchemaVersion]. Never creates tables or runs migrations from the
  /// background.
  static Future<AppDatabase?> openBackgroundReadOnlyIfSchemaMatches({
    File? file,
    Future<File> Function()? resolveFile,
  }) async {
    final targetFile = file ??
        (resolveFile != null
            ? await resolveFile()
            : File(
                '${(await appDocumentsDirectory()).path}${Platform.pathSeparator}cove_db.sqlite',
              ));
    if (!targetFile.existsSync()) {
      return null;
    }

    final executor = openSqliteFileIfSchemaMatches(
      targetFile.path,
      writable: false,
      schemaVersion: currentSchemaVersion,
    );
    if (executor == null) return null;
    return AppDatabase(ReadOnlyQueryExecutor(executor));
  }

  /// Opens an unshared, writable SQLite connection (`OpenMode.readWrite` +
  /// `PRAGMA busy_timeout = 5000`, `enableMigrations: false`) for a background
  /// widget tick (`design/specs/18-widgets.md` § Ticking).
  ///
  /// Refuses to run (closes the handle and returns `null`) if the database file
  /// does not exist or its `PRAGMA user_version` does not match
  /// [currentSchemaVersion]. Never creates tables or runs migrations from the
  /// background.
  static Future<AppDatabase?> openBackgroundWritableIfSchemaMatches({
    File? file,
    Future<File> Function()? resolveFile,
  }) async {
    final targetFile = file ??
        (resolveFile != null
            ? await resolveFile()
            : File(
                '${(await appDocumentsDirectory()).path}${Platform.pathSeparator}cove_db.sqlite',
              ));
    if (!targetFile.existsSync()) {
      return null;
    }

    final executor = openSqliteFileIfSchemaMatches(
      targetFile.path,
      writable: true,
      schemaVersion: currentSchemaVersion,
    );
    if (executor == null) return null;
    return AppDatabase(executor);
  }

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(localSubscriptions, localSubscriptions.endDate);
          }
          if (from < 3) {
            await m.addColumn(localCalendarEvents, localCalendarEvents.recurrence);
            await m.createTable(localRoadmapItems);
          }
          if (from < 4) {
            await m.addColumn(localHomes, localHomes.currency);
          }
          if (from < 5) {
            await m.addColumn(localExpenses, localExpenses.paymentMethod);
          }
          if (from < 6) {
            await m.addColumn(localExpenses, localExpenses.isTransfer);
          }
          if (from < 7) {
            await m.addColumn(localSubscriptions, localSubscriptions.paidBy);
            await m.createTable(localRoutines);
            await m.createTable(localRoutineEvents);
          }
          if (from < 8) {
            await m.addColumn(localSubscriptions, localSubscriptions.financedThrough);
            await m.addColumn(localSubscriptions, localSubscriptions.totalInstallments);
            await m.addColumn(localSubscriptions, localSubscriptions.paidInstallments);
          }
          if (from < 9) {
            await m.createTable(localAppliedEvents);
            await m.createTable(localDeletedTombstones);
          }
          if (from < 10) {
            await m.addColumn(localListItems, localListItems.dueDate);
          }
          if (from < 11) {
            await m.addColumn(localHomes, localHomes.monthlyBudget);
            await m.addColumn(localHomes, localHomes.anniversaryDate);
            await m.createTable(localCheckinReminders);
          }
          if (from < 12) {
            await m.addColumn(localCalendarEvents, localCalendarEvents.owner);
            await m.addColumn(localListItems, localListItems.owner);
            await m.addColumn(localRoutineEvents, localRoutineEvents.owner);
            await customStatement(
              "UPDATE local_calendar_events SET owner = 'both' WHERE owner IS NULL;",
            );
            await customStatement(
              "UPDATE local_routine_events SET owner = 'both' WHERE owner IS NULL;",
            );
            await customStatement(
              'UPDATE local_list_items SET owner = NULL WHERE owner IS NOT NULL;',
            );
            await m.createTable(localPets);
            await m.createTable(localPetTags);
            await m.createIndex(idxLocalPetTagsRecord);
          }
          if (from < 13 && to >= 13) {
            await m.createTable(localHomeLayouts);
          }
          if (from < 14 && to >= 14) {
            await m.createTable(localBudgetMonths);
          }
          if (from < 15 && to >= 15) {
            await m.createTable(localIncomes);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_incomes_home ON local_incomes (home_id);',
            );
            await m.createTable(localIncomeAmounts);
            await m.createTable(localIncomeReceipts);
          }
          if (from < 16 && to >= 16) {
            await m.createTable(localMoneyDateMarks);
            await m.createTable(localPayAllocations);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_pay_allocations_home ON local_pay_allocations (home_id);',
            );
          }
          if (from < 17 && to >= 17) {
            final subColsRows = await customSelect(
              "PRAGMA table_info('local_subscriptions');",
            ).get();
            final existingSubCols = subColsRows
                .map((r) => r.data['name']?.toString() ?? '')
                .toSet();
            Future<void> addSubColumnIfMissing(
              GeneratedColumn<Object> col,
            ) async {
              if (!existingSubCols.contains(col.$name)) {
                await m.addColumn(localSubscriptions, col);
              }
            }

            await addSubColumnIfMissing(localSubscriptions.kind);
            await addSubColumnIfMissing(localSubscriptions.loanType);
            await addSubColumnIfMissing(localSubscriptions.lender);
            await addSubColumnIfMissing(localSubscriptions.dueDay);
            await addSubColumnIfMissing(localSubscriptions.markedHow);
            await addSubColumnIfMissing(localSubscriptions.whoPays);
            await addSubColumnIfMissing(localSubscriptions.splitJson);
            await addSubColumnIfMissing(localSubscriptions.remindDaysBefore);
            await addSubColumnIfMissing(localSubscriptions.firstEmiMonth);
            await addSubColumnIfMissing(localSubscriptions.loanAmount);
            await addSubColumnIfMissing(localSubscriptions.interestRate);
            await addSubColumnIfMissing(localSubscriptions.interestKind);
            await addSubColumnIfMissing(localSubscriptions.boughtFor);
            await addSubColumnIfMissing(localSubscriptions.loanAccountLast4);
            await addSubColumnIfMissing(localSubscriptions.orderNumber);
            await addSubColumnIfMissing(localSubscriptions.lastCheckedAt);
            await addSubColumnIfMissing(localSubscriptions.lastAmount);
            await addSubColumnIfMissing(localSubscriptions.accountRef);
            await addSubColumnIfMissing(localSubscriptions.closedAt);
            await addSubColumnIfMissing(localSubscriptions.closedHow);

            final existingPaymentTable = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' AND name='local_commitment_payments';",
            ).get();
            if (existingPaymentTable.isEmpty) {
              await m.createTable(localCommitmentPayments);
            }
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_commitment_payments_sub ON local_commitment_payments (subscription_id);',
            );
            await _backfillCommitmentsV17();
          }
          if (from < 18 && to >= 18) {
            final expColsRows = await customSelect(
              "PRAGMA table_info('local_expenses');",
            ).get();
            final existingExpCols = expColsRows
                .map((r) => r.data['name']?.toString() ?? '')
                .toSet();
            if (!existingExpCols.contains(localExpenses.accountRef.$name)) {
              await m.addColumn(localExpenses, localExpenses.accountRef);
            }

            final existingAccountsTable = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' AND name='local_accounts';",
            ).get();
            if (existingAccountsTable.isEmpty) {
              // The table as v18 made it; v25 (`V3.21q`) adds its columns,
              // so every path to v25 ends with the same table.
              await customStatement(
                'CREATE TABLE IF NOT EXISTS "local_accounts" ("id" TEXT NOT NULL, '
                '"home_id" TEXT NOT NULL, "kind" TEXT NOT NULL, '
                '"nickname" TEXT NOT NULL, "last4" TEXT NOT NULL CHECK '
                "(last4 GLOB '[0-9][0-9][0-9][0-9]'), "
                '"owner_user_id" TEXT NOT NULL, "statement_day" INTEGER NULL, '
                '"due_day" INTEGER NULL, '
                '"top_up_day" INTEGER NOT NULL DEFAULT 28, '
                '"created_at" INTEGER NOT NULL, "created_by" TEXT NOT NULL, '
                '"updated_at" INTEGER NOT NULL, "closed_at" INTEGER NULL, '
                'PRIMARY KEY(id));',
              );
            }
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_accounts_home ON local_accounts (home_id);',
            );

            final existingChecksTable = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' AND name='local_statement_checks';",
            ).get();
            if (existingChecksTable.isEmpty) {
              await m.createTable(localStatementChecks);
            }
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_statement_checks_account ON local_statement_checks (account_id);',
            );
          }
          if (from < 19 && to >= 19) {
            Future<void> createTableIfMissing(
              String actualName,
              TableInfo<Table, Object?> table,
            ) async {
              final existing = await customSelect(
                "SELECT name FROM sqlite_master WHERE type='table' AND name=?1;",
                variables: [Variable.withString(actualName)],
              ).get();
              if (existing.isEmpty) {
                await m.createTable(table);
              }
            }

            await createTableIfMissing('local_saving_kinds', localSavingKinds);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_kinds_home ON local_saving_kinds (home_id);',
            );
            await createTableIfMissing('local_saving_goals', localSavingGoals);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_goals_home ON local_saving_goals (home_id);',
            );
            await createTableIfMissing('local_saving_plans', localSavingPlans);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_plans_goal ON local_saving_plans (goal_ref);',
            );
            await createTableIfMissing(
              'local_saving_entries',
              localSavingEntries,
            );
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_entries_home_date ON local_saving_entries (home_id, on_date);',
            );
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_entries_goal ON local_saving_entries (goal_ref);',
            );
            await createTableIfMissing(
              'local_saving_values',
              localSavingValues,
            );
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_local_saving_values_home_kind ON local_saving_values (home_id, kind_key, as_on);',
            );
          }
          if (from < 20 && to >= 20) {
            await _migrateToV20(m);
          }
          if (from < 21 && to >= 21) {
            await _migrateToV21(m);
          }
          if (from < 22 && to >= 22) {
            await _migrateToV22(m);
          }
          if (from < 23 && to >= 23) {
            await _migrateToV23(m);
          }
          if (from < 24 && to >= 24) {
            await _migrateToV24(m);
          }
          if (from < 25 && to >= 25) {
            await _migrateToV25(m);
          }
          debugPrint('[AppDatabase] schema user_version migrated $from -> $to');
        },
      );

  /// Additive schema v20 migration (`V3.7a`): new Time columns and tables,
  /// then the two one-time back-fills. Every step checks before it adds, so a
  /// second run changes nothing.
  Future<void> _migrateToV20(Migrator m) async {
    Future<void> addColumnsIfMissing(
      TableInfo<Table, Object?> table,
      List<GeneratedColumn<Object>> columns,
    ) async {
      final rows = await customSelect(
        "PRAGMA table_info('${table.actualTableName}');",
      ).get();
      final existing = rows.map((r) => r.data['name']?.toString()).toSet();
      for (final col in columns) {
        if (!existing.contains(col.$name)) {
          await m.addColumn(table, col);
        }
      }
    }

    Future<void> createTableIfMissing(TableInfo<Table, Object?> table) async {
      final existing = await customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?1;",
        variables: [Variable.withString(table.actualTableName)],
      ).get();
      if (existing.isEmpty) {
        await m.createTable(table);
      }
    }

    await addColumnsIfMissing(localCalendarEvents, [
      localCalendarEvents.isBigDay,
      localCalendarEvents.reminderMinutes,
      localCalendarEvents.daysJson,
    ]);
    await addColumnsIfMissing(localRoutineEvents, [
      localRoutineEvents.frequency,
      localRoutineEvents.dayOfMonth,
      localRoutineEvents.reminderMinutes,
      localRoutineEvents.reminderBoth,
      localRoutineEvents.showOnCalendar,
      localRoutineEvents.isActive,
    ]);
    await addColumnsIfMissing(localHabits, [
      localHabits.whenKind,
      localHabits.whenMinutes,
      localHabits.reminderMinutes,
      localHabits.withBoth,
      localHabits.customDaysJson,
      localHabits.startedOn,
      localHabits.pausedUntil,
      localHabits.stoppedAt,
    ]);
    await addColumnsIfMissing(localSubscriptions, [
      localSubscriptions.timeBoughtMinutesPerMonth,
    ]);

    await createTableIfMissing(localTimeAsks);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_time_asks_home_status ON local_time_asks (home_id, status);',
    );
    await createTableIfMissing(localRoutineTicks);
    await createTableIfMissing(localRoutineSkips);
    await createTableIfMissing(localRoutineOwnerOverrides);
    await createTableIfMissing(localHabitRestDays);

    await backfillRoutineFrequenciesV20();
    await backfillHabitStartedOnV20();
  }

  /// One-time v20 back-fill (`V3.7a` item 3): each routine event without a
  /// frequency gets one from its routine's days (7 days: `'daily'`, one day:
  /// `'weekly'`, anything else: `'days'`) and shows on the calendar. Only rows
  /// whose frequency is null are touched, so running it again changes nothing.
  Future<int> backfillRoutineFrequenciesV20({String? routineEventId}) async {
    final rows = await customSelect(
      'SELECT e.id AS id, r.days_json AS days_json '
      'FROM local_routine_events e '
      'LEFT JOIN local_routines r ON r.id = e.routine_id '
      'WHERE e.frequency IS NULL'
      '${routineEventId != null ? ' AND e.id = ?1' : ''};',
      variables: [
        if (routineEventId != null) Variable.withString(routineEventId),
      ],
    ).get();
    for (final row in rows) {
      final frequency =
          routineFrequencyFromDaysJson(row.data['days_json']?.toString());
      await customStatement(
        'UPDATE local_routine_events SET frequency = ?1, show_on_calendar = 1 '
        'WHERE id = ?2 AND frequency IS NULL;',
        [frequency, row.data['id']],
      );
    }
    return rows.length;
  }

  /// One-time v20 back-fill (`V3.7a` item 4): `started_on` is the local date
  /// of `created_at` for each habit that has none. Idempotent.
  Future<int> backfillHabitStartedOnV20({String? habitId}) async {
    final rows = await (select(localHabits)
          ..where(
            (t) =>
                t.startedOn.isNull() &
                (habitId != null ? t.id.equals(habitId) : const Constant(true)),
          ))
        .get();
    for (final habit in rows) {
      await (update(localHabits)
            ..where((t) => t.id.equals(habit.id) & t.startedOn.isNull()))
          .write(
        LocalHabitsCompanion(
          startedOn: Value(formatTimeDateKey(habit.createdAt.toLocal())),
        ),
      );
    }
    return rows.length;
  }

  // --- LOCAL TIME (v3 Time, schema v20, synced) ---

  Future<List<LocalTimeAsk>> getTimeAsks(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalTimeAsk>>.value(const <LocalTimeAsk>[]);
    }
    return (select(localTimeAsks)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalTimeAsk?> getTimeAskById(String id) {
    if (_isClosed || id.isEmpty) return Future<LocalTimeAsk?>.value(null);
    return (select(localTimeAsks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalRoutineTick>> getRoutineTicks(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalRoutineTick>>.value(const <LocalRoutineTick>[]);
    }
    return (select(localRoutineTicks)..where((t) => t.homeId.equals(homeId)))
        .get();
  }

  Future<List<LocalRoutineSkip>> getRoutineSkips(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalRoutineSkip>>.value(const <LocalRoutineSkip>[]);
    }
    return (select(localRoutineSkips)..where((t) => t.homeId.equals(homeId)))
        .get();
  }

  Future<List<LocalRoutineOwnerOverride>> getRoutineOwnerOverrides(
    String homeId,
  ) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalRoutineOwnerOverride>>.value(
        const <LocalRoutineOwnerOverride>[],
      );
    }
    return (select(localRoutineOwnerOverrides)
          ..where((t) => t.homeId.equals(homeId)))
        .get();
  }

  Future<List<LocalHabitRestDay>> getHabitRestDays(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalHabitRestDay>>.value(const <LocalHabitRestDay>[]);
    }
    return (select(localHabitRestDays)..where((t) => t.homeId.equals(homeId)))
        .get();
  }


  /// Additive schema v25 migration (`V3.21q`): an account's Type, Note and
  /// Joint owner. Every existing account gets null, so it reads exactly as
  /// before. Safe to run twice.
  Future<void> _migrateToV25(Migrator m) async {
    final rows = await customSelect(
      "PRAGMA table_info('local_accounts');",
    ).get();
    final existing = rows.map((r) => r.data['name']?.toString()).toSet();
    for (final col in <GeneratedColumn<Object>>[
      localAccounts.accountType,
      localAccounts.accountNote,
      localAccounts.isJoint,
    ]) {
      if (!existing.contains(col.$name)) {
        await m.addColumn(localAccounts, col);
      }
    }
  }

  /// Additive schema v23 migration (`V3.18b`): the local file transfer table
  /// and its two indexes, nothing else. Safe to run twice.
  /// Additive schema v24 migration (`V3.20g`): the local unshared marks.
  /// Every existing row is untouched; safe to run twice.
  Future<void> _migrateToV24(Migrator m) async {
    final existing = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?1;",
      variables: [Variable.withString(localUnsharedEntries.actualTableName)],
    ).get();
    if (existing.isEmpty) {
      await m.createTable(localUnsharedEntries);
    }
  }

  Future<void> _migrateToV23(Migrator m) async {
    final existing = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?1;",
      variables: [Variable.withString(localFileTransfers.actualTableName)],
    ).get();
    if (existing.isEmpty) {
      await m.createTable(localFileTransfers);
    }
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_file_transfers_state_next ON local_file_transfers (state, next_try_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_file_transfers_parent ON local_file_transfers (parent_id);',
    );
  }

  /// Additive schema v22 migration (`V3.10c`): when a salary counts. Every
  /// existing income gets `paid_for = 'same_month'` from the column default,
  /// so its numbers stay exactly as they were. Safe to run twice.
  Future<void> _migrateToV22(Migrator m) async {
    final rows = await customSelect(
      "PRAGMA table_info('local_incomes');",
    ).get();
    final existing = rows.map((r) => r.data['name']?.toString()).toSet();
    for (final col in [localIncomes.paidFor, localIncomes.paidForFrom]) {
      if (!existing.contains(col.$name)) {
        await m.addColumn(localIncomes, col);
      }
    }
  }

  /// Additive schema v21 migration (`V3.8a`): to-do estimates and order, Mood
  /// and Documents tables, the order back-fills and the default folders. Every
  /// step checks before it adds, so a second run changes nothing.
  Future<void> _migrateToV21(Migrator m) async {
    Future<void> addColumnsIfMissing(
      TableInfo<Table, Object?> table,
      List<GeneratedColumn<Object>> columns,
    ) async {
      final rows = await customSelect(
        "PRAGMA table_info('${table.actualTableName}');",
      ).get();
      final existing = rows.map((r) => r.data['name']?.toString()).toSet();
      for (final col in columns) {
        if (!existing.contains(col.$name)) {
          await m.addColumn(table, col);
        }
      }
    }

    Future<void> createTableIfMissing(TableInfo<Table, Object?> table) async {
      final existing = await customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?1;",
        variables: [Variable.withString(table.actualTableName)],
      ).get();
      if (existing.isEmpty) {
        await m.createTable(table);
      }
    }

    await addColumnsIfMissing(localLists, [localLists.sortOrder]);
    await addColumnsIfMissing(localListItems, [
      localListItems.estimateMinutes,
      localListItems.sortOrder,
    ]);

    await createTableIfMissing(localMoodEntries);
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_local_mood_entries_person_date ON local_mood_entries (home_id, member_id, date);',
    );
    await createTableIfMissing(localGoodThings);
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_local_good_things_entry_position ON local_good_things (entry_id, position);',
    );
    await createTableIfMissing(localMoodAttachments);
    await createTableIfMissing(localDocFolders);
    await createTableIfMissing(localPapers);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_papers_home_folder ON local_papers (home_id, folder_id);',
    );
    await createTableIfMissing(localPaperVersions);
    await createTableIfMissing(localPaperFiles);

    await backfillListSortOrderV21();
    await ensureDefaultDocFoldersForAllHomes();
  }

  /// One-time v21 back-fill (`V3.8a` item 1): numbers each home's lists, and
  /// each list's items, 0, 1, 2... by `createdAt` (then id). A group is only
  /// numbered while every row in it is still 0, so a second run, or a group a
  /// person has already ordered, is left as it is.
  Future<void> backfillListSortOrderV21() async {
    Future<void> number(String table, String groupColumn) async {
      final groups = await customSelect(
        'SELECT $groupColumn AS g FROM $table GROUP BY $groupColumn '
        'HAVING COUNT(*) > 1 AND MAX(IFNULL(sort_order, 0)) = 0;',
      ).get();
      for (final group in groups) {
        final g = group.data['g'];
        final rows = await customSelect(
          'SELECT id FROM $table WHERE $groupColumn = ?1 '
          'ORDER BY created_at ASC, id ASC;',
          variables: [Variable(g)],
        ).get();
        for (var i = 0; i < rows.length; i++) {
          await customStatement(
            'UPDATE $table SET sort_order = ?1 WHERE id = ?2;',
            [i, rows[i].data['id']],
          );
        }
      }
    }

    await number('local_lists', 'home_id');
    await number('local_list_items', 'list_id');
  }

  /// Creates the eight default Documents folders for [homeId] once (`V3.8a`
  /// item 3). Ids are fixed per home, so both phones make the same folders and
  /// a synced paper's folder resolves on either. A default a person removed
  /// (tombstoned) is not made again.
  Future<void> ensureDefaultDocFolders(String homeId) async {
    if (_isClosed || homeId.isEmpty) return;
    for (var i = 0; i < kDefaultDocFolders.length; i++) {
      final (key, name) = kDefaultDocFolders[i];
      final id = defaultDocFolderId(homeId, key);
      if (await isTombstoned(id)) continue;
      await into(localDocFolders).insert(
        LocalDocFoldersCompanion.insert(
          id: id,
          homeId: homeId,
          name: name,
          sortOrder: Value(i),
          isDefault: const Value(true),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// [ensureDefaultDocFolders] for every home on this phone.
  Future<void> ensureDefaultDocFoldersForAllHomes() async {
    final hasTable = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='local_doc_folders';",
    ).get();
    if (hasTable.isEmpty) return;
    final homes = await customSelect('SELECT id FROM local_homes;').get();
    for (final h in homes) {
      await ensureDefaultDocFolders(h.data['id'].toString());
    }
  }

  // --- LOCAL MORE (v3 More, schema v21) ---

  Future<List<LocalMoodEntry>> getMoodEntries(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalMoodEntry>>.value(const <LocalMoodEntry>[]);
    }
    return (select(localMoodEntries)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.date),
            (t) => OrderingTerm.asc(t.memberId),
          ]))
        .get();
  }

  /// Mood entries of [homeId] on this phone (`V3.8b`).
  Stream<List<LocalMoodEntry>> watchMoodEntries(String homeId) {
    return (select(localMoodEntries)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.date),
            (t) => OrderingTerm.asc(t.memberId),
          ]))
        .watch();
  }

  /// Live papers of [homeId] (not deleted), for the More card (`V3.8b`).
  Stream<List<LocalPaper>> watchPapers(String homeId) {
    return (select(localPapers)
          ..where((t) => t.homeId.equals(homeId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Future<List<LocalGoodThing>> getGoodThings(String entryId) {
    if (_isClosed || entryId.isEmpty) {
      return Future<List<LocalGoodThing>>.value(const <LocalGoodThing>[]);
    }
    return (select(localGoodThings)
          ..where((t) => t.entryId.equals(entryId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  Future<List<LocalDocFolder>> getDocFolders(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalDocFolder>>.value(const <LocalDocFolder>[]);
    }
    return (select(localDocFolders)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<List<LocalPaper>> getPapers(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalPaper>>.value(const <LocalPaper>[]);
    }
    return (select(localPapers)
          ..where((t) => t.homeId.equals(homeId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  /// Non-destructive schema v17 migration back-fill (`V3.4a` item 2):
  /// - Never touches `next_billing_date`, `paid_installments`, `amount`, or any
  ///   column read by v2.
  /// - Leaves savings / SIP commitments untouched (`kind IS NULL`, 0 payments).
  /// - Populates `kind`, `loan_type`, `lender`, `due_day`, `marked_how`,
  ///   `who_pays`, and `first_emi_month`, and inserts inferred `'paid'` rows
  ///   into `local_commitment_payments` for existing loans.
  Future<void> _backfillCommitmentsV17() async {
    final homeRows = await customSelect(
      'SELECT id, created_by FROM local_homes;',
    ).get();
    final homeCreators = <String, String>{
      for (final r in homeRows)
        if (r.data['id'] != null && r.data['created_by'] != null)
          r.data['id'].toString(): r.data['created_by'].toString(),
    };

    final rawSubs = await customSelect(
      '''
      SELECT
        id,
        home_id,
        name,
        amount,
        billing_cycle,
        next_billing_date,
        category,
        is_active,
        is_private,
        created_by,
        created_at,
        end_date,
        paid_by,
        financed_through,
        total_installments,
        paid_installments
      FROM local_subscriptions
      ORDER BY id ASC;
      ''',
    ).get();

    DateTime decodeEpochSeconds(Object? raw) {
      if (raw is int) {
        return DateTime.fromMillisecondsSinceEpoch(raw * 1000);
      }
      if (raw is num) {
        return DateTime.fromMillisecondsSinceEpoch(raw.toInt() * 1000);
      }
      if (raw is String) {
        final parsedInt = int.tryParse(raw);
        if (parsedInt != null) {
          return DateTime.fromMillisecondsSinceEpoch(parsedInt * 1000);
        }
        final parsedDt = DateTime.tryParse(raw);
        if (parsedDt != null) return parsedDt;
      }
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    for (final row in rawSubs) {
      final data = row.data;
      final id = data['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final homeId = data['home_id']?.toString() ?? '';
      final input = LegacySubscriptionBackfillInput(
        id: id,
        homeId: homeId,
        name: data['name']?.toString() ?? '',
        amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
        billingCycle: data['billing_cycle']?.toString() ?? 'monthly',
        nextBillingDate: decodeEpochSeconds(data['next_billing_date']),
        category: data['category'] as String?,
        isActive: (data['is_active'] as num?)?.toInt() != 0 &&
            data['is_active'] != false,
        isPrivate: (data['is_private'] as num?)?.toInt() == 1 ||
            data['is_private'] == true,
        createdBy: data['created_by'] as String?,
        createdAt: decodeEpochSeconds(data['created_at']),
        endDate: data['end_date'] != null
            ? decodeEpochSeconds(data['end_date'])
            : null,
        paidBy: data['paid_by'] as String?,
        financedThrough: data['financed_through'] as String?,
        totalInstallments: (data['total_installments'] as num?)?.toInt(),
        paidInstallments: (data['paid_installments'] as num?)?.toInt(),
        homeCreatorId: homeCreators[homeId],
      );

      final plan = classifyLegacySubscriptionForV17(input);
      if (plan.isSavingsLeftAlone) {
        continue;
      }

      await customStatement(
        '''
        UPDATE local_subscriptions
        SET
          kind = ?1,
          loan_type = ?2,
          lender = ?3,
          due_day = ?4,
          marked_how = ?5,
          who_pays = ?6,
          first_emi_month = ?7
        WHERE id = ?8 AND kind IS NULL;
        ''',
        <Object?>[
          plan.kind?.wireValue,
          plan.loanType?.wireValue,
          plan.lender,
          plan.dueDay,
          plan.markedHow?.wireValue,
          plan.whoPays?.wireValue,
          plan.firstEmiMonth,
          id,
        ],
      );

      for (final p in plan.inferredPayments) {
        final markedAtSec = p.markedAtUtc.millisecondsSinceEpoch ~/ 1000;
        await customStatement(
          '''
          INSERT OR IGNORE INTO local_commitment_payments (
            id,
            subscription_id,
            due_on,
            state,
            paid_on,
            amount,
            source,
            marked_by,
            marked_at
          ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9);
          ''',
          <Object?>[
            p.id,
            p.subscriptionId,
            p.dueOn,
            p.state,
            p.paidOn,
            p.amount,
            p.source,
            p.markedBy,
            markedAtSec,
          ],
        );
      }
    }
  }

  // --- LOCAL SAVINGS (v3 Savings, schema v19, synced/private) ---

  Future<List<LocalSavingKind>> getSavingKinds(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalSavingKind>>.value(const <LocalSavingKind>[]);
    }
    return (select(localSavingKinds)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalSavingKind?> getSavingKindById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalSavingKind?>.value(null);
    }
    return (select(localSavingKinds)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<LocalSavingKind?> getSavingKindByKey(String homeId, String key) {
    if (_isClosed || homeId.isEmpty || key.isEmpty) {
      return Future<LocalSavingKind?>.value(null);
    }
    return (select(localSavingKinds)
          ..where((t) => t.homeId.equals(homeId) & t.key.equals(key)))
        .getSingleOrNull();
  }

  Stream<List<LocalSavingKind>> watchSavingKinds(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalSavingKind>>.value(const <LocalSavingKind>[]);
    }
    return Stream<List<LocalSavingKind>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getSavingKinds(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localSavingKinds))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  Future<List<LocalSavingGoal>> getSavingGoals(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalSavingGoal>>.value(const <LocalSavingGoal>[]);
    }
    return (select(localSavingGoals)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalSavingGoal?> getSavingGoalById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalSavingGoal?>.value(null);
    }
    return (select(localSavingGoals)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<LocalSavingGoal>> watchSavingGoals(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalSavingGoal>>.value(const <LocalSavingGoal>[]);
    }
    return Stream<List<LocalSavingGoal>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getSavingGoals(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localSavingGoals))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  Stream<LocalSavingGoal?> watchSavingGoalById(String id) {
    if (_isClosed || id.isEmpty) {
      return Stream<LocalSavingGoal?>.value(null);
    }
    return Stream<LocalSavingGoal?>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final row = await getSavingGoalById(id);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(row);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localSavingGoals))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  Future<LocalSavingPlan?> getSavingPlanBySubscriptionId(
    String subscriptionId,
  ) {
    if (_isClosed || subscriptionId.isEmpty) {
      return Future<LocalSavingPlan?>.value(null);
    }
    return (select(localSavingPlans)
          ..where((t) => t.subscriptionId.equals(subscriptionId)))
        .getSingleOrNull();
  }

  Future<List<LocalSavingPlan>> getSavingPlansForHome(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalSavingPlan>>.value(const <LocalSavingPlan>[]);
    }
    final visibilityPredicate = currentUserId != null
        ? (localSubscriptions.isPrivate.equals(false) |
            localSubscriptions.createdBy.equals(currentUserId))
        : localSubscriptions.isPrivate.equals(false);
    final query = select(localSavingPlans).join([
      innerJoin(
        localSubscriptions,
        localSubscriptions.id.equalsExp(localSavingPlans.subscriptionId),
      ),
    ])
      ..where(localSubscriptions.homeId.equals(homeId) & visibilityPredicate)
      ..orderBy([
        OrderingTerm.asc(localSavingPlans.startsOn),
        OrderingTerm.asc(localSavingPlans.subscriptionId),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localSavingPlans))
              .toList(growable: false),
        );
  }

  Stream<List<LocalSavingPlan>> watchSavingPlansForHome(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalSavingPlan>>.value(const <LocalSavingPlan>[]);
    }
    return Stream<List<LocalSavingPlan>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getSavingPlansForHome(
            homeId,
            currentUserId: currentUserId,
          );
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([localSavingPlans, localSubscriptions]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  Future<LocalSavingEntry?> getSavingEntryById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalSavingEntry?>.value(null);
    }
    return (select(localSavingEntries)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<LocalSavingEntry?> getSavingEntryBySipDueOn(
    String subscriptionRef,
    String dueOn,
  ) {
    if (_isClosed || subscriptionRef.isEmpty || dueOn.isEmpty) {
      return Future<LocalSavingEntry?>.value(null);
    }
    return (select(localSavingEntries)
          ..where(
            (t) =>
                t.subscriptionRef.equals(subscriptionRef) &
                t.dueOn.equals(dueOn),
          ))
        .getSingleOrNull();
  }

  Future<List<LocalSavingEntry>> getSavingEntries(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalSavingEntry>>.value(const <LocalSavingEntry>[]);
    }
    final visibilityPredicate = currentUserId != null
        ? (localSavingEntries.subscriptionRef.isNull() |
            localSubscriptions.id.isNull() |
            localSubscriptions.isPrivate.equals(false) |
            localSubscriptions.createdBy.equals(currentUserId))
        : (localSavingEntries.subscriptionRef.isNull() |
            localSubscriptions.id.isNull() |
            localSubscriptions.isPrivate.equals(false));
    final query = select(localSavingEntries).join([
      leftOuterJoin(
        localSubscriptions,
        localSubscriptions.id.equalsExp(localSavingEntries.subscriptionRef),
      ),
    ])
      ..where(localSavingEntries.homeId.equals(homeId) & visibilityPredicate)
      ..orderBy([
        OrderingTerm.desc(localSavingEntries.onDate),
        OrderingTerm.desc(localSavingEntries.createdAt),
        OrderingTerm.asc(localSavingEntries.id),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localSavingEntries))
              .toList(growable: false),
        );
  }

  Stream<List<LocalSavingEntry>> watchSavingEntries(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalSavingEntry>>.value(const <LocalSavingEntry>[]);
    }
    return Stream<List<LocalSavingEntry>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getSavingEntries(
            homeId,
            currentUserId: currentUserId,
          );
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([localSavingEntries, localSubscriptions]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  Future<LocalSavingValue?> getSavingValueById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalSavingValue?>.value(null);
    }
    return (select(localSavingValues)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalSavingValue>> getSavingValues(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalSavingValue>>.value(const <LocalSavingValue>[]);
    }
    return (select(localSavingValues)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.asOn),
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<List<LocalSavingValue>> getSavingValuesForKind(
    String homeId,
    String kindKey,
  ) {
    if (_isClosed || homeId.isEmpty || kindKey.isEmpty) {
      return Future<List<LocalSavingValue>>.value(const <LocalSavingValue>[]);
    }
    return (select(localSavingValues)
          ..where((t) => t.homeId.equals(homeId) & t.kindKey.equals(kindKey))
          ..orderBy([
            (t) => OrderingTerm.desc(t.asOn),
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Stream<List<LocalSavingValue>> watchSavingValues(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalSavingValue>>.value(const <LocalSavingValue>[]);
    }
    return Stream<List<LocalSavingValue>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getSavingValues(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localSavingValues))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    });
  }

  // --- LOCAL ACCOUNTS & STATEMENT CHECKS (v3 Accounts & Cards, schema v18, synced) ---

  Future<LocalExpense?> getExpenseById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalExpense?>.value(null);
    }
    return (select(localExpenses)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalAccount>> getAccounts(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalAccount>>.value(const <LocalAccount>[]);
    }
    return (select(localAccounts)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalAccount?> getAccountById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalAccount?>.value(null);
    }
    return (select(localAccounts)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<LocalAccount>> watchAccounts(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalAccount>>.value(const <LocalAccount>[]);
    }
    return Stream<List<LocalAccount>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getAccounts(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localAccounts))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Stream<LocalAccount?> watchAccountById(String id) {
    if (_isClosed || id.isEmpty) {
      return Stream<LocalAccount?>.value(null);
    }
    return Stream<LocalAccount?>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final row = await getAccountById(id);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(row);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localAccounts))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalStatementCheck>> getStatementChecks(String accountId) {
    if (_isClosed || accountId.isEmpty) {
      return Future<List<LocalStatementCheck>>.value(
        const <LocalStatementCheck>[],
      );
    }
    return (select(localStatementChecks)
          ..where((t) => t.accountId.equals(accountId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.statementOn),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalStatementCheck?> getStatementCheckByStatementOn(
    String accountId,
    String statementOn,
  ) {
    if (_isClosed || accountId.isEmpty || statementOn.isEmpty) {
      return Future<LocalStatementCheck?>.value(null);
    }
    return (select(localStatementChecks)
          ..where(
            (t) =>
                t.accountId.equals(accountId) &
                t.statementOn.equals(statementOn),
          ))
        .getSingleOrNull();
  }

  Future<LocalStatementCheck?> getStatementCheckById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalStatementCheck?>.value(null);
    }
    return (select(localStatementChecks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalStatementCheck>> getStatementChecksForHome(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalStatementCheck>>.value(
        const <LocalStatementCheck>[],
      );
    }
    final query = select(localStatementChecks).join([
      innerJoin(
        localAccounts,
        localAccounts.id.equalsExp(localStatementChecks.accountId),
      ),
    ])
      ..where(localAccounts.homeId.equals(homeId))
      ..orderBy([
        OrderingTerm.asc(localStatementChecks.accountId),
        OrderingTerm.desc(localStatementChecks.statementOn),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localStatementChecks))
              .toList(growable: false),
        );
  }

  Stream<List<LocalStatementCheck>> watchStatementChecks(String accountId) {
    if (_isClosed || accountId.isEmpty) {
      return Stream<List<LocalStatementCheck>>.value(
        const <LocalStatementCheck>[],
      );
    }
    return Stream<List<LocalStatementCheck>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getStatementChecks(accountId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localStatementChecks))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Stream<List<LocalStatementCheck>> watchStatementChecksForHome(
    String homeId,
  ) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalStatementCheck>>.value(
        const <LocalStatementCheck>[],
      );
    }
    return Stream<List<LocalStatementCheck>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getStatementChecksForHome(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([localStatementChecks, localAccounts]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  // --- LOCAL COMMITMENT PAYMENTS (v3 Bills & Loans, schema v17, synced/private) ---

  Future<LocalSubscription?> getSubscriptionById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalSubscription?>.value(null);
    }
    return (select(localSubscriptions)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalCommitmentPayment>> getCommitmentPayments(
    String subscriptionId,
  ) {
    if (_isClosed || subscriptionId.isEmpty) {
      return Future<List<LocalCommitmentPayment>>.value(
        const <LocalCommitmentPayment>[],
      );
    }
    return (select(localCommitmentPayments)
          ..where((t) => t.subscriptionId.equals(subscriptionId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueOn),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalCommitmentPayment?> getCommitmentPaymentByDueOn(
    String subscriptionId,
    String dueOn,
  ) {
    if (_isClosed || subscriptionId.isEmpty || dueOn.isEmpty) {
      return Future<LocalCommitmentPayment?>.value(null);
    }
    return (select(localCommitmentPayments)
          ..where(
            (t) =>
                t.subscriptionId.equals(subscriptionId) &
                t.dueOn.equals(dueOn),
          ))
        .getSingleOrNull();
  }

  Future<LocalCommitmentPayment?> getCommitmentPaymentById(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalCommitmentPayment?>.value(null);
    }
    return (select(localCommitmentPayments)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<LocalCommitmentPayment>> getCommitmentPaymentsForHome(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalCommitmentPayment>>.value(
        const <LocalCommitmentPayment>[],
      );
    }
    final visibilityPredicate = currentUserId != null
        ? (localSubscriptions.isPrivate.equals(false) |
            localSubscriptions.createdBy.equals(currentUserId))
        : localSubscriptions.isPrivate.equals(false);
    final query = select(localCommitmentPayments).join([
      innerJoin(
        localSubscriptions,
        localSubscriptions.id.equalsExp(localCommitmentPayments.subscriptionId),
        useColumns: false,
      ),
    ])
      ..where(localSubscriptions.homeId.equals(homeId) & visibilityPredicate)
      ..orderBy([
        OrderingTerm.asc(localCommitmentPayments.subscriptionId),
        OrderingTerm.asc(localCommitmentPayments.dueOn),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localCommitmentPayments))
              .toList(growable: false),
        );
  }

  Stream<List<LocalCommitmentPayment>> watchCommitmentPayments(
    String subscriptionId,
  ) {
    if (_isClosed || subscriptionId.isEmpty) {
      return Stream<List<LocalCommitmentPayment>>.value(
        const <LocalCommitmentPayment>[],
      );
    }
    return Stream<List<LocalCommitmentPayment>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getCommitmentPayments(subscriptionId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onTable(localCommitmentPayments),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Stream<List<LocalCommitmentPayment>> watchCommitmentPaymentsForHome(
    String homeId, {
    String? currentUserId,
  }) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalCommitmentPayment>>.value(
        const <LocalCommitmentPayment>[],
      );
    }
    return Stream<List<LocalCommitmentPayment>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getCommitmentPaymentsForHome(
            homeId,
            currentUserId: currentUserId,
          );
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([
          localCommitmentPayments,
          localSubscriptions,
        ]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  // --- LOCAL MONEY DATE MARKS & PAY ALLOCATIONS (v3 Reports & Payday, schema v16, synced) ---

  Future<List<LocalMoneyDateMark>> getMoneyDateMarks(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalMoneyDateMark>>.value(
        const <LocalMoneyDateMark>[],
      );
    }
    return (select(localMoneyDateMarks)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.month),
            (t) => OrderingTerm.asc(t.userId),
          ]))
        .get();
  }

  Future<List<LocalMoneyDateMark>> getMoneyDateMarksForMonth(
    String homeId,
    String month,
  ) {
    if (_isClosed || homeId.isEmpty || month.isEmpty) {
      return Future<List<LocalMoneyDateMark>>.value(
        const <LocalMoneyDateMark>[],
      );
    }
    return (select(localMoneyDateMarks)
          ..where((t) => t.homeId.equals(homeId) & t.month.equals(month))
          ..orderBy([(t) => OrderingTerm.asc(t.userId)]))
        .get();
  }

  Future<LocalMoneyDateMark?> getMoneyDateMark(
    String homeId,
    String month,
    String userId,
  ) {
    if (_isClosed || homeId.isEmpty || month.isEmpty || userId.isEmpty) {
      return Future<LocalMoneyDateMark?>.value(null);
    }
    return (select(localMoneyDateMarks)
          ..where(
            (t) =>
                t.homeId.equals(homeId) &
                t.month.equals(month) &
                t.userId.equals(userId),
          ))
        .getSingleOrNull();
  }

  Stream<List<LocalMoneyDateMark>> watchMoneyDateMarks(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalMoneyDateMark>>.value(
        const <LocalMoneyDateMark>[],
      );
    }
    return Stream<List<LocalMoneyDateMark>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getMoneyDateMarks(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localMoneyDateMarks))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Stream<List<LocalMoneyDateMark>> watchMoneyDateMarksForMonth(
    String homeId,
    String month,
  ) {
    if (_isClosed || homeId.isEmpty || month.isEmpty) {
      return Stream<List<LocalMoneyDateMark>>.value(
        const <LocalMoneyDateMark>[],
      );
    }
    return Stream<List<LocalMoneyDateMark>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getMoneyDateMarksForMonth(homeId, month);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localMoneyDateMarks))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalPayAllocation>> getPayAllocations(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalPayAllocation>>.value(
        const <LocalPayAllocation>[],
      );
    }
    return (select(localPayAllocations)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalPayAllocation?> getPayAllocation(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalPayAllocation?>.value(null);
    }
    return (select(localPayAllocations)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<LocalPayAllocation>> watchPayAllocations(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalPayAllocation>>.value(
        const <LocalPayAllocation>[],
      );
    }
    return Stream<List<LocalPayAllocation>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getPayAllocations(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localPayAllocations))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  // --- LOCAL INCOMES, AMOUNTS & RECEIPTS (v3 Money & Income, schema v15, synced) ---

  Future<List<LocalIncome>> getIncomes(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalIncome>>.value(const <LocalIncome>[]);
    }
    return (select(localIncomes)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<LocalIncome?> getIncome(String id) {
    if (_isClosed || id.isEmpty) {
      return Future<LocalIncome?>.value(null);
    }
    return (select(localIncomes)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<LocalIncome>> watchIncomes(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalIncome>>.value(const <LocalIncome>[]);
    }
    return Stream<List<LocalIncome>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getIncomes(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localIncomes))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalIncomeAmount>> getIncomeAmounts(String incomeId) {
    if (_isClosed || incomeId.isEmpty) {
      return Future<List<LocalIncomeAmount>>.value(const <LocalIncomeAmount>[]);
    }
    return (select(localIncomeAmounts)
          ..where((t) => t.incomeId.equals(incomeId))
          ..orderBy([(t) => OrderingTerm.asc(t.effectiveFrom)]))
        .get();
  }

  Future<LocalIncomeAmount?> getIncomeAmount(
    String incomeId,
    String effectiveFrom,
  ) {
    if (_isClosed || incomeId.isEmpty || effectiveFrom.isEmpty) {
      return Future<LocalIncomeAmount?>.value(null);
    }
    return (select(localIncomeAmounts)
          ..where(
            (t) =>
                t.incomeId.equals(incomeId) &
                t.effectiveFrom.equals(effectiveFrom),
          ))
        .getSingleOrNull();
  }

  Future<List<LocalIncomeAmount>> getIncomeAmountsForHome(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalIncomeAmount>>.value(const <LocalIncomeAmount>[]);
    }
    final query = select(localIncomeAmounts).join([
      innerJoin(
        localIncomes,
        localIncomes.id.equalsExp(localIncomeAmounts.incomeId),
      ),
    ])
      ..where(localIncomes.homeId.equals(homeId))
      ..orderBy([
        OrderingTerm.asc(localIncomeAmounts.incomeId),
        OrderingTerm.asc(localIncomeAmounts.effectiveFrom),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localIncomeAmounts))
              .toList(growable: false),
        );
  }

  Stream<List<LocalIncomeAmount>> watchIncomeAmountsForHome(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalIncomeAmount>>.value(const <LocalIncomeAmount>[]);
    }
    return Stream<List<LocalIncomeAmount>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getIncomeAmountsForHome(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([localIncomeAmounts, localIncomes]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalIncomeReceipt>> getIncomeReceipts(String incomeId) {
    if (_isClosed || incomeId.isEmpty) {
      return Future<List<LocalIncomeReceipt>>.value(
        const <LocalIncomeReceipt>[],
      );
    }
    return (select(localIncomeReceipts)
          ..where((t) => t.incomeId.equals(incomeId))
          ..orderBy([(t) => OrderingTerm.asc(t.month)]))
        .get();
  }

  Future<LocalIncomeReceipt?> getIncomeReceipt(String incomeId, String month) {
    if (_isClosed || incomeId.isEmpty || month.isEmpty) {
      return Future<LocalIncomeReceipt?>.value(null);
    }
    return (select(localIncomeReceipts)
          ..where((t) => t.incomeId.equals(incomeId) & t.month.equals(month)))
        .getSingleOrNull();
  }

  Future<List<LocalIncomeReceipt>> getIncomeReceiptsForHome(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalIncomeReceipt>>.value(
        const <LocalIncomeReceipt>[],
      );
    }
    final query = select(localIncomeReceipts).join([
      innerJoin(
        localIncomes,
        localIncomes.id.equalsExp(localIncomeReceipts.incomeId),
      ),
    ])
      ..where(localIncomes.homeId.equals(homeId))
      ..orderBy([
        OrderingTerm.asc(localIncomeReceipts.incomeId),
        OrderingTerm.asc(localIncomeReceipts.month),
      ]);
    return query.get().then(
          (rows) => rows
              .map((r) => r.readTable(localIncomeReceipts))
              .toList(growable: false),
        );
  }

  Stream<List<LocalIncomeReceipt>> watchIncomeReceiptsForHome(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalIncomeReceipt>>.value(
        const <LocalIncomeReceipt>[],
      );
    }
    return Stream<List<LocalIncomeReceipt>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getIncomeReceiptsForHome(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(
        TableUpdateQuery.onAllTables([localIncomeReceipts, localIncomes]),
      ).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  // --- LOCAL BUDGET MONTHS (v3 Spends & Budgets, schema v14, synced) ---

  Future<List<LocalBudgetMonth>> getBudgetMonths(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Future<List<LocalBudgetMonth>>.value(const <LocalBudgetMonth>[]);
    }
    return (select(localBudgetMonths)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.month)]))
        .get();
  }

  Future<LocalBudgetMonth?> getBudgetMonth(String homeId, String month) {
    if (_isClosed || homeId.isEmpty || month.isEmpty) {
      return Future<LocalBudgetMonth?>.value(null);
    }
    return (select(localBudgetMonths)
          ..where((t) => t.homeId.equals(homeId) & t.month.equals(month)))
        .getSingleOrNull();
  }

  Stream<List<LocalBudgetMonth>> watchBudgetMonths(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return Stream<List<LocalBudgetMonth>>.value(const <LocalBudgetMonth>[]);
    }
    return Stream<List<LocalBudgetMonth>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getBudgetMonths(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localBudgetMonths))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  // --- LOCAL HOME LAYOUTS (v3 Home, local-only, never synced) ---

  Future<LocalHomeLayout?> getHomeLayout(String homeId, String memberId) {
    if (_isClosed || homeId.isEmpty || memberId.isEmpty) {
      return Future<LocalHomeLayout?>.value(null);
    }
    return (select(localHomeLayouts)
          ..where(
            (t) => t.homeId.equals(homeId) & t.memberId.equals(memberId),
          ))
        .getSingleOrNull();
  }

  Stream<LocalHomeLayout?> watchHomeLayout(String homeId, String memberId) {
    if (_isClosed || homeId.isEmpty || memberId.isEmpty) {
      return Stream<LocalHomeLayout?>.value(null);
    }
    return Stream<LocalHomeLayout?>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final row = await getHomeLayout(homeId, memberId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(row);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localHomeLayouts))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  /// Writes or updates the local-only Home layout row for `(homeId, memberId)`.
  /// Never writes to [LocalOutboxEvents] or triggers relay sync.
  Future<void> upsertHomeLayout({
    required String id,
    required String homeId,
    required String memberId,
    required String layoutJson,
    required DateTime updatedAt,
  }) async {
    if (_isClosed || homeId.isEmpty || memberId.isEmpty) return;
    final existing = await getHomeLayout(homeId, memberId);
    final effectiveId = existing?.id ?? id;
    await into(localHomeLayouts).insertOnConflictUpdate(
      LocalHomeLayoutsCompanion.insert(
        id: effectiveId,
        homeId: homeId,
        memberId: memberId,
        layoutJson: layoutJson,
        updatedAt: updatedAt,
      ),
    );
  }

  /// Inserts a pet tag if `(pet_id, record_kind, record_id)` is not already
  /// tagged (`INSERT OR IGNORE`). Whichever device's `id` arrives second is a
  /// no-op so duplicate tags for the same `(pet, record)` can never exist.
  Future<int> insertPetTagIfAbsent(LocalPetTagsCompanion tag) {
    return into(localPetTags).insert(
      tag,
      mode: InsertMode.insertOrIgnore,
    );
  }

  // --- PETS & PET TAGS (`design/specs/19-owners-and-pets.md` §2) ---

  Stream<List<LocalPet>> watchPets(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return const Stream<List<LocalPet>>.empty();
    }
    return Stream<List<LocalPet>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getPets(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localPets))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalPet>> getPets(String homeId) {
    return (select(localPets)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Stream<List<LocalPetTag>> watchPetTags(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return const Stream<List<LocalPetTag>>.empty();
    }
    return Stream<List<LocalPetTag>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getPetTags(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localPetTags))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalPetTag>> getPetTags(String homeId) {
    return (select(localPetTags)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Stream<List<LocalPetTag>> watchPetTagsForRecord(
    String recordKind,
    String recordId,
  ) {
    if (_isClosed || recordKind.isEmpty || recordId.isEmpty) {
      return const Stream<List<LocalPetTag>>.empty();
    }
    return Stream<List<LocalPetTag>>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final rows = await getPetTagsForRecord(recordKind, recordId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(rows);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates(TableUpdateQuery.onTable(localPetTags))
          .listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }

  Future<List<LocalPetTag>> getPetTagsForRecord(
    String recordKind,
    String recordId,
  ) {
    return (select(localPetTags)
          ..where((t) =>
              t.recordKind.equals(recordKind) & t.recordId.equals(recordId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<int> deletePetTagsForRecord(String recordKind, String recordId) {
    return (delete(localPetTags)
          ..where((t) =>
              t.recordKind.equals(recordKind) & t.recordId.equals(recordId)))
        .go();
  }

  // --- REACTION STREAMS FILTERED BY homeId ---

  Stream<List<LocalCheckinReminder>> watchCheckinReminders(String homeId) {
    return (select(localCheckinReminders)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.hour),
            (t) => OrderingTerm.asc(t.minute),
          ]))
        .watch();
  }

  Future<List<LocalCheckinReminder>> getCheckinReminders(String homeId) {
    return (select(localCheckinReminders)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.hour),
            (t) => OrderingTerm.asc(t.minute),
          ]))
        .get();
  }

  Stream<List<LocalHome>> watchHomes() {
    return (select(localHomes)..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Stream<List<LocalList>> watchLists(String homeId) {
    return (select(localLists)
          ..where((t) => t.homeId.equals(homeId) & t.isArchived.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<List<LocalList>> getLists(String homeId) {
    return (select(localLists)
          ..where((t) => t.homeId.equals(homeId) & t.isArchived.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Archived lists with how many to-dos each holds (`V3.9f`, Archived).
  Stream<List<(LocalList, int)>> watchArchivedLists(String homeId) {
    final count = localListItems.id.count();
    final query = select(localLists).join([
      leftOuterJoin(
        localListItems,
        localListItems.listId.equalsExp(localLists.id),
      ),
    ])
      ..where(localLists.homeId.equals(homeId) &
          localLists.isArchived.equals(true))
      ..addColumns([count])
      ..groupBy([localLists.id])
      ..orderBy([OrderingTerm.asc(localLists.createdAt)]);
    return query.watch().map((rows) => [
          for (final r in rows) (r.readTable(localLists), r.read(count) ?? 0),
        ]);
  }

  /// Archived lists with how many of their to-dos are done (`V3.19h`).
  Stream<List<(LocalList, int)>> watchArchivedListsDone(String homeId) {
    final done = localListItems.id.count(
      filter: localListItems.isCompleted.equals(true),
    );
    final query = select(localLists).join([
      leftOuterJoin(
        localListItems,
        localListItems.listId.equalsExp(localLists.id),
      ),
    ])
      ..where(localLists.homeId.equals(homeId) &
          localLists.isArchived.equals(true))
      ..addColumns([done])
      ..groupBy([localLists.id])
      ..orderBy([OrderingTerm.asc(localLists.createdAt)]);
    return query.watch().map((rows) => [
          for (final r in rows) (r.readTable(localLists), r.read(done) ?? 0),
        ]);
  }

  /// When each list was last archived (`V3.19h`), read from the activity log
  /// (`list_updated` with `is_archived: true`, recorded on both phones with
  /// the event's time). A list archived before the log kept it has no date.
  Stream<Map<String, DateTime>> watchListArchivedAt(String homeId) {
    final query = select(localActivityEvents)
      ..where((t) =>
          t.homeId.equals(homeId) &
          t.eventType.equals('list_updated') &
          t.payloadJson.like('%"is_archived":true%'))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return query.watch().map((rows) {
      final out = <String, DateTime>{};
      for (final r in rows) {
        try {
          final id = (jsonDecode(r.payloadJson) as Map)['id'];
          if (id is String) out[id] = r.createdAt;
        } catch (_) {}
      }
      return out;
    });
  }

  Stream<List<LocalListItem>> watchListItems(String homeId, String listId) {
    return (select(localListItems)
          ..where((t) => t.homeId.equals(homeId) & t.listId.equals(listId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.isCompleted),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch();
  }

  Future<List<LocalListItem>> getListItems(String homeId, String listId) {
    return (select(localListItems)
          ..where((t) => t.homeId.equals(homeId) & t.listId.equals(listId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.isCompleted),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<void> clearCompletedListItems(String homeId, String listId) {
    return (delete(localListItems)
          ..where((t) =>
              t.homeId.equals(homeId) &
              t.listId.equals(listId) &
              t.isCompleted.equals(true)))
        .go();
  }

  Stream<List<LocalListItem>> watchAllHomeListItems(String homeId) {
    final query = select(localListItems).join([
      innerJoin(
        localLists,
        localLists.id.equalsExp(localListItems.listId) &
            localLists.isArchived.equals(false),
      ),
    ])
      ..where(localListItems.homeId.equals(homeId));

    return query.watch().map((rows) {
      return rows.map((r) => r.readTable(localListItems)).toList();
    });
  }

  Future<List<LocalListItem>> getAllHomeListItems(String homeId) {
    final query = select(localListItems).join([
      innerJoin(
        localLists,
        localLists.id.equalsExp(localListItems.listId) &
            localLists.isArchived.equals(false),
      ),
    ])
      ..where(localListItems.homeId.equals(homeId));

    return query.get().then((rows) {
      return rows.map((r) => r.readTable(localListItems)).toList();
    });
  }

  /// Heals list items whose list is gone. Archived lists and their items
  /// are kept (`V3.9f`): v3 archives a list with `list_updated` and brings
  /// it back from Archived, so deleting them here would lose them on the
  /// next start. v2 never sets `isArchived` (its `list_archived` deletes on
  /// arrival) and every v2 reader leaves archived lists out.
  Future<int> purgeOrphanedAndArchivedListItems([String? homeId]) async {
    // Auto-heal any items whose listId does not exist in localLists rather than destroying data
    final allLists = await (select(localLists)
          ..where((t) =>
              (homeId != null ? t.homeId.equals(homeId) : const Constant(true))))
        .get();
    final validListIds = allLists.map((l) => l.id).toSet();

    final orphanedItems = await (select(localListItems)
          ..where((t) =>
              (homeId != null ? t.homeId.equals(homeId) : const Constant(true)) &
              t.listId.isNotIn(validListIds)))
        .get();

    if (orphanedItems.isNotEmpty) {
      final now = DateTime.now().toUtc();
      final missingListIds = orphanedItems.map((i) => i.listId).toSet();
      for (final mId in missingListIds) {
        final listName = mId.toLowerCase().contains('grocery')
            ? 'Grocery'
            : (mId.toLowerCase().contains('travel')
                ? 'Travel'
                : (mId.toLowerCase().contains('planning')
                    ? 'Planning'
                    : 'List'));
        await into(localLists).insertOnConflictUpdate(
          LocalListsCompanion.insert(
            id: mId,
            homeId: homeId ?? orphanedItems.first.homeId,
            name: listName,
            isArchived: const Value(false),
            createdAt: now,
            createdBy: orphanedItems.first.createdBy,
          ),
        );
      }
    }

    return 0;
  }

  Future<void> ensureDefaultLists(String homeId, String userId) async {
    final existing = await getLists(homeId);
    final existingNames = existing.map((l) => l.name.trim().toLowerCase()).toSet();

    final now = DateTime.now().toUtc();
    final defaultNames = ['Grocery', 'Travel', 'Planning'];
    for (int i = 0; i < defaultNames.length; i++) {
      final name = defaultNames[i];
      if (existingNames.contains(name.toLowerCase())) continue;

      final id = 'default_${name.toLowerCase()}_$homeId';
      if (await isTombstoned(id) || await isTombstoned('default_name_${name.toLowerCase()}_$homeId')) {
        continue;
      }

      await into(localLists).insertOnConflictUpdate(
        LocalListsCompanion.insert(
          id: id,
          homeId: homeId,
          name: name,
          isArchived: const Value(false),
          createdAt: now.add(Duration(milliseconds: i * 10)),
          createdBy: userId,
        ),
      );
    }
  }

  Stream<List<LocalSubscription>> watchSubscriptions(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localSubscriptions)
          ..where((t) {
            final inHome = t.homeId.equals(homeId);
            if (currentUserId != null) {
              return inHome &
                  (t.isPrivate.equals(false) | t.createdBy.equals(currentUserId));
            }
            return inHome & t.isPrivate.equals(false);
          })
          ..orderBy([(t) => OrderingTerm.asc(t.nextBillingDate)]))
        .watch();
  }

  Future<List<LocalSubscription>> getSubscriptions(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localSubscriptions)
          ..where((t) {
            final inHome = t.homeId.equals(homeId);
            if (currentUserId != null) {
              return inHome &
                  (t.isPrivate.equals(false) | t.createdBy.equals(currentUserId));
            }
            return inHome & t.isPrivate.equals(false);
          })
          ..orderBy([(t) => OrderingTerm.asc(t.nextBillingDate)]))
        .get();
  }

  Stream<List<LocalExpense>> watchExpenses(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localExpenses)
          ..where((t) {
            final inHome = t.homeId.equals(homeId);
            // If expense has splitRatio == -1.0, that indicates privateToMe
            // (or if paidBy is current user)
            // But we also have splitRatio or notes/currency.
            // Private expenses must only be visible to current user who paid it.
            if (currentUserId != null) {
              return inHome &
                  (t.splitRatio.isBiggerOrEqualValue(0.0) |
                      t.paidBy.equals(currentUserId));
            }
            return inHome & t.splitRatio.isBiggerOrEqualValue(0.0);
          })
          ..orderBy([(t) => OrderingTerm.desc(t.expenseDate)]))
        .watch();
  }

  Future<List<LocalExpense>> getExpenses(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localExpenses)
          ..where((t) {
            final inHome = t.homeId.equals(homeId);
            if (currentUserId != null) {
              return inHome &
                  (t.splitRatio.isBiggerOrEqualValue(0.0) |
                      t.paidBy.equals(currentUserId));
            }
            return inHome & t.splitRatio.isBiggerOrEqualValue(0.0);
          })
          ..orderBy([(t) => OrderingTerm.desc(t.expenseDate)]))
        .get();
  }

  Future<void> deleteExpense(String expenseId) {
    return (delete(localExpenses)..where((t) => t.id.equals(expenseId))).go();
  }

  Stream<List<LocalHabit>> watchHabits(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localHabits)
          ..where((t) {
            final inHome = t.homeId.equals(homeId) & t.isArchived.equals(false);
            // Non-private habits (targetDaysPerWeek >= 0) are visible to all home members.
            // Private habits (targetDaysPerWeek < 0) are strictly visible only to their creator.
            if (currentUserId != null) {
              return inHome &
                  (t.targetDaysPerWeek.isBiggerOrEqualValue(0) |
                      t.createdBy.equals(currentUserId));
            }
            return inHome & t.targetDaysPerWeek.isBiggerOrEqualValue(0);
          })
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<List<LocalHabit>> getHabits(
    String homeId, {
    String? currentUserId,
  }) {
    return (select(localHabits)
          ..where((t) {
            final inHome = t.homeId.equals(homeId) & t.isArchived.equals(false);
            if (currentUserId != null) {
              return inHome &
                  (t.targetDaysPerWeek.isBiggerOrEqualValue(0) |
                      t.createdBy.equals(currentUserId));
            }
            return inHome & t.targetDaysPerWeek.isBiggerOrEqualValue(0);
          })
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<void> deleteHabit(String habitId) async {
    await (delete(localHabitCheckins)..where((t) => t.habitId.equals(habitId))).go();
    await (delete(localHabits)..where((t) => t.id.equals(habitId))).go();
  }

  Stream<List<LocalHabitCheckin>> watchHabitCheckins(
      String homeId, String habitId) {
    return (select(localHabitCheckins)
          ..where((t) => t.homeId.equals(homeId) & t.habitId.equals(habitId))
          ..orderBy([(t) => OrderingTerm.desc(t.checkinDate)]))
        .watch();
  }

  Stream<List<LocalHabitCheckin>> watchAllHabitCheckins(String homeId) {
    return (select(localHabitCheckins)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.desc(t.checkinDate)]))
        .watch();
  }

  Future<List<LocalHabitCheckin>> getAllHabitCheckins(String homeId) {
    return (select(localHabitCheckins)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.desc(t.checkinDate)]))
        .get();
  }

  Stream<List<LocalCalendarEvent>> watchCalendarEvents(String homeId) {
    return (select(localCalendarEvents)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.startTime)]))
        .watch();
  }

  Future<List<LocalCalendarEvent>> getCalendarEvents(String homeId) {
    return (select(localCalendarEvents)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.startTime)]))
        .get();
  }

  Future<void> deleteCalendarEvent(String eventId) {
    return (delete(localCalendarEvents)..where((t) => t.id.equals(eventId))).go();
  }

  Stream<List<LocalOutboxEvent>> watchOutbox(String homeId) {
    return (select(localOutboxEvents)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<List<LocalActivityEvent>> watchActivityEvents(
    String homeId, {
    String? currentUserId,
    List<String>? eventTypeFilter,
    int limit = 50,
    int offset = 0,
  }) {
    final query = select(localActivityEvents)
      ..where((t) {
        Expression<bool> predicate = t.homeId.equals(homeId) &
            t.eventType.isNotIn(const [
              'member_profile_updated',
              'profile_updated',
              'user_profile_updated',
              'avatar_updated',
              'avatar_changed',
              'name_updated',
              'display_name_updated',
              'home_currency_updated',
              'home_updated',
              'preferences_updated',
              'settings_updated',
              'pet_created',
              'pet_renamed',
              'pet_archived',
              'pet_tag_added',
              'pet_tag_removed',
            ]);
        if (currentUserId != null) {
          predicate = predicate &
              (t.isPrivate.equals(false) | t.actorId.equals(currentUserId));
        } else {
          predicate = predicate & t.isPrivate.equals(false);
        }
        if (eventTypeFilter != null && eventTypeFilter.isNotEmpty) {
          predicate = predicate & t.eventType.isIn(eventTypeFilter);
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
      ..limit(limit, offset: offset);

    return query.watch();
  }

  Future<List<LocalActivityEvent>> getActivityEvents(
    String homeId, {
    String? currentUserId,
    List<String>? eventTypeFilter,
    int limit = 50,
    int offset = 0,
  }) {
    final query = select(localActivityEvents)
      ..where((t) {
        Expression<bool> predicate = t.homeId.equals(homeId) &
            t.eventType.isNotIn(const [
              'member_profile_updated',
              'profile_updated',
              'user_profile_updated',
              'avatar_updated',
              'avatar_changed',
              'name_updated',
              'display_name_updated',
              'home_currency_updated',
              'home_updated',
              'preferences_updated',
              'settings_updated',
              'pet_created',
              'pet_renamed',
              'pet_archived',
              'pet_tag_added',
              'pet_tag_removed',
            ]);
        if (currentUserId != null) {
          predicate = predicate &
              (t.isPrivate.equals(false) | t.actorId.equals(currentUserId));
        } else {
          predicate = predicate & t.isPrivate.equals(false);
        }
        if (eventTypeFilter != null && eventTypeFilter.isNotEmpty) {
          predicate = predicate & t.eventType.isIn(eventTypeFilter);
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
      ..limit(limit, offset: offset);

    return query.get();
  }

  Future<int> clearProfileActivityEvents() async {
    return (delete(localActivityEvents)
          ..where((t) => t.eventType.isIn(const [
                'member_profile_updated',
                'profile_updated',
                'user_profile_updated',
                'avatar_updated',
                'avatar_changed',
                'name_updated',
                'display_name_updated',
                'home_currency_updated',
                'home_updated',
                'preferences_updated',
                'settings_updated',
                'pet_created',
                'pet_renamed',
                'pet_archived',
                'pet_tag_added',
                'pet_tag_removed',
              ])))
        .go();
  }

  Future<void> recordActivityEvent(LocalActivityEventsCompanion event) async {
    await into(localActivityEvents).insertOnConflictUpdate(event);
  }

  Future<bool> hasActivityEvent(String eventId) async {
    final row = await (select(localActivityEvents)
          ..where((t) => t.id.equals(eventId)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> updateActivityEventSyncStatus(
      String eventId, String syncStatus) async {
    await (update(localActivityEvents)..where((t) => t.id.equals(eventId)))
        .write(LocalActivityEventsCompanion(syncStatus: Value(syncStatus)));
  }

  Stream<LocalNotificationPreference?> watchNotificationPreferences(
      {String id = 'default'}) {
    return (select(localNotificationPreferences)
          ..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  Future<LocalNotificationPreference?> getNotificationPreferences(
      {String id = 'default'}) {
    return (select(localNotificationPreferences)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<void> saveNotificationPreferences({
    String id = 'default',
    required bool muteSubscriptions,
    required bool muteLists,
    required bool muteExpenses,
    required bool muteHabits,
    required bool muteCalendar,
  }) async {
    await into(localNotificationPreferences).insertOnConflictUpdate(
      LocalNotificationPreferencesCompanion(
        id: Value(id),
        muteSubscriptions: Value(muteSubscriptions),
        muteLists: Value(muteLists),
        muteExpenses: Value(muteExpenses),
        muteHabits: Value(muteHabits),
        muteCalendar: Value(muteCalendar),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  // --- ROADMAP ITEMS ---

  Stream<List<LocalRoadmapItem>> watchRoadmapItems(String homeId) {
    return (select(localRoadmapItems)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<List<LocalRoadmapItem>> getRoadmapItems(String homeId) {
    return (select(localRoadmapItems)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<void> deleteRoadmapItem(String itemId) {
    return (delete(localRoadmapItems)..where((t) => t.id.equals(itemId))).go();
  }

  // --- ROUTINES ---

  Stream<List<LocalRoutine>> watchRoutines(String homeId) {
    return (select(localRoutines)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<List<LocalRoutine>> getRoutines(String homeId) {
    return (select(localRoutines)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Stream<List<LocalRoutineEvent>> watchRoutineEvents(String routineId) {
    return (select(localRoutineEvents)
          ..where((t) => t.routineId.equals(routineId))
          ..orderBy([(t) => OrderingTerm.asc(t.startMinutes)]))
        .watch();
  }

  Stream<List<LocalRoutineEvent>> watchAllRoutineEvents(String homeId) {
    return (select(localRoutineEvents)
          ..where((t) => t.homeId.equals(homeId))
          ..orderBy([(t) => OrderingTerm.asc(t.startMinutes)]))
        .watch();
  }

  Future<List<LocalRoutineEvent>> getRoutineEvents(String routineId) {
    return (select(localRoutineEvents)
          ..where((t) => t.routineId.equals(routineId))
          ..orderBy([(t) => OrderingTerm.asc(t.startMinutes)]))
        .get();
  }

  // --- IDEMPOTENT SYNC LEDGER & DELETION TOMBSTONES ---

  Future<void> recordAppliedEvent(String eventId) async {
    await into(localAppliedEvents).insertOnConflictUpdate(
      LocalAppliedEventsCompanion.insert(
        id: eventId,
        appliedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<bool> hasAppliedEvent(String eventId) async {
    final row = await (select(localAppliedEvents)
          ..where((t) => t.id.equals(eventId)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> recordTombstone(
    String entityId,
    String entityType, {
    DateTime? deletedAt,
  }) async {
    await into(localDeletedTombstones).insertOnConflictUpdate(
      LocalDeletedTombstonesCompanion.insert(
        id: entityId,
        entityType: entityType,
        deletedAt: (deletedAt ?? DateTime.now()).toUtc(),
      ),
    );
  }

  Future<LocalDeletedTombstone?> getTombstone(String entityId) {
    return (select(localDeletedTombstones)
          ..where((t) => t.id.equals(entityId)))
        .getSingleOrNull();
  }

  Future<void> clearTombstone(String entityId) async {
    await (delete(localDeletedTombstones)..where((t) => t.id.equals(entityId)))
        .go();
  }

  Future<bool> isTombstoned(String entityId) async {
    final row = await getTombstone(entityId);
    return row != null;
  }

  // --- UNSHARED ENTRIES (`V3.20g`) ---

  Future<bool> isUnsharedEntry(String entityId) async {
    final row = await (select(localUnsharedEntries)
          ..where((t) => t.id.equals(entityId)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> markUnsharedEntry({
    required String id,
    required String homeId,
    required String kind,
  }) =>
      into(localUnsharedEntries).insertOnConflictUpdate(
        LocalUnsharedEntriesCompanion.insert(
          id: id,
          homeId: homeId,
          kind: kind,
          createdAt: DateTime.now().toUtc(),
        ),
      );

  /// Drops the mark of an entry that is gone from this phone (`V3.20h`: an
  /// undone tick that never left).
  Future<void> unmarkUnsharedEntry(String id) =>
      (delete(localUnsharedEntries)..where((t) => t.id.equals(id))).go();

  /// The ids of this home's entries that never left this phone.
  Stream<Set<String>> watchUnsharedEntryIds(String homeId) =>
      (select(localUnsharedEntries)..where((t) => t.homeId.equals(homeId)))
          .watch()
          .map((rows) => {for (final r in rows) r.id});

  // --- FIRST-RUN RECORD COUNTS (`design/specs/16-first-run.md` §3) ---

  Future<FirstRunCounts> getFirstRunCounts(String homeId) async {
    if (_isClosed || homeId.isEmpty) return FirstRunCounts.empty;
    final row = await customSelect(
      '''
      SELECT
        (SELECT COUNT(*) FROM local_expenses WHERE home_id = ?1) AS expenses_count,
        (SELECT COUNT(*) FROM local_calendar_events WHERE home_id = ?1) AS events_count,
        (SELECT COUNT(*) FROM local_habits WHERE home_id = ?1 AND is_archived = 0) AS habits_count,
        (SELECT COUNT(*) FROM local_habit_checkins WHERE home_id = ?1) AS checkins_count,
        (SELECT COUNT(*) FROM local_list_items WHERE home_id = ?1) AS list_items_count,
        (SELECT COUNT(*) FROM local_subscriptions WHERE home_id = ?1) AS commitments_count,
        (SELECT COUNT(*) FROM local_routine_events WHERE home_id = ?1) AS routine_events_count,
        (SELECT COUNT(*) FROM local_activity_events WHERE home_id = ?1 AND event_type NOT IN (
          'member_profile_updated',
          'profile_updated',
          'user_profile_updated',
          'avatar_updated',
          'avatar_changed',
          'name_updated',
          'display_name_updated',
          'home_currency_updated',
          'home_updated',
          'preferences_updated',
          'settings_updated',
          'pet_created',
          'pet_renamed',
          'pet_archived',
          'pet_tag_added',
          'pet_tag_removed',
          'budget_month_updated',
          'budget_month_deleted',
          'income_created',
          'income_updated',
          'income_deleted',
          'income_amount_deleted',
          'income_receipt_updated',
          'income_receipt_deleted',
          'money_date_mark_updated',
          'money_date_mark_deleted',
          'pay_allocation_created',
          'pay_allocation_updated',
          'pay_allocation_deleted',
          'commitment_payment_updated',
          'commitment_payment_deleted',
          'account_added',
          'account_updated',
          'account_stopped',
          'account_deleted',
          'statement_checked',
          'statement_check_deleted',
          'saving_kind_upserted',
          'saving_kind_archived',
          'saving_goal_added',
          'saving_goal_updated',
          'saving_goal_closed',
          'saving_goal_deleted',
          'saving_goal_reached',
          'saving_plan_upserted',
          'saving_plan_deleted',
          'saving_entry_upserted',
          'saving_entry_deleted',
          'saving_values_updated',
          'saving_value_deleted',
          'saving_bring_in_recorded'
        )) AS activity_count,
        (
          SELECT CASE WHEN (
            EXISTS(
              SELECT 1 FROM local_activity_events a
              LEFT JOIN local_homes h ON h.id = a.home_id
              WHERE a.home_id = ?1 AND (
                a.event_type IN ('member_profile_updated', 'partner_joined', 'member_joined')
                OR (h.created_by IS NOT NULL AND a.actor_id != '' AND a.actor_id != h.created_by)
              )
            )
            OR EXISTS(
              SELECT 1 FROM local_outbox_events o
              LEFT JOIN local_homes h ON h.id = o.home_id
              WHERE o.home_id = ?1 AND (
                o.event_type IN ('member_profile_updated', 'partner_joined', 'member_joined')
                OR o.sync_status = 'syncedToPartner'
                OR (h.created_by IS NOT NULL AND o.actor_id != '' AND o.actor_id != h.created_by)
              )
            )
          ) THEN 1 ELSE 0 END
        ) AS has_partner_in_db
      ''',
      variables: [
        Variable.withString(homeId),
      ],
      readsFrom: {
        localHomes,
        localExpenses,
        localCalendarEvents,
        localHabits,
        localHabitCheckins,
        localListItems,
        localSubscriptions,
        localRoutineEvents,
        localActivityEvents,
        localOutboxEvents,
      },
    ).getSingle();

    return FirstRunCounts(
      expenses: row.read<int>('expenses_count'),
      events: row.read<int>('events_count'),
      habits: row.read<int>('habits_count'),
      habitCheckins: row.read<int>('checkins_count'),
      listItems: row.read<int>('list_items_count'),
      commitments: row.read<int>('commitments_count'),
      routineEvents: row.read<int>('routine_events_count'),
      activity: row.read<int>('activity_count'),
      hasPartnerInDb: row.read<int>('has_partner_in_db') != 0,
    );
  }

  Stream<FirstRunCounts> watchFirstRunCounts(String homeId) {
    if (_isClosed || homeId.isEmpty) {
      return const Stream<FirstRunCounts>.empty();
    }
    return Stream<FirstRunCounts>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        if (!active || _isClosed || controller.isClosed) return;
        try {
          final counts = await getFirstRunCounts(homeId);
          if (active && !_isClosed && !controller.isClosed) {
            controller.add(counts);
          }
        } catch (e, st) {
          if (active && !_isClosed && !controller.isClosed) {
            controller.addError(e, st);
          }
        }
      }

      unawaited(emit());
      final sub = tableUpdates().listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return sub.cancel();
      };
    }, isBroadcast: true);
  }
}

/// A [QueryExecutor] decorator that enforces strictly read-only SQLite access.
///
/// Used by [AppDatabase.readOnly] in the background notification isolate and in
/// pipeline tests to guarantee zero writes to the database or outbox.
class ReadOnlyQueryExecutor extends QueryExecutor {
  final QueryExecutor _inner;
  final bool suppressMigrations;
  int writeAttempts = 0;
  int selectCount = 0;

  ReadOnlyQueryExecutor(
    this._inner, {
    this.suppressMigrations = true,
  });

  QueryExecutor get inner => _inner;

  @override
  SqlDialect get dialect => _inner.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) async {
    final effectiveUser = suppressMigrations
        ? _NoMigrationExecutorUser(user.schemaVersion)
        : user;
    return _inner.ensureOpen(effectiveUser);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) {
    selectCount += 1;
    return _inner.runSelect(statement, args);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: INSERT is forbidden in the read-only notification pipeline.',
    );
  }

  @override
  Future<int> runUpdate(String statement, List<Object?> args) {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: UPDATE is forbidden in the read-only notification pipeline.',
    );
  }

  @override
  Future<int> runDelete(String statement, List<Object?> args) {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: DELETE is forbidden in the read-only notification pipeline.',
    );
  }

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: custom SQL ($statement) is forbidden in the read-only notification pipeline.',
    );
  }

  @override
  Future<void> runBatched(BatchedStatements statements) {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: batched writes are forbidden in the read-only notification pipeline.',
    );
  }

  @override
  TransactionExecutor beginTransaction() {
    writeAttempts += 1;
    throw StateError(
      'ReadOnlyQueryExecutor: transactions are forbidden in the read-only notification pipeline.',
    );
  }

  @override
  QueryExecutor beginExclusive() => this;

  @override
  Future<void> close() => _inner.close();
}

class _NoMigrationExecutorUser extends QueryExecutorUser {
  @override
  final int schemaVersion;

  _NoMigrationExecutorUser(this.schemaVersion);

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

/// `'YYYY-MM-DD'` for [d] (`V3.7a`).
String formatTimeDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Maps a v2 routine's days (JSON `[1..7]`) to a v3 frequency (`V3.7a` item
/// 3): all seven days `'daily'`, exactly one day `'weekly'`, otherwise
/// `'days'` (including an empty or unreadable list).
String routineFrequencyFromDaysJson(String? daysJson) {
  final days = <int>{};
  if (daysJson != null && daysJson.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(daysJson);
      if (decoded is List) {
        for (final d in decoded) {
          final n = d is num ? d.toInt() : int.tryParse(d.toString());
          if (n != null && n >= 1 && n <= 7) days.add(n);
        }
      }
    } on FormatException {
      // Unreadable days fall through to 'days'.
    }
  }
  if (days.length == 7) return 'daily';
  if (days.length == 1) return 'weekly';
  return 'days';
}

/// The eight default Documents folders, in frame order (`V3.8a`, frame
/// 486:33563): a fixed key for the id, and the name.
const List<(String, String)> kDefaultDocFolders = <(String, String)>[
  ('ids', 'IDs'),
  ('insurance', 'Insurance'),
  ('education', 'Education'),
  ('medical', 'Medical'),
  ('work', 'Work'),
  ('home', 'Home'),
  ('vehicle', 'Vehicle'),
  ('warranties', 'Warranties'),
];

/// Fixed id of a default Documents folder (`V3.8a`).
String defaultDocFolderId(String homeId, String key) =>
    'doc_folder:$homeId:$key';
