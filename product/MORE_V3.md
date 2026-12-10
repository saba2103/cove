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
- Statement check card: the first active card whose statement is in and not checked. "Check it" opens the Phase 5 sheet. "Later" puts off that statement only, on this phone, per home and person (shared preferences `v3_more_statement_later_<home>|<user>`); the next statement shows again. Saba, 4 Dec 2026 (V3.8l): "Later" shows a small toast "Hidden for this statement" (Ancy confirms wording) with Undo, which brings the card back. The Mood card reads "Checked in" as soon as today's check-in is saved. Mood ruler drags save once, on release (V3.8l). The Export sheet relocks papers when it closes, so "Include the paper files" never leaves Documents open (V3.8l).
- Unshipped pages: `V3MorePage.shippedDoors` lists the cards whose page has shipped (Accounts and cards now). Others show only outside release builds (`v3MoreShowUnshippedProvider`) and open a plain debug placeholder (`V3MoreComingPage`). Each of V3.8c to V3.8j adds its door to `shippedDoors` and replaces the placeholder.
- Back: pages opened from More are pushed routes, so back returns to More. A Lists deep link (notification or home-screen widget, `v2OverrideChild`) now steps back to More, then Home.

## To-do lists (V3.8c, frames 486:33064, 486:33108, 486:36075)
- `lib/v3/more/v3_todo_page.dart` replaces the v2 Lists screen when the v3 flag is on. It is pushed over More (from the More card, `openV3Lists`, and `AppShell`'s `todo` destination used by list notifications and the home-screen widget), so back returns to More. A deep link picks its list through `selectedListIdProvider`; the page clears it once read.
- Order: lists and items sort by `sortOrder`, then `createdAt`. New lists and items go last (`max + 1`). Dragging open items writes `sort_order` only for the items whose place changed (silent `list_item_updated`); dragging list chips sends `lists_reordered`. Done items sort by when they were ticked, newest first. The page shows the dragged order at once and drops it when the records agree.
- Count line: open to-dos in every shown list, then "added by you", "added by <partner>" or "added by both of you" from `createdBy`; no "added by" without a partner; "All done" when none is open.
- Progress: a list with at least one done item shows "N of M done" and one segment a to-do (green done, line grey open); over 40 to-dos it is one split bar.
- Owner: from `owner` only (no fallback to who added it). `both` / `either` from v2 show both photos; the item sheet then selects no chip and keeps the value unless one is picked.
- Archive: v2's `list_archived` deletes the list and its items on arrival, so v3 sends `list_updated { id, is_archived }` instead (silent). A v20 phone ignores it.
- Archived (V3.9f, PROPOSED d26): "Archived" at the foot of the list menu opens `V3TodoArchivedPage`, the archived lists in the order they were made, each with its to-do count ("4 to-dos") and Restore. Restore sends `list_updated { is_archived: false }` with the toast "<name> restored" and Undo (archives again). "No archived lists." when there are none. The start-up clean-up (`purgeOrphanedAndArchivedListItems`) no longer deletes archived lists: before V3.9f an archived list and its to-dos were gone after the next start.
- Segment bar: at most 340 wide, left aligned (486:33108: 4 × 82 + 3 × 4).
- Move: `list_item_updated` may carry `list_id`; it applies only when that list exists and is not tombstoned.
- Delete a list: hidden at once, committed after the Undo window (`PendingDeleteService.defaultToastDuration`, 5 s) through `ListController.deleteList`. Delete an item: `PendingDeleteService` as in v2.
- The + in the header opens the Add a to-do sheet on the selected list (V3.8d).

## Add a to-do and Fill the gaps (V3.8d, frames 486:33171, 486:33197)
- `lib/v3/more/v3_add_todo_sheet.dart` (`V3AddTodoSheet`) is the one way to add a to-do in v3 outside the page's inline row. It opens from the Add picker's To-do tile (inside `V3AddFlow`, so back with nothing typed returns to the picker), the To-do page's + (on the selected list) and Home's To-do widget ("Add to the list"). The legacy v2 `AddFlow` host (`V3LegacyAddFlowSheet`) is gone from v3; v2 with the flag off is untouched.
- Which list: the chip tapped in the sheet, else the list it was opened on (page +), else the list chosen last on this phone (`v3TodoLastListProvider`, SharedPreferences `v3_todo_last_list`, per phone, never synced), else the first list. Tapping a chip or adding stores it. A remembered list that is gone falls back to the first.
- No lists yet: a "General" chip shows chosen and the first Add makes a list named General, then adds to it (the frame's first chip; flagged).
- "+ New list" turns into a name field in the chip row; enter makes the list (last in order) and selects it; an empty name puts the chip back; a name that matches a list selects that list.
- "Add" with nothing typed says "Type what needs doing" (prototype). Closing with text typed (drag, handle, scrim, back) asks "Discard this?"; Keep it leaves the text as it was.
- Fill the gaps: `v3CalendarGapTodosProvider` hands every to-do in a shown list to the Day page's maths, which offers open ones with an estimate in the first gap that fits (today, else tomorrow). The + writes a plan for the person who tapped, with Undo (as for bills and routines). The plan and the to-do are not linked: ticking the to-do later marks it done and it leaves Fill the gaps; the plan stays.
- Home's To-do widget now reads the page's lists (`v3TodoListsProvider`, ordered by `sortOrder`, lists being deleted left out) and owners from `owner` only, like the page; its open count covers every shown list.
- "End of day" on the Time page stayed hidden until V3.8e (now on, below).

## Mood, the check-in (V3.8e, frames 486:33228, 486:36124)
- `lib/v3/more/mood/`: `mood_data.dart` (pure maths), `mood_providers.dart` (people, entries, good things, attachments, the writer, the files folder, the media seam), `mood_reminder.dart`, `v3_mood_page.dart` (`V3MoodPage`), `v3_mood_widgets.dart` (faces + ruler, week dots), `v3_mood_sheets.dart` (photo choice, voice recorder).
- **Faces and slider are one control.** `fine` 0..100 maps to a face by fifths (0-19 Low, 20-39 Meh, 40-59 Okay, 60-79 Good, 80-100 Great); a face tap sets the middle of its fifth (Good is 70). One screen-reader node: a slider whose value reads "Good, 70 out of 100", with increase/decrease by 5 and the five faces as named custom actions.
- **Level 0 means "no face yet".** Writing the line or a good thing before choosing a face saves an entry with `level` 0 (`kMoodNoLevel`). Such an entry is always private (`MoodDraft.toEntry` forces `isShared` false), the share words are not a button, it draws no dot and it is left out of "Mostly". V3.8f's insights must skip level 0 too.
- **Saves as you go.** Faces, chips and sharing write at once; typed words write after a 600 ms pause in typing, and on leaving the page. "Saves as you go" shows until the first save, then the tick, "Saved" and "· only you" or "· shared with Ancy".
- **Sharing.** A new entry is private. Tapping the words after Saved switches the whole entry (face, feelings, line, good things) and shows "Shared with Ancy" / "Only you" with Undo. Sharing goes through `MoreWriter` (outbox `mood_entry_saved`); making private sends `mood_entry_withdrawn` (id only). No partner: no toggle.
- **Partner line** only when the partner's entry for today is on this phone and shared: "Ancy felt calm and grateful today." (feelings in chip order, lower case). Shared with no feelings names the face ("Ancy felt good today.").
- **This week**: the seven days ending today (today's letter in burnt). Your row has your entries with a face; the partner's row only their shared entries, an empty ring otherwise. Each dot's screen-reader label carries the day and the level word, or "not shared" / "no check-in". "Mostly <level>" is the most frequent level across both rows; a tie goes to the lower level (the prototype's rule); hidden with no dots. Tapping one of your past dots opens that day read-only.
- **Foot line**: "Only you two see this." while today's entry is shared, "Only you see this." otherwise (and always in a home with no partner).
- **Photo and voice note** stay on this phone: files under `<app documents>/cove_private/mood/<entryId>/`, rows in `LocalMoodAttachments` written straight to the database (never an event, shared entry or not). One photo and one voice note per entry; a new one replaces the old. Photo: `image_picker`, camera or the phone's photos, shrunk to 2,000 px on the long side, JPEG quality 85; the picker's cache copy is deleted. Voice: `record` (AAC), up to 60 seconds then it stops itself; played with `audioplayers`. Removing either has Undo; the file itself is deleted when the page closes unless Undo put it back. Since V3.9e they are sealed at rest with the paper file key and format (`MoodFileVault`, see "Files on the phone" below).
- **Permissions** are asked by the plugins only when Take a photo or Record is tapped. `RECORD_AUDIO` and `CAMERA` are declared in the Android manifest.
- **Day one** (486:36124) shows while you have no entry at all: "Check in tonight" opens the check-in; "Set a reminder" turns on the check-in reminder at 9:30 PM with Undo.
- **The check-in reminder** is per person and per phone (SharedPreferences `v3_mood_reminder_minutes`), never synced. It goes through the local reminder pipeline (`NotificationService.scheduleMoodReminder`, tag `mood_reminder`, Habits notification group) as "End of day" / "How was today?" with no mood content and an empty tap payload. It is rescheduled on app resume and after the day's first save: today at the time if it has not passed and you have not checked in, else tomorrow.
- **End of day** on the Habits page (Time) is on (`kHabitsShowEndOfDay`): a row at the foot of Today, on your own view only, that opens Mood.
- **Privacy**: nothing about mood is logged (the page swallows write errors without a line), no analytics or crash-report SDK is in the app, notifications carry fixed words only, and a private entry writes no outbox row or applied event (tests in `test/v3/v3_mood_test.dart`).
- **Mood colours** are tokens `V3Colors.moodLow` .. `moodGreat` (`design/tokens.v3.json` group `mood`, from the handoff's `mood.*`). Marks only, never text. The chosen face is filled `status.good` green, as the prompt and the prototype CSS say.

## Mood insights (V3.8f, frame 486:33348)
- `lib/v3/more/mood/mood_insights.dart` (pure maths), `v3MoodInsightsProvider` in `mood_providers.dart`, `v3_mood_insights_page.dart` (`V3MoodInsightsPage`). Opens from "Mood insights →" on the check-in page (now shipped in release builds).
- **The range is the last 7 days, ending today.** The frame has no range choice, so there is none (flagged).
- **What counts.** A check-in is an entry with a face: every one of yours (private or shared) and your partner's shared ones. Level 0 (no face yet) never counts. A partner's private day is an empty ring, "not shared" for screen readers.
- **Mostly** is the level seen most often. A tie is never settled silently: every tied level is named with "and" ("Okay and good") and each gets its face. Under 3 check-ins it says "Not enough yet" and the "Good or Great on N of them." line is hidden. The check-in page's "Mostly" uses the same rule now (it used to pick the lower level).
- **Felt most**: the four feelings picked most across the counted check-ins, ties in chip order. Each bar has 14 ticks, one per possible check-in in 7 days for two people. Hidden when no feelings were picked.
- **Stands out** is derived, never invented. The best day is the one with the highest mean level of its dots. It is said only when that day is best on its own, at Good or better, and at least two days have check-ins; otherwise the card is not shown. The detail names the levels ("Both Great.", "You Great, Ancy Good.", "Ancy Great.", or "Great." with no partner) and adds "Every habit kept." only when every person in it kept every due day habit that day (`habitDayLevel == all`; a day with nothing due never counts). Plans ("lunch cooked at home together") are not used: nothing in the records says what a plan was in a way that can be said truthfully.
- **Three good things**: up to three, from the counted check-ins. The newest of yours and the newest of your partner's go in first, then the next newest of anyone; they are listed oldest first, as in the frame. Hidden when the week has none.
- **Foot line**: "Only you two see this." when you have a partner and every one of your check-ins this week is shared; otherwise "Only you see this.".

## Documents data layer (V3.8g, no frame)
- **Files.** One sealed file per page, `cove_private/papers/<paper>/<file>.enc`. AES-256-GCM with a key derived from the home key by HKDF-SHA256 (label `cove-paper-files/v1`), so the file key is never the relay key. Layout `CVF1` + 12-byte nonce + ciphertext and tag. Type is read from the first bytes (JPEG, PNG, PDF), never the name; a photo must be JPEG or PNG. Limit 10 MB. The picker shrinks photos to 2,000 px JPEG (`PaperFileLimits.photoMaxSide`, quality 85, as Mood does); the store does not re-encode. Written to `.part` then renamed; read back into memory only.
- **Status of a file** (`PaperFileStore.status`): here; on the other phone (shared paper, viewer is not the owner: "The file is on Saba's phone.", V3.8h); did not come back (owner's paper, file missing or failed its check after a restore: "The file did not come back").
- **Lock.** `paperLockProvider`: web, checking, noScreenLock, locked, unlocked. Unlock asks `local_auth` (biometric or PIN, `biometricOnly: false`). It relocks when the app returns after 2 minutes or more in the background (the time is compared on return, so a suspended timer cannot miss it). If the plugin fails, the state stays locked; it never opens.
- **Folders** are renamed and reordered on this phone only. The prompt does not ask for custom folders, so every folder is one of the eight defaults with fixed ids, and a shared paper's folder always exists on both phones. A renamed default keeps its name on this phone only.
- **Who may change what.** Only the owner changes who sees a paper. Either of you can edit a shared paper's details (they sync). If the other phone deletes a shared paper, sync removes it here too, and the orphan sweep deletes its files.
- **Coming up**: papers you can see whose date is within 90 days or past, soonest first, ties by name. **Counts**: a shared paper, or one of your own; "private" counts your own private papers only.
- **Last four.** `detailsJson.policyLast4` must be exactly four digits; anything else is refused on write and dropped on arrival. The field uses `PaperLastFour.inputFormatters` (digits only, at most 4). Label "Ends in 4417".
- **Reminders.** 9 AM on 30 and 7 days before `endsOn` (from `remindDaysJson`), only if still ahead. Each phone schedules for the papers it can see. Planned again on app resume, after every repository write, and while More is open when synced papers change; a shared paper that arrives while the app is in the background gets its reminders at the next resume. Title "Documents"; body "<name> runs out in N days." for a shared paper, "A paper runs out in N days." for a private one. Module `home`, event type `paper_reminder`, payload `{open: documents}` only. These are local reminders: notify-partner never sees them, so the redeploy needs no new push type. `paper_saved` and `paper_withdrawn` are already silent there (V3.8a).
- **Backup** files one by one: see [`backup_and_recovery.md`](./backup_and_recovery.md) §4a.

## Documents pages (V3.8h, frames 486:33563, 486:33676, 486:33719, 486:33795, 486:36175)
- **Lock first.** Every page (Documents, a folder, a paper, the viewer, and the Add a paper form) sits behind `V3DocumentsLockGate`. It asks for the phone's lock as soon as it shows and draws nothing of the papers until it opens: only the back button, the line "Locked with your phone's lock." and "Unlock" (for when the prompt was dismissed). With no screen lock it says "Set a screen lock on this phone to keep papers safe."; on the web build, "Available in the Cove Android app". Leaving Documents locks it again, so opening it again asks again. The 2-minute relock (V3.8g) also applies.
- **Documents.** "N papers · locked" counts the papers the viewer can see. "Coming up" uses the V3.8g rule (90 days or past). Lines: "Renews in N days. Cove reminds you both." (or "you" for a private paper), "Ends in N days.", and for a past date "Ran out on 14 Oct 2026." The date is burnt at 30 days or fewer, and the screen reader hears the days. A shared paper whose folder this phone does not have (a folder the other phone added) is listed under "Other papers".
- **Folders: Edit** opens a sheet to rename a folder (tap it), move it up or down, and "Add a folder". Folders are local to each phone (V3.8g). Deleting a folder is not offered.
- **A folder.** Rows say "Renews / Ends <date>" within 90 days or past, otherwise "Valid till <date>", then "Both of you" or "Only you". A private paper also shows a lock icon. The list builds lazily. "Add to <folder>" opens Add a paper with that folder chosen.
- **A paper.** The file card shows on the phone that added the paper: "Policy PDF" in the Insurance folder, otherwise "PDF"; "· N pages" when the paper has more than one file; "Photo" or "Photos · N pages" for photos. A single PDF with several pages shows no count, because counting would mean decrypting it. On the other phone the card is replaced by "The file is on <owner>'s phone." The date block shows within 90 days or past. Details rows open plain V3.2c sheets: a text field (insurer, covers; the policy number takes four digits only), the saving date picker (empty allowed), a choice list (Remind me, Who sees it, Folder). Only the owner changes who sees it (with Undo) and sees "Add the new policy". "Edit" in the top bar renames the paper.
- **Delete** asks first and says what goes (its pages, the earlier versions in History, from both phones if shared). It cannot be undone because the bytes are deleted, so there is no Undo toast and the sheet says so.
- **History** lists the earlier versions, newest first: "Added <date>", "Until <date> · N pages". The owner can open one in the viewer.
- **Viewer.** Pages are decrypted into memory, one per screen. Photos zoom; PDFs render with `pdfrx` from memory (pdfium `FPDF_LoadMemDocument`), so no decrypted file touches the disk.
- **Add a paper.** Each "Take a photo" or "Pick a file" adds a page, listed as "Page N · PDF/Photo" with a remove button. A picked file's name suggests the paper name until you type one. "Just you" is the default (decision 5). "Runs out on" is optional. Closing with anything entered asks "Discard this?". In renew mode the sheet is "Add the new policy": pages and date only.
- **Pickers.** `image_picker` (camera, 2,000 px, quality 85) deletes its cache copy; `file_picker` (PDF, JPG, PNG, `withData`) has its cache cleared right after reading.

## Documents stack (V3.19a, frames 692:44177, 692:44459; change log 03 and 76)
- **The page is a stack of folders**, one per folder in `local_doc_folders` in order, then "Other papers" when a shared paper's folder is not on this phone. Measures from the prototype `DK`: tab 32 (name centred, 16 from the left), 70 between folder tops, the count 44 from the folder top and 16 from the right, the last folder's body 72, folder corners 12. At large text the tab and the strip grow to fit their text; the tab name ellipsizes rather than run under the due tab.
- **Due** (PROPOSED, Saba to confirm): a paper is due when it has ended or ends within 30 days (`kPaperUrgentDays`, the first reminder), the same window as the More card's "N due". The header says "N papers · M due" (no due part at 0). A folder's due tab shows the earliest due date; the date shows nowhere else on the page. The 90-day "Coming up" rule stays only for the Home Documents widget.
- **Lock** on a folder when the viewer has a "Just you" paper in it. The other person's private papers never reach this phone, so they never count or show a lock.
- **Edit folders** has no place in 692:44177; a quiet "Edit folders" link under the foot line keeps the V3.8h sheet reachable until V3.19c (NO-FRAME).

## Photo previews (V3.10f, no frame)
- One full-screen viewer for every photo (`V3PhotoViewerPage`): Mood's photo and a photo paper's pages. Ink ground, Close top left (the back pattern), swipe down or Back closes, no share. Decrypted bytes stay in memory; nothing decrypted is written.
- A paper's page previews its file in place: photos on a white card (strip with "Page N of M" and dots when several), a PDF as a card with its first page when a renderer is present (`pdfrx` is). The other phone keeps "The file is on <name>'s phone."
- Decode at the size shown: the strip at the card's size, the viewer at twice the screen (room to zoom). Images are evicted when the page leaves.
- App switcher: since `V3.11f` the paper page and the viewer set `FLAG_SECURE` (see below). The previews hide themselves while the app is not resumed (`V3HiddenWhenAway`); on Android the switcher snapshot is not guaranteed to catch that frame. The Documents lock (relock after 2 minutes away) still gates every view.

## Papers screenshot-proof, and the photo loader (V3.11f, no frame)
- **Secure window.** While a paper page (`V3PaperPage`) or the paper viewer (`V3PaperViewerPage`) is open, Android's `FLAG_SECURE` is on: screenshots, screen recording and the app switcher's thumbnail are blank. A photo opened full screen from a paper sits over the paper page, so it is covered too. One counter owns the flag (`V3SecureScreen`, `lib/v3/widgets/v3_secure_screen.dart`, channel `cove/secure`); `V3SecureScope` takes it in `initState` and gives it back in `dispose`, so pop, replace and remove all clear it, and two secure pages never clear each other. The state is sent again when the app resumes. With no platform it does nothing.
- **Not secure:** the Papers list and folders (names and a doc icon only, no preview, per 486:33676), Mood photos and Home photos (out of scope).
- **No note on the paper page** about screenshots: there is no place for one in 486:33719 without a new element.
- **iOS:** there is no iOS target. On iOS the same would need a secure `UITextField` layer trick for capture, and a blur in `applicationWillResignActive` for the switcher; neither stops a recording as Android does.
- **Photo loader.** Where a photo decrypts or decodes, `V3PhotoReveal` (`lib/v3/widgets/v3_photo_loading.dart`) shows nothing for 120 ms, then `V3PhotoLoading`: the photo's own box in mist with a soft paper-coloured band sweeping across (1.4 s, six sweeps, then still). It is still with Reduce Motion. The picture fades in over it in 150 ms (at once with Reduce Motion). A photo that will not open shows `V3PhotoFailed` (the still picture mark on mist), or the place's own failed state (the paper's "Can't open this file" with Try again, the viewer's line, Home's empty card for the single photo).
- Used by: the paper strip, the PDF card thumbnail (while the file decrypts), the paper viewer, the full-screen photo viewer (Mood, paper photos, the Home gallery), the Mood thumbnail, Home's single photo, the carousel and the gallery tiles.

## Profile and settings (V3.8i, frame 486:11950)
- **One page in v3.** `V3ProfilePage` (`lib/v3/more/profile/`) replaces the v2 `ProfileScreen` everywhere v3 opens settings: the photo on More, the "Profile and settings" row, the Home header and the Time page. The v2 `ProfileScreen` stays for the v2 app (flag off), where "Try the new Cove" lives.
- **Head.** Photo (72, radius 14, grey like every v3 photo), name, and "At home with <partner> since <MMM yyyy>" from the active home's `createdAt`. With nobody invited: "At home since <MMM yyyy>".
- **Sections.** The frame's four (You, Home, Money and time, Your data) with "The Nest" replaced by "Home", then **More settings** for the v2 settings the frame has no row for, then the foot line. Where each v2 setting went:
  - Home: Home (opens Our home, which holds Pets), Privacy, Pair a new phone, Switch home (only with 2 or more homes, as in v2), Activity.
  - Money and time: Categories (V3.8i opened Spends on its Categories tab; since V3.9g it opens the Categories page, see Phase 9 below), Month (opens the budget setup sheet: monthly budget, "Starts on the 1st").
  - Your data: Export (V3.8j), Backup and restore, Delete everything.
  - More settings: Notifications (5 areas), Currency, About Cove (version, What's fresh), Roadmap and wishlist, How Cove keeps this private, Sign out, Leave home.
  - Accounts and cards moved to the More page in V3.8b.
- **Light only.** No Light / Dark / System choice and no "Try the new Cove" in v3.
- **Quiet hours** (new, Reminders row). Off by default; when on, 10 PM to 7 AM unless changed. While quiet, a push about the partner's activity is a silent wake (like a muted area): it is not shown, and it stays in Activity. Reminders the person set for their own time still ring. Stored per phone in SharedPreferences (`QuietHours`), read by the notification pipeline in the background isolate.
- **Privacy page** ("What <partner> sees") lists, from the Phase 8 decisions and rule 7: shared (money, plans and routines, habits' streaks, to-do lists, the details of papers marked Both of you), only you unless you share (mood, papers marked Just you), never leaves this phone (paper files, mood photos and voice notes). A Documents row opens the papers to change who sees each one.
- **Sheets** (V3.2c pattern, rule 6): Your profile (photo, name; "Discard this?" when changed; toast "Saved"), Pair a new phone (the pairing QR), Sign out and Leave home (a plain confirm), Delete everything (the v2 wipe, typed "DELETE", says it cannot be undone).

## Export and Delete everything (V3.8j, frame 486:11950 rows only)
- **Export** is one sheet (no frame; V3.2c pattern): what goes in, what never does (mood), the dates (This month, This year, Everything), "Include the paper files", and "Make the file". It opens from the Export row and now ships in release builds.
- **The file** is `cove-export-yyyy-mm-dd.zip` with `README.txt` (one line), and one CSV per kind, each with a header row: `spends.csv`, `bills_and_emis.csv`, `bill_payments.csv`, `income.csv`, `savings.csv`, `todos.csv`, `plans.csv`, `papers.csv`. Amounts are rupees with no symbol or grouping (`1250.50`, `120000`); dates are yyyy-mm-dd; fields are quoted per RFC 4180; lines end CRLF.
- **What each holds.** Spends: the range, no transfers. Bills and EMIs: every commitment except savings plans (SIPs go through savings), not ranged. Bill payments: by due date in the range. Income: what landed in the range, from the same rule as the Income page (`resolveIncomeStatusForMonth`, so auto-marked pay counts). Savings: entries in the range. To-dos: added in the range. Plans: starting in the range (repeats are not expanded; the `repeats` column says how). Papers: the list the viewer can see (name, folder, kind, ends on, who sees it, added on), never ranged, never another person's private paper.
- **Mood is never read** by the export code. No mood table, line, good thing, photo or voice note can reach the zip.
- **Paper files** go in only when the switch is on and the phone's lock (V3.8g `paperLockProvider`) is open at the moment the file is made. Only the current version of papers this phone added (files of the partner's shared papers are on their phone). Folder `paper_files/<folder>/<paper>/<n>.<ext>`, decrypted. The README then says the files are not encrypted, and the sheet warns before. A file that cannot be decrypted fails the export rather than leaving it out quietly. Not offered on the web build.
- **Background.** Tables are read in steps with a progress line ("Making the file · 3 of 9"); the zip is packed in a background isolate (`Isolate.run`). "Stop" cancels between steps; a cancelled or failed export saves nothing.
- **Hand-off.** "Save the file" opens the system save sheet (`file_picker` `saveFile`, Android's create-document picker) where the person chooses the place. Cove writes nothing to a shared folder itself, keeps the zip only in memory, and sends it nowhere. No new package: `archive` and `file_picker` were already dependencies. There is no analytics in Cove; a test keeps log, network and analytics calls out of the export code.
- **Delete everything** keeps the v2 wipe and its typed "DELETE", restyled as the V3.8i sheet. It now empties every table on the phone (`db.allTables`; before, only the v2 tables and the Mood/Documents ones), then the private folder of paper files and mood photos and voice notes, the keys and the active home, then signs out. The partner's phone and the relay are untouched, and the sheet says so. It cannot be undone and says so; there is no Undo.

## Day one pages and Joining (V3.8k, frames 486:35777, 486:35826, 486:35924, 486:35973, 486:36024, 486:35319, 486:35379, 486:35448, 486:35512)
- **One Day one body.** `V3DayOneBody` (`lib/v3/widgets/v3_day_one.dart`) is the shared shape: the picture place, a headline, one line, "START HERE", numbered `V3StepCard` rows, an optional note. Bills, Loans, Time, Routines and Habits use it; To-do, Mood and Documents keep their own copies of the same layout.
- **When Day one shows.** Only while the tab has no records of its own, never over data: Bills when there is no bill at all; Loans when there is no loan, running or closed (before, all-closed fell back to Day one); Time when there are no plans, routines or habits; Routines when there is no routine; Habits when the home has no habit at all, stopped ones included. Habits with only the partner's habits keeps the old one-line empty list for the person viewed.
- **Rows open the real flows.** Bills: add bill, add subscription. Loans: bank loan, card EMI. Time: Add a plan (the Add flow), Set up routines (New routine form), Start a habit (habit form). Routines: Add a routine (form); Hand one over shows the prototype's toast "Add a routine first, then hand it over". Habits: Start a habit (form); "Do it with Ancy" opens the habit form when there is a partner, else the invite.
- **Picture places** held a v3 line icon in V3.8k; since V3.9b each shows its `V3Art` illustration (`V3DayOnePicture`, `V3JoinLayout.picture`).
- **Joining keeps the v2 behaviour.** The QR carries the home key straight to the other camera; the 6-digit code (valid 10 minutes) needs the two words checked on the inviter's phone. New: before asking to join with a code, the joiner's phone looks the code up (`HomeController.previewPairingCode`, the same `lookup_pairing_code` call the join request makes) so the page can say who invited them, and "Not now" sends nothing.
- **Flow.** Signed in, no home, v3 flag on: Welcome. "Start our home" is v2 home creation, then the v3 invite page. "I have an invite" is scan-or-type, then "Saba invited you · Join Home", then waiting for the two words, then the home. On the inviter's phone, a join request turns the invite page into the two-word check; "Let them in" opens "Ancy is in" ("Open Money" goes to the Money tab when the invite was opened inside the app; "Later" goes back).
- **Words.** "Home" everywhere the frames say "The Nest": "Join Home", the invite's caps label "HOME", and "AT HOME, BOTH OF YOU". The frame's link ("cove.app/join/…", "Share the link", "Copy link", "The link works for 7 days, and only once.") is not built: Cove has no join link. The invite shows the 6-digit code in its place with the v2 words.

## Release alpha.8 (V3.8m)
- **No way back to v2 in this build** (V3.9f adds one, see below). V3.8i removed "Try the new Cove" with the v2 Profile screen, and alpha.7 cannot open a v21 database. Saba decides whether a follow-up adds a hidden or debug-only switch (see [`ROLLOUT_V3_ALPHA8.md`](./ROLLOUT_V3_ALPHA8.md) section 8).
- **Real-data check.** Before release, a copy of a lived-in v20 database is upgraded to v21 and compared row by row, across every table (`test/v3/v3_phase8_release_data_test.dart`).

## Files on the phone (V3.9e, Saba 4 Dec 2026)
- **Mood photos and voice notes are sealed at rest** with the paper file key and format (`PaperCrypto`, `CVF1`). `MoodFileVault` (`lib/v3/more/mood/mood_files.dart`) is the only reader and writer. Thumbnails decrypt into memory; a voice note plays from a decrypted copy in `<temp>/cove_mood/play/`, removed when playback stops, when the page closes and at app start. The recorder writes to `<temp>/cove_mood/rec/` and the raw file is deleted once sealed. With no home key nothing is kept.
- **Migration.** Files from before V3.9e keep their path; the `CVF1` header tells sealed from plain. Each plain file is sealed to a `.part`, opened and compared, then renamed over the plain one. A missing key or a failed check leaves the plain file and the next start (or resume) tries again.
- **Every folder the app writes to** is listed in `lib/core/storage/app_file_stores.dart` (`kAppFileStores`). It is the only file that asks `path_provider` for a folder; a test fails if any other code does. Delete everything empties every table, runs `VACUUM`, then deletes everything in the documents, support, cache, temp and external folders except the open `cove_db.sqlite*`, plus the Home and goal photo files and their preference keys.

## The way back to v2 (V3.9f, PROPOSED d25)
- Hidden: About (Profile and settings › About Cove) → tap the version tag seven times → "Use the old Cove on this phone", a plain confirm (The old screens come back. Nothing is deleted. You can switch again from the old Profile.) with "Use the old Cove" and "Cancel". No row, no hint, no screen-reader action; the count starts again each time About opens.
- Yes pops to the first screen and turns `v3ShellProvider` off (SharedPreferences `cove_v3_shell`). The v2 Profile's "Try the new Cove" turns it on again.
- Data: v2 and v3 open the same v21 database with the same `AppDatabase`; the flag changes no table. `test/v3/v3_way_back_test.dart` proves a file written by v3 reads row for row the same in v2 and back in v3.
- To remove: drop `onVersionTap` from `V3ProfilePage._open` and delete `v3_old_cove_switch.dart`.

## Phase 9 summary (V3.9a to V3.9h)
- **Illustrations** (V3.9a to V3.9d): the 23 Figma artworks ship in `assets/v3/illustrations/`, named in `V3Art`. Day one pages, Joining, the celebrations, Habit sticks, One-time and New goal headers show them. SIP, Add a paper and New routine keep line icons; each line says `ARTWORK MISSING: <frame id>` in code, and a test fails on any "phase 9" left in `lib/`.
- **Files on the phone** (V3.9e): Mood files sealed at rest; Delete everything removes every file Cove wrote (above).
- **Way back to v2 and archived lists** (V3.9f, PROPOSED d25 and d26): above and in To-do lists.
- **One category list** (V3.9g, PROPOSED l01): `v3CategoriesProvider` is the one source for Add, Edit, Filter and Budget setup; Profile › Categories hides, orders and adds categories, per home on this phone only.
- **Review fixes** (V3.9h): `product/REVIEW_FIXES_V3.md` did not exist, so no review items were applied. Cleanup only: the `PHASE 9` prefix dropped from the three artwork-missing lines, stale notes updated, no behaviour change.
