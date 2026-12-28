# Delete everything — the other phone confirms (V3.20i)

Decision 6 (Saba): "Delete everything: the other phone confirms before it wipes." PROPOSED 1, 7 and 8 of Phase 20 are built as written and flagged for Saba.

## Who sees what
- **Alone** (no partner user id in `home_members`, or the partner left): cancel the open invite link (V3.11j), remove this phone's stored files (V3.18h), ask the server to remove the home's rows **only if you are its one member** (V3.21ae), then this phone's push token and the profile photo (V3.21ab), wipe tables and files, delete the keys, sign out. When the server counts another member, this is Delete only on this phone (see "The alone path asks the server (V3.21ae)").
- **With a partner**: the frame's pop-up (692:13524) says "For both of you, on both phones. <name> has to say yes first. This can't be undone." Delete everything sends an ask and opens the waiting page. **Nothing is wiped until the other phone says yes.**
- **The other phone** shows a confirm over whatever is open (and when opened from the notification). It asks you to type DELETE. **Delete everything** sends the yes, then wipes. **Keep it all** sends the no.
- **On a no** the asker's waiting page says "<name> said no." and "Nothing was deleted." (Saba, 13 Dec 2026, V3.21g; "Your partner said no." while the name is not known). It replaced "<name> kept it all", so "kept" is banned on this page again.
- **Delete only on this phone** (a quiet link on the waiting page): the old behaviour, after one more confirm. Nothing is sent, and nothing is removed from the server by the cleanup (the other person still uses the home). Sign-out itself still drops this phone's push token, as every sign-out does.
- An ask lives **7 days**. After an hour the waiting page says the other phone may need the latest Cove (an older phone ignores the new kinds).

## Events
| Kind | Payload | Push |
|---|---|---|
| `home_delete_asked` | `{ask_id, asker_id, asked_at}` | yes: "<name> asked to delete everything." Quiet hours and area switches don't hold it back. |
| `home_delete_answered` | `{ask_id, yes}` | silent |
| `home_delete_cancelled` | `{ask_id}` | silent |

None of the three is named in a log line, the activity log, analytics or a crash report (`SyncEngineImpl.loggableEventType` gives `private`). `notify-partner` is changed and tested but **not deployed**.

## The ask's time (V3.21z, Saba p21m, 28 Dec 2026)
- `asked_at` is the time the ask was made (milliseconds since the epoch, UTC), inside the encrypted payload only. The event kind, the other fields and `notify-partner` are unchanged (it reads only the row's type, home and actor).
- The receiving phone uses `asked_at` when it is an integer; a time more than a day ahead of its clock counts as now. Without it (an alpha.13 phone) it uses the relay's time (PROPOSED 5): the fix is complete when both phones run alpha.14.
- An ask whose time is 7 days old or more is ignored on arrival: no confirm, nothing kept, no answer, no notification (`composeNotification` returns null). A push that shows anyway opens Home.
- The asker: before every flush, an ask still in the outbox that is 7 days old (its `asked_at`, else the time it was queued) is taken out (`dropExpiredDeleteAsks`), so it is never sent late; the phone's ask store forgets it at the same time.
- An answer to an ask the phone no longer knows is ignored, as before.

## Order, and a kill at each step
The ask state is kept on the phone only (`DeleteAskStore`, shared preferences). Every step can run twice safely.
- **Asker:** keep the ask, then queue it. If the app is killed in between, the next open queues it again (by ask id, never twice). If the ask is still waiting when the app opens, the app pulls first (5 s at most), so an answer that came while it was closed is read before Home shows.
- **Other phone, yes:**
  1. Mark "answering".
  2. Remove the stored files.
  3. Queue the yes, flush, and wait until the outbox row says the relay accepted it. If it never does, take the row back out, clear the mark and show "Couldn't reach Cove. Try again.": nothing is wiped.
  4. Mark "relayed".
  5. Remove its own push token and its own profile photo from the server (V3.21ab). Never the home's rows: the asker's phone still needs them to read this yes.
  6. Wipe the tables and files, then delete the keys, then forget the ask, then sign out.

  The answer is on the relay before the keys go, and the stored files are gone before that.
- **Asker, on yes:**
  1. Make sure its own ask is on the relay. When both asked, the other phone takes this ask as its yes.
  2. Mark "relayed".
  3. Remove the stored files, cancel the link.
  4. Remove the home's rows on the server (`delete_home_server_data`, with the home id read before anything is wiped), then this phone's push token and the profile photo (V3.21ab). This comes after the yes was read, because the other phone needed the server to send it.
  5. Wipe, delete the keys, forget the ask, sign out.
  6. Show the done page. When the server removal did not return `done`, it adds one line (PROPOSED 4, NO-FRAME, Ancy confirms wording): "Some encrypted leftovers may remain on Cove's server."
- **Resuming:** a phone killed after "relayed" resumes the wipe without sending again, so it works offline. A phone killed between forgetting the ask and signing out has no key and no ask: it opens on the missing-key page, and nothing stale can wipe a later home.
- **Both ask at once:** a phone that receives an ask while its own is waiting marks its own as yes. The earlier ask stands, the later one gets no confirm, and no answer is sent.
- **Both ask at once and the server (V3.21ac):** a yes that came from the other phone's own ask is kept apart from an answered yes (the store's `bothAsked`). Then the asker does **not** call `removeHome`: the other phone may not have read this phone's ask yet, and it needs the home's rows to read it. Both phones still remove their own token and photo and wipe, and both done pages show the leftovers line. The rows stay until Saba's sweep. Found by the V3.21ac end-to-end harness: before this, the first phone to finish removed the rows and the other phone, if it had not read the ask yet, was never wiped.

## What stays on the server after a wipe (V3.21ab)
Once Saba has installed the V3.21aa function, Delete everything (the asker, or alone) removes the home's rows: `homes`, and through the cascades `home_members`, `home_events`, `event_deliveries`, `pairing_codes`, `pairing_requests` and `invite_links`. Each phone removes its own `user_devices` row and every object under `<userId>/` in `avatars`, and clears the photo address in its sign-in settings when it points there. What stays:
- Supabase auth: the Google sign-in user, and its metadata keeps the display name.
- `cove-files` and `avatars` (Storage): copies the Storage API could not reach (offline, or an error). The app says so for `cove-files`.
- `pairing_codes` / `pairing_requests` rows not tied to the home: these expire.
- `pairing_rate_limit_events`: per user, no home id.

If the function is not installed, the call fails, or the phone is offline, the phones are wiped anyway and the done page says "Some encrypted leftovers may remain on Cove's server." Then the home's rows stay as before this phase (encrypted payloads; the home id, author id, event kind and time are visible) until Saba sweeps them (`supabase/sweep_old_homes.sql`).

## The app's call (V3.21ab)
- `lib/v3/more/profile/server_cleanup.dart`, `ServerCleanup` (one place, `serverCleanupProvider`; tests use a fake client). Nothing in it logs, reports or writes an activity row; the result only decides the done page's line.
  - `removeHome(home id)`: calls `delete_home_server_data`. `done` (any answer, including the zero result of a second call), `notInstalled` (PostgREST `PGRST202` or Postgres `42883`), `skipped` (no client, not signed in, no home id, or a network error twice), `failed` (any other error, or 8 seconds). One retry on a network error; 8 seconds at most in all; never throws.
  - `removeOwnDevice()`: deletes this phone's `user_devices` row, the token read the way sign-out reads it.
  - `removeOwnPhoto()`: lists and removes `avatars/<userId>/*` through the Storage API (never SQL) and clears `avatar_url` / `picture` in the sign-in settings when they point there. A Google photo address is left alone.
- Order, each step safe to run twice:
  - Asker: ask on the relay, files, link, `removeHome` (not when both asked, V3.21ac), token, photo, wipe, keys, forget, sign out.
  - Answerer: files, yes on the relay, token, photo, wipe, keys, forget, sign out. Never `removeHome`.
  - Alone: link, files, `removeHomeIfAlone` (V3.21ae), token, photo (not when `notAlone`), wipe, keys, sign out. (The link comes first, as since V3.11j.) Never `removeHome`.
  - Delete only on this phone, and the v2 dialog: no `ServerCleanup` call.
- A phone killed after `removeHome` and before the wipe runs the rest at the next open; the second `removeHome` gets the zero result and counts as `done`.
- Known edge (V3.21ab), fixed in V3.21ae: alone meant the app knew no partner user id. If a partner was still a member but their profile had not loaded, the alone path removed the home's rows for both. Now the server decides (below).

## The alone path asks the server (V3.21ae)
Saba, 28 Dec 2026: the other phone says yes first, always. The app's "alone" (no partner id loaded) can be wrong, so the server decides in one step.
- SQL: `delete_home_server_data_alone(home id)`, the third function in the V3.21aa migration (edited in place, still not applied). Signed out, no id or not a member: the zero result with `"alone": false`. Otherwise it locks the `homes` row (`FOR UPDATE`) and counts `home_members` for it: exactly 1 (the caller) runs `_delete_home_rows` and adds `"alone": true`; two or more touch nothing and answer the zero result with `"alone": false`. The count and the delete are one transaction, so a partner joining at that moment waits on the lock and cannot slip between.
- App: `ServerCleanup.removeHomeIfAlone(home id)`. `done` when the answer says `"alone": true`, or says `"alone": false` and the `homes` row is gone (a second call after a kill). `notAlone` when it says `"alone": false` and the home is still there (or that check fails: the safe side). An answer with no `alone` key (the V3.21aa function only) is `failed`. `notInstalled`, `skipped` and `failed` as `removeHome`: 8 seconds, one retry on a network error, never throws.
- `DeleteSteps.wipeEverywhere` (the alone sheet) calls `removeHomeIfAlone`, never `removeHome`. The asker keeps `removeHome` (the yes has been read); the answerer calls neither.
- `notAlone`: as Delete only on this phone. No token or photo removal beyond what sign-out does, the wipe goes on, no leftovers line (the home is still the partner's, as the sheet says). `ServerRemoval.leftovers` is false for `done` and `notAlone`.
- `notInstalled`, `skipped`, `failed`: as V3.21ab. The token and photo go, the wipe goes on, and the result says leftovers. The alone sheet has no done page, so (as in V3.21ab) the line is not drawn there; only the asker's done page draws it.

## The server cleanup (V3.21aa)
Saba decided on 28 Dec 2026 that Delete everything removes the home's rows from the server. The SQL is written and **not applied**. Until Saba installs it, Delete everything still wipes the phones, the server keeps its rows and the done page says the one extra line. V3.21ab makes the app call it (above).

Files:
- `supabase/migrations/20261228000000_v3_delete_home_data.sql`: three functions (the third, `delete_home_server_data_alone`, since V3.21ae; see above).
  - `delete_home_server_data(home id)`: what the app calls. For a signed-in member of that home it removes the `homes` row; the cascades remove `home_members`, `home_events`, `event_deliveries`, `pairing_codes`, `pairing_requests` and `invite_links`. Anyone else gets `{"home": false, "members": 0, "events": 0, "deliveries": 0}` and nothing changes, with no error.
  - `_delete_home_rows(home id)`: does the removal. Only the SQL editor's owner role can run it (for the sweep).
  - Never touched: `storage.objects` (the app removes files through the Storage API), `auth.users`, `user_devices` (each phone removes its own).
- `supabase/sweep_old_homes.sql`: Part A lists every home; Part B removes one old test home.
- `supabase/tests/delete_home_data_test.sql`: checks for a scratch project.

What Saba does by hand:
1. Read `supabase/migrations/20261228000000_v3_delete_home_data.sql` top to bottom.
2. Open the SQL editor of the Cove project in the Supabase dashboard, paste the whole file and run it. It changes no row.
3. Check the three functions exist: `SELECT proname FROM pg_proc WHERE proname IN ('delete_home_server_data', 'delete_home_server_data_alone', '_delete_home_rows');` returns three rows. Rollback: `DROP FUNCTION` each of the three (the lines at the end of the migration).
4. Optional: on a scratch project (never the live one), run `schema.sql`, the migrations, then `supabase/tests/delete_home_data_test.sql`. A clean run ends with the notice "delete home data: all checks passed" and leaves nothing behind.
5. Open `supabase/sweep_old_homes.sql` and run Part A only. Note the home in use now (newest events) and the finished test homes.
6. For each finished test home, one at a time: uncomment the Part B line, put that home's id in place of `<home id>`, run that line only, comment it out again. Never the home in use now.
7. Run Part A again: the removed homes are gone, every other home is still there.

If `schema.sql` or `patch_sync_fix.sql` is ever run again, run the migration again too: their `GRANT EXECUTE ON ALL FUNCTIONS` would let signed-in users call `_delete_home_rows`.
