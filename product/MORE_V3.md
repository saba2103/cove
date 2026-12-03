# More v3: data (V3.8a, schema v21)

Phase 8 data layer for To-do lists, Mood and Documents. No UI or maths here; later prompts read these records.

## Schema v21 (additive only)
| Table | New |
|---|---|
| `LocalLists` | `sortOrder` (default 0) |
| `LocalListItems` | `estimateMinutes` (null: no estimate), `sortOrder` (default 0) |
| `LocalMoodEntries` | one row per person per date (unique `homeId, memberId, date`): `level` 1..5, `fine` 0..100 (the slider), `feelingsJson`, `line`, `isShared` (default false), `createdAt`, `updatedAt` |
| `LocalGoodThings` | `entryId`, `position` 1..3, `body` (the prompt's `text`; a column named `text` breaks Drift's generated schema code) |
| `LocalMoodAttachments` | `id`, `entryId`, `kind` photo/voice, `localPath` |
| `LocalDocFolders` | `homeId`, `name`, `sortOrder`, `isDefault` |
| `LocalPapers` | `folderId`, `name`, `ownerMemberId`, `visibility` both/justOwner (default justOwner), `endsOn` (`YYYY-MM-DD`), `kind` ends/renews, `remindDaysJson` (default `[30,7]`), `detailsJson`, `createdAt`, `updatedAt`, `deletedAt` |
| `LocalPaperVersions` | `paperId`, `isCurrent`, `addedAt`, `endsOn` |
| `LocalPaperFiles` | `versionId`, `position`, `localPath`, `bytes`, `mime` |

- `sortOrder` on lists and items is nullable with a default (the `owner` pattern), so rows built by hand keep compiling. Read null as 0.
- Dates without a time (`date`, `endsOn`) are `YYYY-MM-DD` text, like the Time tables.
- `localPath` is **relative** to the app-private folder `<app documents>/cove_private` (`lib/v3/more/more_files.dart`), for example `papers/<id>.enc`. A restore onto a phone whose app folder has another absolute path still finds its files. Absolute paths and `..` are refused.
- `detailsJson` keys used by the fixture: `insurer`, `policyLast4` (last four only), `covers`; a person may add more.

## Back-fills and defaults (once, idempotent)
- **Order:** each home's lists and each list's items are numbered 0, 1, 2... by `createdAt` (then id). A group is numbered only while every row in it is still 0, so a second run, or a list someone has ordered, is untouched.
- **Default folders:** IDs, Insurance, Education, Medical, Work, Home, Vehicle, Warranties (frame 486:33563 order), with fixed ids `doc_folder:<homeId>:<key>`. Both phones make the same eight without syncing, so a shared paper's folder resolves on either. Made in the v21 migration, when a home is created or joined on this phone (`HomeController`), when a `home_created` event lands, and after restoring a pre-v21 backup. Readers (V3.8g) should also call `ensureDefaultDocFolders` before listing folders. A default someone removed (tombstoned) is not made again; a renamed one keeps its name.
- Both run in the v21 migration and after restoring an older backup.

## Sync (Phase 8 decisions 4 and 5)
| Kind | When | Carries |
|---|---|---|
| `mood_entry_saved` | an entry that is shared | level, fine, feelings, line, good things. Never attachments. |
| `mood_entry_withdrawn` | a shared entry is made private or deleted | the id only |
| `paper_saved` | a paper shared with both | name, folder, owner, ends on, kind, reminder days, details. Never files, versions or paths. |
| `paper_withdrawn` | a shared paper is made just the owner's, or deleted | the id only |

- `MoreWriter` (`lib/v3/more/more_writer.dart`) is the only writer. A private entry or paper is written straight to the database: no outbox row, no applied event, no activity row, no tombstone, no log line.
- A withdrawal is written privately first, then sent. On arrival it drops only a shared copy (`isShared` true, or `visibility` both and not deleted), so the phone that made it private keeps its own row and files. It leaves a tombstone, so a late copy of an older share cannot bring it back; sharing again later clears it.
- Incoming saves are last-writer-wins on `updatedAt`. A second entry for the same person and date gives way to the newer one.
- A paper event that says anything but `both` is ignored on arrival.
- Versions and files never sync. On Ancy's phone a shared paper has no versions; V3.8h shows "The file is on Saba's phone."
- Custom folders do not sync (only the defaults exist on both phones). A shared paper in a custom folder points at a folder the other phone does not have; V3.8g decides.
- To-do: `estimate_minutes` and `sort_order` ride on `list_item_added` / `_updated`, `sort_order` on `list_created`, and `lists_reordered` now also sets list `sortOrder`. A missing key keeps the stored value; an explicit null estimate clears it.
- All four new kinds are silent in the activity log and in `notify-partner`. `SyncEngineImpl.loggableEventType` writes them as `private` in log lines.
- A v20 phone ignores the new kinds and catches up once after upgrading (`reconcileUnprojectedV21MoreEvents`).

## Backup
- The new tables are in the snapshot automatically (`allTables`).
- `BackupSnapshotService` adds `files`: each referenced paper page and mood attachment, as its at-rest ciphertext, base64, keyed by relative path, inside the same sealed envelope. Restore writes them back under the app-private folder. A missing file is left out.
- Size: see the V3.8a report (`build/reports/V3.8a.md`) for the 50 papers × 3 MB measurement.
