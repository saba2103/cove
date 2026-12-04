# Home Photo (`V3.1d`, shared since `V3.10d`)

*Status:* Active (`3.0.0-beta.2`, `Dec 5, 2026`)
*Modules:* [`home_photo_store.dart`](../lib/v3/home/home_photo_store.dart), [`home_photo_image.dart`](../lib/v3/home/home_photo_image.dart), [`v3_home_photo_controller.dart`](../lib/v3/home/v3_home_photo_controller.dart), [`photo_widget.dart`](../lib/v3/home/widgets/photo_widget.dart)

## Decision (Saba, finding 8, 5 Dec 2026)

The photo of the two of you on Home belongs to the home. Whoever sets, changes or removes it, the other phone shows the same. The last change wins. Until the other phone has the whole photo, it shows what it showed before (its own photo or the empty card), never a broken image. A change never notifies.

## How it works

1. **Shrink and strip.** A picked picture is turned upright, shrunk to 1,000 px on its longest side, and every metadata block is dropped (EXIF with location, camera and time, ICC, comments). It is then re-encoded as JPEG at quality 72. Measured sizes: 60 KB (500 × 667), 113 KB (6000 × 4000 → 1000 × 667) and 156 KB (983 × 609).
2. **Sealed at rest.** The photo is kept in `<documents>/cove_private/home/<home>/photo_<updatedAtMs>_<id>.cvf`. It is sealed with the home file key (`PaperCrypto`, `CVF1`, HKDF of the home key), like paper files and Mood attachments. A removal is remembered as an empty `removed_<updatedAtMs>_<id>` file. The newest (updatedAt, then id) wins; anything older is deleted.
3. **On the wire.** The sealed bytes are cut into numbered parts of 60,000 bytes. Each part is one `home_photo_set` event carrying `photo_id`, `updated_at`, `part`, `parts` and `data` (base64 of the sealed slice). Removing sends `home_photo_removed` with `photo_id` and `updated_at` only. Each event is encrypted again by the outbox, so the relay sees no picture. Each part is about 107 KB on the wire, well under Supabase Realtime's 256 KB broadcast limit (free plan) and its 1,024 KB Postgres Changes limit. A 1,000 px photo is usually one to three parts. No new server piece was added.
4. **Receiving.** Parts wait, still sealed, in `incoming/<updatedAtMs>_<id>/`. The photo is installed only when every part is there and the seal opens. A stale event (not newer than what the phone has) is ignored. A damaged part never shows.
5. **Older phones.** A v21 phone has no case for the two kinds: it records the event id and moves on. The client's `unconditionallySilentEventTypes` and the relay's `SILENT_SYNC_EVENTS` list both kinds. The relay list needs a `notify-partner` redeploy; until then a v21 phone gets the relay's generic push line.
6. **Photos from before V3.10d.** A plain photo under `v3_home_photos/` is sealed in place with stamp 0, then the plain file and its preference are deleted. It is not sent, so any shared change wins over it.
7. **Backup.** The sealed photo is listed in the backup's file list (raw form), like paper files. A restore puts it back sealed. Removal marks and incoming parts are not backed up.
8. **Delete everything** empties `cove_private/` on this phone. It sends nothing, so the other phone keeps its photo; the sheet says so.
9. **Logs.** The photo code makes no log call. No picture, path or file name reaches a log (`test/v3/v3_home_photo_share_test.dart`).
