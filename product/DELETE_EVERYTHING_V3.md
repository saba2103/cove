# Delete everything — the other phone confirms (V3.20i)

Decision 6 (Saba): "Delete everything: the other phone confirms before it wipes." PROPOSED 1, 7 and 8 of Phase 20 are built as written and flagged for Saba.

## Who sees what
- **Alone** (no partner user id in `home_members`, or the partner left): as before. Cancel the open invite link (V3.11j), remove this phone's stored files (V3.18h), wipe tables and files, delete the keys, sign out.
- **With a partner**: the frame's pop-up (692:13524) says "For both of you, on both phones. <name> has to say yes first. This can't be undone." Delete everything sends an ask and opens the waiting page. **Nothing is wiped until the other phone says yes.**
- **The other phone** shows a confirm over whatever is open (and when opened from the notification). It asks you to type DELETE. **Delete everything** sends the yes, then wipes. **Keep it all** sends the no.
- **On a no** the asker's waiting page says "<name> said no." and "Nothing was deleted." (Saba, 13 Dec 2026, V3.21g; "Your partner said no." while the name is not known). It replaced "<name> kept it all", so "kept" is banned on this page again.
- **Delete only on this phone** (a quiet link on the waiting page): the old behaviour, after one more confirm. Nothing is sent.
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
  5. Wipe the tables and files, then delete the keys, then forget the ask, then sign out.

  The answer is on the relay before the keys go, and the stored files are gone before that.
- **Asker, on yes:**
  1. Make sure its own ask is on the relay. When both asked, the other phone takes this ask as its yes.
  2. Mark "relayed".
  3. Remove the stored files, cancel the link, wipe, delete the keys, forget the ask, sign out.
  4. Show the done page.
- **Resuming:** a phone killed after "relayed" resumes the wipe without sending again, so it works offline. A phone killed between forgetting the ask and signing out has no key and no ask: it opens on the missing-key page, and nothing stale can wipe a later home.
- **Both ask at once:** a phone that receives an ask while its own is waiting marks its own as yes. The earlier ask stands, the later one gets no confirm, and no answer is sent.

## What stays on the server after a wipe (unchanged by this phase; Saba decides)
- `homes`: the home's row stays.
- `home_members`: both people stay members. Only Leave removes a row. Signing back in finds the home with no key, so the app shows the missing-key page.
- `home_events`: every event stays. The payloads are encrypted, but the home id, author id, event kind and time are visible. That includes the three kinds above.
- `event_deliveries`: the delivery rows stay.
- `user_devices`: each phone's push token stays, so pushes for that home can still arrive.
- `invite_links`: cancelled when reachable; otherwise it works until it expires.
- `pairing_codes` / `pairing_requests`: these expire.
- `cove-files` (Storage): each phone removes the copies it uploaded. Copies it could not reach stay, and the app says so.
- `avatars` (Storage): the profile photo stays.
- Supabase auth: the Google sign-in user stays, and its metadata keeps the display name.

## The server cleanup (V3.21aa)
Saba decided on 28 Dec 2026 that Delete everything removes the home's rows from the server. The SQL is written and **not applied**. Until Saba installs it, Delete everything still wipes the phones and the server keeps its rows (the list above). V3.21ab makes the app call it.

Files:
- `supabase/migrations/20261228000000_v3_delete_home_data.sql`: two functions.
  - `delete_home_server_data(home id)`: what the app calls. For a signed-in member of that home it removes the `homes` row; the cascades remove `home_members`, `home_events`, `event_deliveries`, `pairing_codes`, `pairing_requests` and `invite_links`. Anyone else gets `{"home": false, "members": 0, "events": 0, "deliveries": 0}` and nothing changes, with no error.
  - `_delete_home_rows(home id)`: does the removal. Only the SQL editor's owner role can run it (for the sweep).
  - Never touched: `storage.objects` (the app removes files through the Storage API), `auth.users`, `user_devices` (each phone removes its own).
- `supabase/sweep_old_homes.sql`: Part A lists every home; Part B removes one old test home.
- `supabase/tests/delete_home_data_test.sql`: checks for a scratch project.

What Saba does by hand:
1. Read `supabase/migrations/20261228000000_v3_delete_home_data.sql` top to bottom.
2. Open the SQL editor of the Cove project in the Supabase dashboard, paste the whole file and run it. It changes no row.
3. Check the two functions exist: `SELECT proname FROM pg_proc WHERE proname IN ('delete_home_server_data', '_delete_home_rows');` returns two rows.
4. Optional: on a scratch project (never the live one), run `schema.sql`, the migrations, then `supabase/tests/delete_home_data_test.sql`. A clean run ends with the notice "delete home data: all checks passed" and leaves nothing behind.
5. Open `supabase/sweep_old_homes.sql` and run Part A only. Note the home in use now (newest events) and the finished test homes.
6. For each finished test home, one at a time: uncomment the Part B line, put that home's id in place of `<home id>`, run that line only, comment it out again. Never the home in use now.
7. Run Part A again: the removed homes are gone, every other home is still there.

If `schema.sql` or `patch_sync_fix.sql` is ever run again, run the migration again too: their `GRANT EXECUTE ON ALL FUNCTIONS` would let signed-in users call `_delete_home_rows`.
