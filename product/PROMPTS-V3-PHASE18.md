# Cove v3 — Phase 18 (3.1, File sync): prompts for Claude Code

*10 Dec 2026.* Seventh phase of Cove 3.1, after Home (12), the shared basics (13), sheets, pop-ups and pickers (14), who pays and the view switch (15), Money (16) and Time (17). This phase has almost no design: it moves papers' files and Mood's photos and voice notes between the two phones. Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project), decisions 5, 6, 8 and 14. Where Ancy's frames or the change log say a word, use it; where they do not, the screen is NO-FRAME.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never switch branches (stay on `feature/v3-1`). Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, pop-up, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.18_unframed.md` and copies them into `review/unframed-screens/phase18/`. A NO-FRAME screen missing from a report is a bug.

**Open the frames and the prototype where there are any.** This phase has almost none. Where a prompt names a frame, read it with the Figma MCP (file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`) before you plan; if the MCP does not answer, say so in the report.

**Audit before you build.** Paper files, Mood attachments, sealing, the event log and the Delete everything and Leave flows already exist. Every prompt begins with Step 0: read what is there, write what you will change in a few lines, and build only what is missing. Do not rebuild what works; do not delete a screen or test unless the prompt says so.

**What this phase is not.** It does not change what a paper's details, a mood entry or a good thing already send (those events keep their shape). It does not sync anything marked "Just you" or "Just me". It does not add Supabase Storage for anything else (Home photo, Google backup and the rest stay as they are). It does not apply a migration: the SQL is written, checked in and left for Saba to run.

**This phase runs straight on from Phase 17.** Saba skipped the Phase 15, 16 and 17 reviews; the runner does not pause between V3.17k and V3.18a. Start from the Phase 17 release commit (`release: v3.1-alpha.8`).

## Version
Phase 17 ended at `3.1.0-alpha.8+22`. Phase 18 ends as `3.1.0-alpha.9+23` (display `v3.1-alpha.9`). **Schema goes from v22 to v23**: one new local-only table (`LocalFileTransfers`, V3.18b) and nothing else; no existing column changes. The Supabase side is one new SQL file (`supabase/migrations/20261210000000_v3_file_sync.sql`, V3.18a) that is **NOT APPLIED** and never applied by you.

## Decisions for this phase
Decided by Saba and Ancy (plan decisions 5, 6, 8, 14; 10 Dec):
- **A paper's files sync** between the two phones when the paper is shared with both. A paper kept to "Just you" never leaves its owner's phone, with all its versions and files.
- **Mood photos and voice notes sync** when the entry is shared. An entry kept "Just me" never uploads anything. Entries that are private today stay private.
- **Everything is sealed before it leaves the phone.** The files are already sealed on disk (`CVF1` + nonce + AES-256-GCM, key from the home key with label `cove-paper-files/v1`, `lib/v3/documents/paper_crypto.dart`); the sealed bytes are what is uploaded, unchanged. The server holds an opaque object named by home id and a random file id: no file name, kind, owner, paper or date. The partner phone downloads the sealed bytes and keeps them sealed.
- **Limits stay:** papers 10 MB a file (`PaperFileLimits.maxBytes`), Mood voice notes 60 seconds, Mood photos as today. A file over 10 MB never uploads and stays on its phone.
- Removing a paper's sharing ("Just you"), a mood entry's ("Just me"), deleting a paper, a version or an entry, **Leave** and **Delete everything** remove the stored copy. Delete everything's "the other phone confirms" step is Phase 20; this phase only gives it the function it will call.
- Web has no files (`cove_private` is null there): nothing here runs on web.

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes (tracker p18a):**
1. **The stored copy is deleted once the partner's phone confirms it has the file** (a new `file_received` event). The relay is a hand-over, not a second place the files live: this keeps the stored size near zero (Supabase Free is 1 GB of storage and a 50 MB file limit; a paper's file is at most 10 MB), and means a file you delete or take back is not sitting on a server. The cost: a phone that is reinstalled does not get its files back from Cove (the Google Drive backup already includes them). One constant `kKeepStoredCopyAfterReceipt` (default false) flips it.
2. **Files that already exist upload after the update:** the files of every paper already shared with both, and the photos and voice notes on mood entries that are already shared. The second is a change from "never leaves this phone", which the old Mood words promised; the new words say so (item 4). One constant `kUploadExistingMoodFiles` (default true) turns it off.
3. **A per-home ceiling of 300 MB of files waiting to be received.** Beyond it, uploads wait with the state "Waiting" until the partner's phone has caught up. NO-FRAME words are in V3.18i.
4. **New words for the privacy lines** (all NO-FRAME, listed in `build/reports/V3.18j_wording.md` for Ancy): the Mood lines "It stays on this phone." become "Only the two of you can see it." and "Up to 60 seconds. Only the two of you can hear it." on a shared day, and stay "It stays on this phone." on a "Just me" day; a paper's file "is on <name>'s phone" when it has not arrived.
5. **Schema v23 for transfer state** (one local-only table) instead of keeping state in memory, so a retry survives the app being closed.
6. **Transfers run while the app is open and on its start, and once from the existing background task** (`workmanager` is already a dependency); no new permission.

## What Phase 18 builds
1. The Supabase side: a private bucket, its rules, and the design note (V3.18a). Written, not applied.
2. Local transfer state: schema v23 (V3.18b).
3. The relay: three new silent event kinds, `file_stored`, `file_removed`, `file_received` (V3.18c).
4. The storage client with retries, size caps and the ceiling (V3.18d).
5. Papers: upload and download (V3.18e, V3.18f).
6. Mood photos and voice notes: upload and download (V3.18g).
7. Taking things back and deleting: "Just you", "Just me", delete, Leave, Delete everything (V3.18h).
8. The three states you can see, and the privacy words (V3.18i).
9. Hardening and the release `3.1.0-alpha.9` (V3.18j, V3.18k).

## What exists today (read before you plan; checked 10 Dec)
- **Files are sealed at rest already.** `lib/v3/documents/paper_crypto.dart`: `PaperCrypto.isSealed`, `seal`, `sealStable` (content-derived nonce), `open`, off-thread variants; layout `CVF1` + 12-byte nonce + ciphertext and tag. `paper_file_store.dart` (246 lines): `PaperFileLimits.maxBytes` 10 MB, photos scaled to 2000 on the long side at JPEG 85, mime sniffed from bytes (jpeg, png, pdf), `PaperFileStatus { here, onOtherPhone, didNotComeBack }` (about line 173: file on disk is `here`; otherwise `didNotComeBack` if this phone owns the paper, else `onOtherPhone`), `deletePaperFiles` (line 207). Mood: `lib/v3/more/mood/mood_files.dart` (`MoodFileVault`, seals with the same key, `write` and `read`, scratch dir, `migrate`).
- **Where files live:** `lib/v3/more/more_files.dart`: private root `<app documents>/cove_private` (null on web), `LocalPaperFiles.localPath` and `LocalMoodAttachments.localPath` are relative (`papers/<id>.enc`), `safeMoreRelativePath`, `referencedMoreFilePaths`.
- **Tables** (`lib/sync/db/app_database.dart`, v22): `LocalPaperFiles(id, versionId, position, localPath, bytes, mime)` (never synced), `LocalPaperVersions(id, paperId, isCurrent, addedAt, endsOn)` (local only), `LocalPapers(… visibility 'both'|'justOwner' …)`, `LocalMoodAttachments(id, entryId, kind 'photo'|'voice', localPath)`, `LocalOutboxEvents`, `LocalAppliedEvents`, `LocalDeletedTombstones`.
- **Events** (`lib/v3/more/more_data.dart`, `more_writer.dart`, `more_projection.dart`): `mood_entry_saved`, `mood_entry_withdrawn`, `paper_saved`, `paper_withdrawn`. Paper events carry details only ("never file, path or version"); mood events travel only while shared and say "Attachments are never part of it"; `*_withdrawn` carries the id only; tombstone ids `mood_entry:<id>` and `paper:<id>`; unknown kinds are ignored by older phones (`LocalStateStoreImpl` `default: break;`, replay through `reconcileUnprojectedV21MoreEvents`).
- **Silent kinds:** `features/notifications/notification_pipeline.dart` (about lines 534 to 537) and `supabase/functions/notify-partner/index.ts` (`SILENT_SYNC_EVENTS`, line 44; a new kind needs the function redeployed, which Saba does).
- **Supabase:** `supabase/schema.sql` (`homes`, `home_members`, `home_events` with RLS for members, `event_deliveries`, `user_devices`); migrations up to `20261206000000_v3_invite_links.sql`. **No Supabase Storage is used anywhere in the app yet** (grep found none). `pubspec.yaml` has `supabase_flutter`, `workmanager`, `file_picker`, `record`.
- **Flows to hook:** `PapersRepository` (`lib/v3/documents/papers_repository.dart`: `addPaper` line 211, `setVisibility` 285, `deletePaper` 294, `addNewVersion` 304, `_addVersion` 317, `deleteVersion` 358); the Mood save and withdraw paths; `wipeThisPhoneData` (`lib/features/profile/delete_data_dialog.dart` line 214); `_confirmLeaveHome` (`lib/features/profile/profile_screen.dart` line 1188); the V3 "Delete everything?" pop-up (`lib/v3/more/profile/v3_profile_sheets.dart` line 361).
- **Words that say "never leaves this phone" today** (find every one before changing any): `lib/v3/more/mood/v3_mood_sheets.dart` lines 64 and 156, `v3_mood_page.dart` line 49 (a comment), `lib/v3/documents/papers_repository.dart` line 15, `lib/v3/more/more_writer.dart` line 92, `more_data.dart` line 70, plus any privacy page, onboarding line or settings row (grep `lib/v3` for "this phone", "never leave", "stays on").

---

## V3.18a — The storage bucket, its rules and the design note

````
Do prompt V3.18a from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none. No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project, and do not call any Supabase endpoint from here.

Step 0. Look first: `supabase/schema.sql` (how `home_members` and RLS are written, which column ties a signed-in user to a home), the last four migrations (their header style: "NOT APPLIED", what they see, what they never see), `supabase/README.md`, how `lib/sync/` builds its `SupabaseClient`. Say in 10 to 14 lines your plan, before writing anything.

Why: papers and Mood files must reach the other phone, through the same blind relay as everything else: the server may hold sealed bytes, never a name, a kind or a meaning.

1. **A new migration file** `supabase/migrations/20261210000000_v3_file_sync.sql`, header in the style of the others ("Cove V3.18: file sync. NOT APPLIED."; what the relay can see: the size, the time, the home id, a random file id, who uploaded it; what it never sees: the content, the name, the kind, the paper or entry, the date). It creates one **private** bucket `cove-files` (public false, `file_size_limit` 11 MB, which is 10 MB plus the seal; allowed mime `application/octet-stream` only) with `INSERT ... ON CONFLICT DO NOTHING`, and Row Level Security policies on `storage.objects` for that bucket only:
   - object names are `<home_id>/<file_id>` (file id a lowercase UUID); a policy refuses any name that does not match that shape;
   - **select, insert and delete** only for a signed-in member of the home named by the first path segment (use the same membership test the tables use); **no update** (a file is written once; a replaced file gets a new id);
   - nothing for anon.
   Idempotent (`IF NOT EXISTS`, `DROP POLICY IF EXISTS` before `CREATE POLICY`), no data touched, a rollback block in comments at the foot.
2. **A SQL test file** `supabase/tests/file_sync_policies.sql` (or where the repo keeps its SQL checks; follow what is there) that Saba can run in the SQL editor on a scratch project: a member can insert, read and delete in their home; a member of another home cannot; a bad name is refused; anon is refused. Not run by you.
3. **The design note** `product/FILE_SYNC.md` (2 pages): the flow in words (seal, upload, `file_stored` event, download, `file_received` event, delete the stored copy), the event shapes (V3.18c), the transfer states (V3.18b), what the server can and cannot see, the limits, what happens offline, the PROPOSED choices above and the constants that flip them, and what Saba does by hand: **(1)** check his Supabase plan's Storage limits (Free is 1 GB and 50 MB a file, Pro 100 GB; he has not said which he is on), **(2)** read and run `20261210000000_v3_file_sync.sql` in the SQL editor himself, **(3)** run the policy test file on a scratch project if he wants, **(4)** redeploy `notify-partner` after V3.18c. Say plainly that without (2) uploads fail, the app keeps files on the phone and shows "Couldn't send" with Try again (V3.18i).
4. Tests: a Dart test that reads the migration file and asserts: the bucket is private, the size limit, the allowed mime, no policy for `anon`, no update policy, a delete policy exists, every policy mentions `cove-files`, the file contains no `DROP TABLE`, `DELETE FROM` or `TRUNCATE`.
tool/check.sh exit 0. Commit: feat(v3): file sync storage bucket and rules (not applied).
````

## V3.18b — Local transfer state: schema v23

````
Do prompt V3.18b from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none. No Figma. Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: how the last local migration (v21 to v22) was written and tested (`lib/sync/db/`, `currentSchemaVersion`, the migration tests, any schema snapshot or dump files), `LocalPaperFiles`, `LocalMoodAttachments`. Say in 8 to 12 lines your plan.

Why: an upload must survive the app being closed, and the sender must remember which stored copies are its own so it can delete them.

1. **One new table `LocalFileTransfers`** (local only, never in an event): `fileId` (text, primary key; the same id as the `LocalPaperFiles` or `LocalMoodAttachments` row), `owner` ('paper' or 'mood'), `parentId` (paper id or mood entry id), `direction` ('up' or 'down'), `state` ('waiting', 'working', 'failed', 'done', 'refused'), `bytes`, `tries`, `lastTryAt`, `nextTryAt`, `storedAt` (when the stored copy was made, for 'up'), `receivedAt` (when the partner confirmed, for 'up'), `reason` (short code, no text from the user). Index on (`state`, `nextTryAt`) and on `parentId`.
2. **Schema v23**: bump `currentSchemaVersion`, an `onUpgrade` step that creates the table and nothing else, and the matching upgrade test from a v22 database with real-looking data: nothing lost, row counts equal, the new table empty. Update every place that lists tables or the version (the export and import tooling, the Google backup's table list if it has one: the table is NOT backed up and NOT exported; say so in a comment and in the test, and make sure restoring a backup on a new phone starts transfers from the files on disk).
3. **A small repository** `lib/v3/more/files/file_transfers.dart` (pure Dart over Drift): `enqueueUp`, `enqueueDown`, `markWorking`, `markDone`, `markFailed` (with backoff: 30 s, 2 min, 10 min, 1 h, then 6 h and stays there), `markRefused` (over the size limit; never retried), `due(now)`, `forParent(parentId)`, `outstandingBytes(homeId)` (the sum for 'up' rows with no `receivedAt`), `removeForParent`, `clearAll`. Idempotent: enqueueing the same file twice is one row.
4. Nothing reads this table yet except tests.
5. Tests: the upgrade test above; every repository method; backoff steps and the cap; idempotent enqueue; refused is never due; `outstandingBytes` ignores received rows.
tool/check.sh exit 0. Commit: feat(v3): local file transfer state (schema v23).
````

## V3.18c — The relay: three silent event kinds

````
Do prompt V3.18c from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none. No Figma. Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project. Do not deploy the function.

Step 0. Look first: `lib/v3/more/more_data.dart`, `more_writer.dart`, `more_projection.dart` (how `paper_saved` and `mood_entry_saved` are written, applied, ordered and replayed), `LocalStateStoreImpl` (how an unknown kind is skipped), `reconcileUnprojectedV21MoreEvents`, `lib/features/notifications/notification_pipeline.dart` (the silent list), `supabase/functions/notify-partner/index.ts` and its tests. Say in 12 to 16 lines your plan: the event shapes, the order problem (a file event can arrive before the paper or entry it belongs to), and how an older phone behaves.

Why: the partner phone learns that a file exists, where it is, and what it belongs to, through the same encrypted events as the rest. The stored copy is only bytes.

1. **Three new kinds** in `MoreEventTypes`:
   - `file_stored` — `{ file_id, owner: 'paper'|'mood', parent_id (paper id or mood entry id), position, bytes, mime, remote_name (`<home_id>/<file_id>`), added_at }` plus, for a paper, `{ version_id, version_added_at, version_ends_on, is_current }`, and for a mood file `{ kind: 'photo'|'voice' }`. Never a file name, never a path on the phone.
   - `file_removed` — `{ file_id }` (and for a paper version emptied: `{ file_id, version_id }`).
   - `file_received` — `{ file_id }`, written by the phone that downloaded and stored the file.
2. **Encoders** next to the others in `MorePayloadCodec`, and `MoreWriter` methods `fileStored`, `fileRemoved`, `fileReceived`: each one is one outbox event; a file event is only written for a paper whose visibility is 'both' and a mood entry that is shared (check the parent at write time; if the parent is private, write nothing and say so in the return value).
3. **Projection:** applying `file_stored` on the other phone does not download anything by itself: it creates the `LocalFileTransfers` row (direction 'down', state 'waiting', with `parentId`, `bytes`) and stores the event's file facts in the row's companion data so V3.18f can place the file (put them in a small JSON column of that row or a second local-only table, your choice; if you add a column to the table from V3.18b, do it here in v23 and update that test; do not bump to v24). `file_removed` removes the transfer row, the local file and the `LocalPaperFiles` or `LocalMoodAttachments` row, and tidies an empty version. `file_received` marks the sender's 'up' row `receivedAt` (V3.18h acts on it). Each respects `LocalDeletedTombstones` the way the paper and mood events do: a late `file_stored` for a withdrawn paper or entry is ignored.
4. **Order:** a `file_stored` for a parent this phone does not have yet is kept (row 'waiting' with the parent unknown) and picked up when the parent arrives; a `file_removed` that arrives first leaves a tombstone-like marker so the later `file_stored` is ignored. Write the rule in 6 lines in a comment.
5. **Older phones:** an older build ignores all three kinds (prove it with the existing unknown-kind test path); nothing about an old phone's data changes.
6. **Silent:** add the three kinds to the silent lists in `notification_pipeline.dart` and `notify-partner/index.ts` (and its tests). The function is NOT deployed by you; V3.18k's rollout tells Saba to redeploy.
7. Tests: round trip of every payload; a file event for a private paper writes nothing; order cases (file before parent, removed before stored, parent withdrawn); replay after a restart gives the same state; an unknown field is ignored; the silent lists contain the kinds; no payload contains a path or a name.
tool/check.sh exit 0. Commit: feat(v3): file sync events (stored, removed, received).
````

## V3.18d — The storage client: upload, download, remove, retry

````
Do prompt V3.18d from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none. No Figma. Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project. Never call the live Supabase project from a test.

Step 0. Look first: how `SupabaseClient` is built and reached in `lib/sync/` (`SyncEngineImpl.supabaseClient`), how sign-in state and offline are known, the connectivity helpers the app already has, and the `workmanager` entry point (where the background task lives). Say in 10 to 14 lines your plan.

Why: one small, well-tested place does every byte of network for files, and nothing else in the app touches Storage.

1. **`FileSyncStorage`** (an interface in `lib/v3/more/files/file_sync_storage.dart`): `upload(remoteName, sealedBytes)`, `download(remoteName)`, `remove(remoteNames)`, `exists(remoteName)`. A real implementation over `supabase_flutter`'s storage API for the bucket `cove-files` (no upsert; a second upload of the same name is treated as done), and an in-memory fake for tests that can fail, time out, run out of space and be slow on request. The real one never logs a name, a size or a byte; errors are mapped to a small enum (`offline`, `notSignedIn`, `tooBig`, `noBucketOrRules`, `serverBusy`, `other`) and nothing else leaves it.
2. **`FileSyncService`** (the engine; `lib/v3/more/files/file_sync_service.dart`): `run()` takes the due rows of `LocalFileTransfers`, does one at a time (two at most in parallel), uploads or downloads, updates the row and writes the right event on success (the event writer from V3.18c; for a download, after the sealed bytes are written to `cove_private` and checked with `PaperCrypto.isSealed`, `file_received`). It never opens a sealed file (it moves bytes; nothing is decrypted here). It stops when the phone is offline or not signed in and does not count that as a try. The per-home **300 MB ceiling** (PROPOSED 3) is checked before an upload: over it, the row stays 'waiting' and is picked up when the partner's `file_received` brings the total down.
3. **When it runs:** on app start, when a file is queued, when connectivity returns, when `file_received` arrives, and **once from the existing background task** (PROPOSED 6). Never more than one `run()` at a time.
4. **Size and kind checks:** a sealed file over 11 MB (10 MB plus the seal) is marked 'refused' and never uploaded (it stays on this phone and keeps working there); a download is checked against the `bytes` in the event and `PaperCrypto.isSealed`; a mismatch is a failure with reason `badFile` and the bad bytes are not kept.
5. **Delete of a stored copy** (`remove`) is best effort, retried with the same backoff, and never blocks anything the person is doing.
6. Tests with the fake: upload then download round trip; offline does not burn a try; backoff on failure; refused over 11 MB; ceiling blocks and then releases; a bad download is dropped; two `run()` calls at once do one run; nothing in any log or error text carries a file id, name or byte count (assert on captured logs).
tool/check.sh exit 0. Commit: feat(v3): file sync storage client and engine.
````

## V3.18e — Papers: files go up

````
Do prompt V3.18e from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none for new screens (the paper pages exist: look at the Documents frames in the Frame map only to confirm nothing visible changes). Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: `lib/v3/documents/papers_repository.dart` (`addPaper`, `_addVersion`, `addNewVersion`, `setVisibility`, `editPaper`, `deleteVersion`), `paper_file_store.dart`, `PaperUpload`, the Documents pages that call them. Say in 12 to 14 lines where each hook goes.

Why (plan decision 5): a shared paper's files reach the other phone.

1. **A shared paper's new file is queued as soon as it is stored.** In `_addVersion` (new paper or new version) and wherever a file is added to an existing version: for a paper with visibility 'both', enqueue an 'up' transfer for each new `LocalPaperFiles` row (the file is already sealed on disk). The PapersRepository does not wait for the network and never fails because of it.
2. **When a paper becomes shared** (`setVisibility` from 'justOwner' to 'both', and a paper added as 'both'): its details event goes first (as today), then its files are queued, all versions, current first. **When a paper is "Just you", nothing is queued, and nothing already queued for it stays queued** (V3.18h removes the stored copies).
3. **After a successful upload,** the engine writes `file_stored` with the version facts (V3.18c) so the other phone can place the file. A paper edit that only changes details does not touch files.
4. **Files that already exist** (PROPOSED 2): on the first run after the update, every file of every paper already shared with both (`LocalPapers.visibility = 'both'` and not deleted) is queued once. Mark that it ran (a local flag in the existing settings store; not a new table). A file over the limit is 'refused'. A file missing on disk (`PaperFileStatus.didNotComeBack`) is skipped, not an error.
5. **Only the owner's phone uploads a paper's files** (`ownerMemberId` is the viewer): the partner's phone never uploads a copy it downloaded, so a file does not bounce back.
6. A replaced file, a reordered file or a new version never reuses a file id: a new id is a new stored object.
7. Tests (with the fake storage and two viewer ids): add a shared paper with two files, both queued and uploaded and two `file_stored` events written; add the same paper "Just you", nothing queued; make it shared later, files go; make it "Just you" again, nothing new goes (removal is V3.18h); new version on a shared paper queues only the new files; the existing-files pass runs once and is not repeated; the partner never uploads; a 10 MB file goes, a 10 MB plus one file is refused.
tool/check.sh exit 0. Commit: feat(v3): a shared paper's files go to the other phone.
````

## V3.18f — Papers: files come down

````
Do prompt V3.18f from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none for new screens. Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: the projection of `file_stored` from V3.18c, `paper_file_store.dart` (`PaperFileStatus`, how a file is written and read), `LocalPaperVersions`, `LocalPaperFiles`, the paper view (`lib/v3/documents/v3_paper_view.dart`) and how it shows "on the other phone". Say in 10 to 14 lines your plan.

Why: the partner opens the paper and the file is there, like any other file, with no sign that it travelled.

1. **Download:** for each 'down' row for a paper, the engine downloads the sealed bytes, checks them (V3.18d), writes them under `cove_private/papers/<file id>.enc` with the same safe-path helper the app uses, then creates the `LocalPaperVersions` row if the phone does not have that version yet (id, paper id, added-at, ends-on from the event) and the `LocalPaperFiles` row (id, version id, position, relative path, bytes, mime), in one transaction; the row is marked done; `file_received` is written.
2. **Which version is current:** the partner's phone sets `isCurrent` for the version with the latest `version_added_at` among the versions it has for that paper (the event's `is_current` is a hint, not an order). Describe the rule in a comment and test it, including a version that arrives out of order and an old version arriving after a new one.
3. **A paper the partner phone does not have yet** keeps its transfer 'waiting' and is picked up when `paper_saved` arrives (V3.18c's rule); a paper that was withdrawn or deleted drops the transfer and any bytes.
4. **Status:** `PaperFileStatus.onOtherPhone` stays for "this paper is the other person's and the file has not come yet" and is shown as today; add a status `comingNow` for a row that is 'working' and `waiting` for 'waiting' (the words are V3.18i). A downloaded file is `here` and opens like every other file.
5. **Sealed all the way:** the bytes on disk after a download are byte-identical to the bytes the sender uploaded; the viewer opens them with the same key as always. A file that cannot be opened with the home key (wrong key, tampered) is deleted and the transfer marked 'failed' with reason `badFile`; the paper keeps working.
6. **Space:** if the phone has no room to write, mark 'failed' with reason `noRoom`; nothing partial is left on disk (write to a temp file in the same folder and rename).
7. Tests (two simulated phones over the fake storage): a paper with two files uploaded on phone A shows both on phone B, byte-identical, with the right version and the right order; the version arrives before the paper; the paper is withdrawn mid-transfer; a tampered object; no room; the same event twice; an older phone's replay of the whole log leaves the same files.
tool/check.sh exit 0. Commit: feat(v3): a shared paper's files arrive on the other phone.
````

## V3.18g — Mood photos and voice notes: up and down

````
Do prompt V3.18g from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none for new screens (check the Mood frames in the Frame map only to confirm nothing visible changes except the words in V3.18i). Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: `lib/v3/more/mood/mood_files.dart` (`MoodFileVault`, `write`, `read`, `keepRecording`, `migrate`), `LocalMoodAttachments`, `more_writer.dart` (the mood save and withdraw paths), `more_projection.dart` (`_applyMoodSaved`), the Mood sheets (photo and voice note). Say in 10 to 14 lines your plan, and say how the entry's share setting ("Just me" or shared) is read today.

Why (plan decision 14): a photo or voice note on a day you share with Ancy reaches her phone; a "Just me" day never uploads anything.

1. **Up:** when an attachment is added to a shared entry, or an entry with attachments becomes shared, queue each attachment as an 'up' transfer (the files are already sealed by `MoodFileVault`). A "Just me" entry queues nothing. Only the phone that made the entry uploads. The sealed size limit of 11 MB applies (a voice note of 60 seconds is far below it; a photo above it is 'refused' and stays local).
2. **After the upload,** write `file_stored` with `owner: 'mood'`, `parent_id` the entry id, `kind` and `position` (the attachment's order).
3. **Down:** the partner phone downloads, writes under `cove_private/mood/<file id>.enc` (use the existing relative-path rule of `LocalMoodAttachments.localPath`), inserts the `LocalMoodAttachments` row (id, entry id, kind, path), writes `file_received`. A file whose entry is not here yet waits for it; an entry that is withdrawn drops it.
4. **Existing attachments** (PROPOSED 2): on the first run after the update, the attachments on entries that are already shared are queued once (`kUploadExistingMoodFiles`, default true). Entries that are "Just me" are never queued by this pass. Say in the report how many entries and files that would be on a realistic database.
5. **Playback and the scratch folder:** a voice note that came from the other phone plays through the same `playbackCopy` path as a local one (decrypt to scratch, play, clear scratch); a received file is never left decrypted on disk.
6. **Your own view of her files:** Ancy's photo on a shared day shows on Saba's phone exactly where Saba's own would, with no marker of where it came from; it is read only (only the author can delete or replace their own attachment).
7. Tests (two simulated phones over the fake storage): a shared entry with a photo and a voice note arrives on the other phone and plays; a "Just me" entry uploads nothing; sharing later uploads then; the existing-files pass runs once and skips "Just me"; withdrawing an entry mid-transfer drops it; only the author can remove an attachment; nothing decrypted remains in scratch after playback.
tool/check.sh exit 0. Commit: feat(v3): Mood photos and voice notes on shared days reach the other phone.
````

## V3.18h — Taking things back and deleting

````
Do prompt V3.18h from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none for new screens (the pop-ups for Leave and Delete everything exist; their words change only where V3.18i says). Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: `PapersRepository.setVisibility`, `deletePaper`, `deleteVersion`, the paper and mood withdraw paths (`paper_withdrawn`, `mood_entry_withdrawn`), `wipeThisPhoneData` (`lib/features/profile/delete_data_dialog.dart` line 214), `_confirmLeaveHome` (`lib/features/profile/profile_screen.dart` line 1188), the V3 "Delete everything?" pop-up (`lib/v3/more/profile/v3_profile_sheets.dart` line 361), what the partner phone does today with a withdrawn paper's local rows. Say in 14 to 18 lines every place a file can stop being shared and what each must do.

Why (plan decisions 5, 6, 14): a file that is taken back, deleted or left behind must not stay on a server, and the other phone must not keep what she was no longer shown.

1. **"Just you" on a paper:** the owner's phone writes `file_removed` for every file it has stored and not yet had received, deletes those stored copies, clears the transfers; the partner's phone (which already gets `paper_withdrawn`) also deletes the paper's local file rows, version rows and bytes. A paper the partner already holds is gone from her phone, files included, as the details are today.
2. **"Just me" on a mood entry** (or an entry withdrawn): the same for its attachments: stored copies removed, the partner's copies removed with the entry.
3. **Delete a paper, a version, a file, a mood entry or an attachment:** the stored copy goes with it (`file_removed`, then `remove`), the local file goes as today.
4. **A file received:** when `file_received` arrives for one of this phone's 'up' rows, delete the stored copy (PROPOSED 1; skipped when `kKeepStoredCopyAfterReceipt` is true) and keep the row as 'done' with `receivedAt`; it is the record that the partner has it.
5. **Leave** (the member leaves the home): this phone deletes every stored copy it uploaded that is not yet received, clears its transfers, and writes nothing more. Files already on the other phone stay there (they were hers to keep; say it in the report).
6. **Delete everything / wipe this phone:** the same stored-copy removal runs before the local wipe, as a function `FileSyncService.deleteAllStoredForHome(homeId)` that returns how many it removed and whether any could not be reached (offline). If any could not be reached, the wipe still happens (no data is kept after Delete everything, so no note of what is left is kept either); the function says so in its result and the V3.18i words tell the person plainly. Phase 20 adds the other phone's confirmation and calls this same function.
7. **A stored copy nobody wants:** a startup pass removes stored copies for transfers whose parent no longer exists or is private (only this phone's own 'up' rows; never another member's objects).
8. Tests: each case above with the fake storage and two simulated phones, including: "Just you" after the partner already has the file; delete a version; Leave offline (queued removal runs when back online, if the phone is still signed in; otherwise reported); Delete everything with one unreachable removal; the startup pass never touches an object this phone did not upload; no call removes a name outside `<this home id>/`.
tool/check.sh exit 0. Commit: feat(v3): taking back and deleting files removes the stored copy.
````

## V3.18i — What you see: waiting, sending, couldn't send; the privacy words

````
Do prompt V3.18i from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none. Every screen and word in this prompt is NO-FRAME (rule: flag each one). Do not push, merge, tag, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

Step 0. Look first: the paper view and its file row (`v3_paper_view.dart`, `PaperFileStatus` and where "on the other phone" is shown today), the Mood photo and voice note rows and sheets (`v3_mood_sheets.dart` lines 64 and 156), the existing toast, inline-line and "Try again" patterns, `lib/v3/widgets/` for the nearest existing components, and every string found by the grep in "What exists today". List in 14 to 18 lines each place that changes, the state it shows, and the words you will use.

Why: the person should know, quietly, whether a file has reached the other phone, and the old promise ("never leaves this phone") must not stay on screen where it is no longer true.

1. **Three states, shown as one small line on the file** (not a banner, not a toast; use the nearest existing small grey line pattern): **Sending** (an 'up' row working or waiting), **Coming** (a 'down' row working or waiting), **Couldn't send** with a **Try again** link (an 'up' row 'failed'; the link runs the engine now and clears the backoff). A refused (too big) file says **Stays on this phone** with no action. All words PROPOSED, NO-FRAME; use these and no others: "Sending", "On its way", "Couldn't send. Try again", "Stays on this phone", "On <name>'s phone" (a file that has not come yet on a paper the other person added, as the app words it today).
2. **No state when all is well:** a file that is here (and, for yours, received) shows nothing extra. A person who never goes offline never sees any of these.
3. **No red, no alarm, no count of tries.** "Couldn't send" is grey ink with a link; it never blocks adding, opening or deleting the paper.
4. **The privacy words** (PROPOSED, NO-FRAME): replace each line that says a file "stays on this phone" or "never leaves it" where that is no longer true: a **shared** mood entry's photo and voice note lines say "Only the two of you can see it." / "Up to 60 seconds. Only the two of you can hear it."; a **"Just me"** entry keeps "It stays on this phone." / "Up to 60 seconds. It stays on this phone."; a paper's "Just you" line keeps saying it stays with the owner. The words must change with the entry's share state while the sheet is open (switch the day to "Just me" and the line follows). Find every place (the grep above), change only wrong ones, list each old and new string in `build/reports/V3.18i_words.md`.
5. **Leave and Delete everything words** (PROPOSED, NO-FRAME): if `deleteAllStoredForHome` reported something unreachable, the confirmation that follows says one line: "Some files could not be removed from the server while you were offline." Nothing else changes in those pop-ups.
6. Accessibility at 200 percent on 320 x 568; each state line is read as one sentence with its action; no state is colour-only; the Try again link is at least 44 square.
7. Tests and goldens: each state on a paper file and on a Mood photo and voice note; the words follow the share switch; none of the states show on web; goldens at 393 and 320 for a paper with each state and a shared Mood entry; the NO-FRAME comments are present (grep test).
Compare after (rule 10): there is no frame; list every NO-FRAME screen and word for review.
tool/check.sh exit 0. Commit: feat(v3): file transfer states and the new privacy words.
````

## V3.18j — Phase 18 hardening

````
Do prompt V3.18j from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project. Never call the live Supabase project from any test.

1. **Two phones end to end** (a test harness with two databases, two viewer ids, two file roots and one fake storage that behaves like the SQL rules): a shared paper with two files, a new version, "Just you", shared again, deleted; a shared mood entry with a photo and a voice note, "Just me", shared again, withdrawn; Leave; Delete everything; offline for a while then back; the app closed mid-upload and reopened; the same event delivered twice; events delivered in the wrong order; the partner phone on the old build (it ignores the new kinds and nothing breaks). At the end the fake storage holds nothing that no one wants.
2. **What the server can see:** a test that uploads one realistic paper and one voice note and asserts that the stored object name is exactly `<home id>/<uuid>`, that the stored bytes begin with `CVF1`, that the bytes do not contain the plain text of the file or its name, and that an attempt to open the bytes with a different home key fails.
3. **Privacy and logs:** grep tests that no file id, file name, path, size or byte appears in any log, analytics event, crash report or exception message from anything new; the engine's errors are the small enum only; nothing new is written outside `cove_private` and the transfers table; the table is not in any backup or export.
4. **SQL:** re-read `20261210000000_v3_file_sync.sql` against `supabase/schema.sql` for names and types, run the Dart checks from V3.18a, and say plainly in the report that it was not run against a database.
5. **Data safety:** a copy of a realistic v22 database upgrades to v23 with nothing lost; every paper, version, file and mood attachment is still where it was; the first-run pass queues the right number of files (report the counts for the realistic database: papers shared, files queued, entries shared, attachments queued, attachments skipped as "Just me").
6. **Wording:** `build/reports/V3.18j_wording.md` listing every new or changed string with where it shows (from V3.18i), marked "Ancy confirms wording"; grep tests for the banned words ("overdue", "kept" except the exact allowed string, "fixed costs", "went out", "came in", "The Nest").
7. **Performance and battery:** a run with 20 files of 5 MB takes at most two parallel transfers, does not hold the UI thread (measure frame times while it runs; label them desktop unless a device is safely available; never run flutter drive against Saba's phone), and stops when the app is backgrounded except for the one background task.
8. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 18 hardening.
````

## V3.18k — Phase 18 release: 3.1.0-alpha.9

````
Do prompt V3.18k from product/PROMPTS-V3-PHASE18.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check on a copy of a v22 database with real v2 and v3 data: it upgrades to v23 with nothing lost; open Documents, a shared paper with files, a "Just you" paper, Mood with a shared and a "Just me" entry; with the fake storage, send everything and receive it on a second copy; confirm nothing on screen changed except what V3.18i lists.
3. Release: version `3.1.0-alpha.9+23` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.9` and the About display (`v3.1-alpha.9 (23)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version. **Schema v23** (one local-only table; say so, and that the Supabase side is a SQL file that is not applied). Changelog entry "Cove 3.1.0-alpha.9" (Outcome and Under the Hood): papers shared with both and Mood photos and voice notes on shared days now reach the other phone, sealed on this phone before they leave, handed over through a private store and removed from it once received; "Just you" papers and "Just me" days never leave the phone; taking something back or deleting it removes the stored copy; a quiet line says when a file is sending, coming or could not be sent; the old "never leaves this phone" words are corrected.
4. A new product/ROLLOUT_V3_1_ALPHA9.md for Saba. In this order: **(A) before installing, on Supabase by hand, because the app cannot do it:** (1) open Supabase, Settings, Billing, and check which plan the project is on and its Storage limits (Free is 1 GB total and 50 MB a file; Pro is 100 GB); (2) read `supabase/migrations/20261210000000_v3_file_sync.sql` and run it in the SQL editor (it creates one private bucket and its rules; nothing is deleted; the rollback block is at its foot); (3) optionally run `supabase/tests/file_sync_policies.sql` on a scratch project; (4) redeploy the `notify-partner` function (three new silent kinds), and say the exact command the repo's README uses. **(B)** Back up now on both phones; `adb install -r` (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.8 (22) to v3.1-alpha.9 (23). **(C) What to try**, with both phones signed in and online: add a paper with a photo of a document on one phone and open it on the other; add a new version; make it "Just you" and see it disappear on the other; share it again; save a Mood day with a photo and a voice note on a shared day and open it on the other phone; set the day "Just me" and check it goes; turn one phone to flight mode, add a file, see "Sending", turn it back on and see it arrive; delete a paper and check the other phone loses it. **(D) What it means:** the first start after the update sends the files of every paper already shared and the photos and voice notes of every day already shared (PROPOSED 2: a change from the old Mood words; the switch `kUploadExistingMoodFiles` is false to turn it off), that a stored copy is removed once the other phone confirms (PROPOSED 1), and that a file over 10 MB stays on its phone. **(E) What still looks the old way:** Delete everything's confirmation from the other phone, Documents, Accounts, Mood, To-do and empty states, joining and sign-up. **(F) The Git part:** check with git which of alpha.1 to alpha.8 are merged and tagged (alpha.5 to alpha.8 may all be missing: reviews were skipped or parked), say which Git steps were not done and give them first, in order, each tag on its own release commit from `git log` (never guessed), then `git branch -f main feature/v3-1`, tag alpha.9, and push main and the tags (pushing and tagging are irreversible: say so; Saba does them, you never do).
5. Collect every "Built without a design" section from the Phase 18 reports and every NO-FRAME comment added in Phase 18 into build/reports/V3.18_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.18k/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Copy the screenshots and the list into review/unframed-screens/phase18/ with a phase18-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.18j_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change, and the PROPOSED choices Saba must confirm (1 to 6 at the top of this file).
tool/check.sh exit 0. Commit: release: v3.1-alpha.9.
````

## What comes next
Phase 19: Documents (folder open-and-close motion, entry 75, and taller folder tabs, entry 76), Accounts, Mood, To-do and the empty states (entry 55 and the rest). Phase 20: joining, pairing and sign-up, "Delete everything" with the other phone's confirmation (it calls `FileSyncService.deleteAllStoredForHome`), the privacy switch (decision 8) and the release of 3.1. The Phase 15 to 18 reviews happen together once alpha.9 is on the phones.

## Findings map
| Plan item | Where it is built |
|---|---|
| Decision 5: papers' files sync, "Just you" never leaves | V3.18e, V3.18f, V3.18h |
| Decision 14: Mood photos and voice notes sync on shared days, "Just me" never | V3.18g, V3.18h |
| Decision 6: Delete everything removes the stored copy (the other phone's confirmation is Phase 20) | V3.18h |
| New migration for Storage, applied by Saba only | V3.18a, V3.18k (rollout) |
| Check Supabase storage limits first | V3.18a design note, V3.18k rollout (A1) |
| Pointer in the event, other phone downloads and keeps it sealed | V3.18c, V3.18f, V3.18g |
| Privacy copy updated | V3.18i |
| States: sending, waiting, couldn't send (NO-FRAME) | V3.18i |
| Decision 8 privacy switch | Phase 20 |

## Frame map
There are no new frames in this phase. The screens that show files (the paper view, the Mood photo and voice note sheets) were built in Phases 8 to 11 and 14 and are unchanged except for the words and lines in V3.18i, which are NO-FRAME.
