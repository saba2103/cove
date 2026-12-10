# File sync (Phase 18)

*10 Dec 2026, V3.18a.* How a paper's files and a Mood entry's photos and voice notes reach the other phone. The server works like the event relay: it holds sealed bytes for a short time and never a name, a kind or a meaning.

## What travels
- **Papers:** every file of every version of a paper shared with both. A "Just you" paper never uploads anything.
- **Mood:** photos and voice notes on a shared entry. A "Just me" entry never uploads anything.
- Web has no files (`cove_private` is null there), so none of this runs on web.

## The flow
1. **Seal.** Files are already sealed on disk (`CVF1` + 12-byte nonce + AES-256-GCM, key from the home key, label `cove-paper-files/v1`, `paper_crypto.dart`). The sealed bytes are uploaded unchanged. Nothing is opened to send it.
2. **Upload.** The sender's `FileSyncService` puts the bytes in the private bucket `cove-files` under `<home_id>/<file_id>`. The file id is a random lowercase UUID, the same id as the local `LocalPaperFiles` or `LocalMoodAttachments` row.
3. **`file_stored` event.** Once the upload succeeds, an encrypted event through `home_events` tells the other phone what the file belongs to and where it is.
4. **Download.** The partner's phone creates a 'down' transfer, downloads the bytes, checks the size against the event and `PaperCrypto.isSealed`, and writes them sealed into `cove_private`.
5. **`file_received` event.** The partner's phone confirms it has the file.
6. **Delete the stored copy.** On `file_received` the sender removes the object (PROPOSED 1). The 'up' row stays 'done' with `receivedAt`, as the record that the partner has it.

Taking a file back ("Just you", "Just me"), deleting a paper, version, entry or attachment, **Leave** and **Delete everything** all remove the stored copy (`file_removed`, then delete the object). Delete everything calls `FileSyncService.deleteAllStoredForHome(homeId)`; Phase 20 adds the other phone's confirmation.

## Event shapes (V3.18c, encrypted like every event, all silent for push)
| Kind | Payload |
|---|---|
| `file_stored` | `file_id`, `owner` ('paper' or 'mood'), `parent_id`, `position`, `bytes`, `mime`, `remote_name` (`<home_id>/<file_id>`), `added_at`; for a paper also `version_id`, `version_added_at`, `version_ends_on`, `is_current`; for Mood also `kind` ('photo' or 'voice') |
| `file_removed` | `file_id` (and `version_id` when a paper version is emptied) |
| `file_received` | `file_id`, written by the phone that stored the download |

Never a file name, never a path on the phone. Older phones ignore all three kinds. A `file_stored` that arrives before its paper or entry waits; a `file_removed` that arrives first stops the later `file_stored`.

Built in V3.18c (`more_data.dart`, `more_writer.dart`, `more_projection.dart`). The writer sends a file event only while the parent is shared (a paper with both and not deleted, a shared mood entry). If not, it sends nothing and returns `false`. On arrival:
- **`file_stored`** makes a 'down' row, 'waiting', and keeps the event's facts in `facts_json` for V3.18f. If this phone already has the file (the sender itself), nothing happens.
- **`file_removed`** drops the 'down' row, the file row and the bytes, and deletes a version left empty, making the newest remaining version current. A paper kept "Just you" or a "Just me" entry keeps its files. The sender keeps its 'up' row, because it still has a stored copy to delete (V3.18h).
- **`file_received`** stamps `receivedAt` on the sender's 'up' row.

Order: `file_removed` leaves the marker `file:<id>`. A parent withdrawn after the event, or deleted on this phone, makes `file_stored` a no-op, and a withdrawal drops that parent's 'down' rows. A v22 phone records the three kinds as seen and changes nothing else.

## Transfer states (V3.18b, local table `LocalFileTransfers`, schema v23)
One row per file and direction ('up' or 'down'). States: `waiting`, `working`, `failed`, `done`, `refused`. A failed try waits 30 s, then 2 min, 10 min, 1 h, then 6 h each time after that. `refused` means the file is over the size cap and is never tried again. The table is local only. It is not backed up or exported, and after a restore, transfers start again from the files on disk.

Built in V3.18b as `lib/v3/more/files/file_transfers.dart` (`FileTransfers`). One row per file on each phone (`fileId` is the primary key; the sender's row is 'up', the receiver's 'down'). Enqueueing the same file again keeps its one row as it is. `due(now)` returns waiting and failed rows whose time has come, plus a 'working' row whose try started 15 minutes ago or more (the app closed mid-try), so a transfer survives the app being closed. `reason` keeps only a short code (a lowercase letter, then letters, digits or `_`, at most 32, so `too_big` and `badFile` both fit), anything else is stored as `error`. `outstandingBytes(homeId)` counts the stored copies of that home the partner has not confirmed: 'up' rows with `storedAt` and no `receivedAt`. Rows not yet uploaded are left out so the 300 MB ceiling cannot block itself (PROPOSED: the prompt said every 'up' row without `receivedAt`). The home comes from the paper or mood entry the row belongs to. `AppDatabase.notBackedUpTables` lists the table; the backup skips it and a restore empties it.

What the person sees (V3.18i, PROPOSED, NO-FRAME): "Sending", "On its way", "Couldn't send. Try again", "Stays on this phone", "On <name>'s phone". When all is well, nothing shows. Built in V3.18i (`lib/v3/more/files/file_transfer_line.dart`): an 'up' row waiting or working is "Sending", failed is "Couldn't send. Try again" (the link makes the failed rows due now and runs the engine), refused is "Stays on this phone"; a 'down' row not done is "On its way"; done shows nothing. Several files shown together get one line: a failure first, then anything moving, then refused. The line is hidden on web and without Supabase. The other person's paper with nothing here and nothing coming keeps "The file is on <name>'s phone."

## What the server can and cannot see
- **Can see:** each object's size, its upload time, the home id, the random file id, and who uploaded it (Storage's owner column).
- **Cannot see:** the content, the file name, whether it is a paper, a photo or a voice note, which paper or entry it belongs to, or any date it is about. Those facts travel only inside the encrypted `file_stored` event.

## Rules on the server (`supabase/migrations/20261210000000_v3_file_sync.sql`)
- Bucket `cove-files`: private, 11 MB a file (10 MB plus the seal), `application/octet-stream` only.
- `storage.objects` rules for this bucket only, for signed-in users only: **read, add, remove** when the first part of the name is a home you belong to (`public.is_home_member`, the same test the relay tables use) and the name has the shape `<home_id>/<lowercase uuid>`. The home part allows letters, digits, `_` and `-`, because older home ids such as `home_nest` are not UUIDs. There is **no update rule**: a file is written once, and a replaced file gets a new id. Nothing is allowed for anon.

## Limits
- Papers 10 MB a file (`PaperFileLimits.maxBytes`). A bigger file is `refused`, stays on its phone and keeps working there.
- Mood voice notes up to 60 seconds; photos as today.
- **300 MB per home waiting to be received** (PROPOSED 3). Over that, uploads stay "waiting" until the partner's `file_received` brings the total down.

## Offline
Nothing is lost. Files stay on the phone and the rows stay `waiting`. Being offline or signed out does not count as a try. The engine runs on app start, when a file is queued, when the connection comes back, when `file_received` arrives, and once from the existing background task (PROPOSED 6). It never runs twice at the same time. If a removal can't reach the server, it is retried with the same backoff and never blocks the person.

## The engine (V3.18d)
- `lib/v3/more/files/file_sync_storage.dart`: `FileSyncStorage` (`upload`, `download`, `remove`, `exists`) is the only code that touches Supabase Storage. `SupabaseFileSyncStorage` uploads with no upsert, and treats a 409 "already exists" as done. Errors leave as one of `offline`, `notSignedIn`, `tooBig`, `noBucketOrRules`, `serverBusy`, `other`, and the text of the error is the code only. `FakeFileSyncStorage` is for tests. It can fail, time out, run out of space, be slow and tamper with bytes.
- `lib/v3/more/files/file_sync_service.dart`: `FileSyncService.run()` works the due rows with at most two at once. A call made while a run is going joins that run, and the run looks once more at the end.
  - **Up:** the parent must still be shared, otherwise the row is dropped. A sealed file over 11 MB is `refused`. If the home's unconfirmed stored copies plus this file would pass 300 MB, the row stays `waiting` with no try counted. Otherwise the sealed bytes are uploaded unchanged, the row is marked `done` and `file_stored` is written. If the parent went private while the bytes were on the way, the stored copy is queued for removal.
  - **Down:** the size must match the event's `bytes` and the bytes must pass `PaperCrypto.isSealed`. A mismatch is `failed` with reason `badFile`, and nothing is written. Good bytes go to `papers/<paper id>/<file id>.enc` or `mood/<entry id>/<file id>.enc` through a temp file and a rename. Then the optional `FilePlacer` runs (V3.18f and V3.18g create the paper file or attachment row), the row is marked `done` and `file_received` is written. Nothing is ever opened or decrypted.
  - **Remove:** `FileTransfers.enqueueRemove` turns the file's row into direction `remove`, with `{"remote_name": ...}` in `facts_json` because the parent may be gone. The row uses the same backoff and is deleted once the copy is removed. There is no schema change.
  - **Offline or signed out:** the row goes back to how it was, no try is counted, and the run stops. While the app is open, the engine looks again after 1 minute. After a failure, it looks again when the backoff ends.
- **When it runs:** on app start and on every return to the app (`app_shell.dart`), when something is queued (`FileTransfers.onQueued`, through `fileTransfersProvider`), when a `file_stored` or `file_received` is applied (`LocalStateStoreImpl.onFileEvent`), and once after each nightly backup (`BackgroundBackupRunner` → `FileSyncBackground.runOnce`, with a 5-minute limit, then a flush of the outbox). The app has no connectivity package, and none was added. "Connection back" means a return to the app, or the 1-minute look after an offline stop.
- **Background and restart (V3.18j):** when the app goes to the background (`paused` or `hidden`), `FileSyncService.appBackgrounded()` stops the engine. No new file starts, the files already moving finish, and no retry timer is set. `appResumed()` and a `run()` start it again on return. While the app is away, only the background task's own run (`FileSyncBackground`, a separate service with no timers) moves files. On app start, `FileTransfers.resumeCutOff()` puts rows left 'working' by a closed app back to 'waiting', with no try counted, so they go at once instead of after the 15-minute cut-off. An upload that reached the server before the close counts as done when it is sent again, because a name is never stored twice.
- Nothing is logged: the outcome lives in the row's `state` and `reason` code (the app's log-call ratchet allows no new log lines). Supabase start-up failing is now silent too: it was a `debugPrint` in `main.dart`.

## Papers going up (V3.18e)
- `lib/v3/documents/paper_file_uploads.dart` (`PaperFileUploads`) queues 'up' rows; `PapersRepository` calls it after the paper's details event, never waits for the network and never fails because of it.
- **Who uploads:** only the phone whose viewer is the paper's `ownerMemberId`, and only while the paper is 'both' and not deleted. The partner never uploads, so a downloaded copy does not bounce back. (A version the partner adds to a shared paper stays on the partner's phone.)
- **When:** a new paper or a new version queues its new files (`_addVersion` is the only place a file is added; every file gets a new id, so a replaced file or a new version is a new stored object). Made shared: every file, current version first, then History newest first. Made "Just you": every 'up' row with no stored copy yet is taken back (`FileTransfers.unqueueUp`); stored copies are V3.18h's. A details-only edit touches no file.
- **Order:** `FileTransfers.due` now goes by due time, then the order rows were queued (`rowid`), so the current version goes first.
- **Files from before the update** (PROPOSED 2): on the first start while signed in, `queueExistingOnce` queues the files of every paper shared with both that this phone owns, and sets the settings flag `cove_v3_18e_shared_paper_files_queued` (SharedPreferences). A file not on disk (`didNotComeBack`) is skipped; a file over 10 MB gets a 'refused' row (`enqueueRefused`) and never goes.

## Papers coming down (V3.18f)
- `PaperFileDownloads.place` is the engine's placer for papers. The sealed bytes go to `papers/<paper id>/<file id>.enc` (the path `PaperFileStore` already uses, so deleting a paper still removes its folder), are opened once with the home key to prove they are good (a file that does not open is deleted, `failed` with `badFile`), then the version row (if new) and the file row are written in one transaction.
- **Current version:** the one with the latest `addedAt` on this phone (ties: larger id). `is_current` in the event is a hint only.
- **Order:** files before their paper wait (no try counted) and `paper_saved` starts the engine. A paper withdrawn while a file is on the way: the row and bytes go. A paper deleted or "Just you" here, or a file removed: the same.
- **No room:** `failed` with `noRoom`, nothing partial left (temp file and rename).
- **Status:** `PaperFileStatus.comingNow` (a 'working' row), `waiting` ('waiting' or 'failed'), `onOtherPhone` (nothing queued); a placed file is `here`.

## Mood files (V3.18g)
- **Up:** only the entry's author queues, and only while the entry is shared (`MoreWriter.afterMoodSaved` after every save, and the Mood page after adding a photo or voice note). "Just me" takes back anything not yet stored. Position is photo 0, voice 1.
- **Down:** `MoodFileDownloads.place` writes the row at `mood/<entry id>/<file id>.enc`. The bytes stay sealed and are only opened in memory or in the playback scratch copy. An entry not here yet waits; a withdrawn one drops the file. A newer photo or voice note replaces the older one of the same kind.
- **Existing files** (PROPOSED 2, `kUploadExistingMoodFiles`): seals plain files first (`MoodFileVault.migrate`), then queues the author's shared entries once. Never "Just me" entries.

## Taking back and deleting (V3.18h)
| What happens | This phone (the one that stored it) | The other phone |
|---|---|---|
| Paper made "Just you", paper deleted, day made "Just me", day deleted | `file_removed` for each copy stored and not yet received (sent after the private write, before `*_withdrawn`). Applying the withdrawal here turns every copy stored before it into a 'remove' row. | `*_withdrawn` drops the shared copy with its versions, file rows and bytes. |
| Earlier version deleted (owner only) | `file_removed` with `version_id` for each file, then its stored copy is queued for removal | drops those files and tidies the empty version |
| Photo or voice note removed or replaced | `file_removed` and removal when the Mood page closes (after the Undo window) | drops the attachment and its bytes |
| `file_received` arrives | the stored copy is removed and the row stays `done` with `receivedAt` and no `storedAt` (skipped if `kKeepStoredCopyAfterReceipt`) | none |
| Leave | `deleteAllStoredForHome` runs first, while still a member. Unreachable copies stay queued and go when back online and signed in. No event is written. | keeps the files it already has |
| Delete everything | `deleteAllStoredFiles` (every home), then the wipe, whatever the result. Unreachable copies are counted in the result only. | none (Phase 20 adds its confirmation) |
| App start | `sweepUnwanted`: this phone's 'up' rows whose parent is gone, private or deleted, or whose file row is gone | none |

- Only this phone's own 'up' and 'remove' rows are ever removed. Each name must be exactly `<home id>/<file id>` of that row (`FileSyncService.isOwnName`), so no other member's object and nothing outside the home folder is ever touched.
- Shared again: a later `file_stored` clears the `file:<id>` marker, and queuing an 'up' row replaces a removal that has not started. The files go and arrive again.

## PROPOSED choices and the constants that flip them (tracker p18a)
| # | Choice | Switch |
|---|---|---|
| 1 | Delete the stored copy once the partner confirms it | `kKeepStoredCopyAfterReceipt` (default `false`) |
| 2 | Files that already exist upload after the update, including Mood files on entries already shared | `kUploadExistingMoodFiles` (default `true`) |
| 3 | 300 MB per-home ceiling of files waiting to be received | the ceiling constant in `FileSyncService` (V3.18d) |
| 4 | New privacy words for Mood and papers | words list in `build/reports/V3.18j_wording.md` for Ancy |
| 5 | Transfer state is kept in schema v23 (not in memory) | none |
| 6 | Runs while the app is open, on start, and once from the background task | none |

## What Saba does by hand
1. **Check your Supabase plan's Storage limits.** Free allows 1 GB in total and 50 MB a file; Pro allows 100 GB. Cove's files are at most 11 MB each, and the stored copies are removed once received, so Free should be enough. Say which plan you are on.
2. **Read `supabase/migrations/20261210000000_v3_file_sync.sql`, then run it yourself in the SQL editor.** Claude never applies it. **Until you run it, every upload fails:** the app keeps the files on the phone and shows "Couldn't send" with Try again (V3.18i). Nothing is lost, and the files send once the bucket exists.
3. **Optional:** run `supabase/tests/file_sync_policies_test.sql` on a **scratch** project, after the migration. It ends with "all checks passed" and rolls everything back.
4. **Redeploy `notify-partner` after V3.18c** so the three new kinds stay silent.
