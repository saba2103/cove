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

## The More front page (V3.8b, frame 486:32987)
- `lib/v3/more/v3_more_page.dart` is the More tab in the v3 shell; it replaces the v2 `ProfileScreen` there. Profile and settings (still v2 until V3.8i) is pushed from the photo and from the "Profile and settings" row.
- Card lines, all from this phone's records (`lib/v3/more/more_page_providers.dart`):
  - To-do lists: "N open" (open items in lists that are not archived), "All done" at zero (prototype copy).
  - Mood: "Checked in" once the viewer's own entry for today exists, else "How was today?". A partner's entry never counts.
  - Documents: "N papers · M due"; due means the paper ends within 30 days or has ended (the first reminder is 30 days before). "Keep your papers in one place" with no papers (prototype copy). "Set a screen lock on this phone to keep papers safe." when the phone has no lock, "Available in the Cove Android app" on the web. `v3DocumentsAccessProvider` is "available" until V3.8g wires `local_auth`.
  - Accounts and cards: "N cards · M accounts" (active cards and bank accounts; stopped ones are left out).
  - While the records load, a card shows its title with no line.
- Statement check card: the first active card whose statement is in and not checked. "Check it" opens the Phase 5 sheet. "Later" puts off that statement only, on this phone, per home and person (shared preferences `v3_more_statement_later_<home>|<user>`); the next statement shows again. No toast (none in the frame or the prototype for this statement rule).
- Unshipped pages: `V3MorePage.shippedDoors` lists the cards whose page has shipped (Accounts and cards now). Others show only outside release builds (`v3MoreShowUnshippedProvider`) and open a plain debug placeholder (`V3MoreComingPage`). Each of V3.8c to V3.8j adds its door to `shippedDoors` and replaces the placeholder.
- Back: pages opened from More are pushed routes, so back returns to More. A Lists deep link (notification or home-screen widget, `v2OverrideChild`) now steps back to More, then Home.

## To-do lists (V3.8c, frames 486:33064, 486:33108, 486:36075)
- `lib/v3/more/v3_todo_page.dart` replaces the v2 Lists screen when the v3 flag is on. It is pushed over More (from the More card, `openV3Lists`, and `AppShell`'s `todo` destination used by list notifications and the home-screen widget), so back returns to More. A deep link picks its list through `selectedListIdProvider`; the page clears it once read.
- Order: lists and items sort by `sortOrder`, then `createdAt`. New lists and items go last (`max + 1`). Dragging open items writes `sort_order` only for the items whose place changed (silent `list_item_updated`); dragging list chips sends `lists_reordered`. Done items sort by when they were ticked, newest first. The page shows the dragged order at once and drops it when the records agree.
- Count line: open to-dos in every shown list, then "added by you", "added by <partner>" or "added by both of you" from `createdBy`; no "added by" without a partner; "All done" when none is open.
- Progress: a list with at least one done item shows "N of M done" and one segment a to-do (green done, line grey open); over 40 to-dos it is one split bar.
- Owner: from `owner` only (no fallback to who added it). `both` / `either` from v2 show both photos; the item sheet then selects no chip and keeps the value unless one is picked.
- Archive: v2's `list_archived` deletes the list and its items on arrival, so v3 sends `list_updated { id, is_archived }` instead (silent). A v20 phone ignores it. There is no place yet to see archived lists; Undo is the only way back (Saba to decide).
- Move: `list_item_updated` may carry `list_id`; it applies only when that list exists and is not tombstoned.
- Delete a list: hidden at once, committed after the Undo window (`PendingDeleteService.defaultToastDuration`, 5 s) through `ListController.deleteList`. Delete an item: `PendingDeleteService` as in v2.
- The + in the header puts the caret in "Add to <list>" until V3.8d brings the Add a to-do sheet.
