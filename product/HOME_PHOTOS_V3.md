# Home Photos (`V3.1d`, shared since `V3.10d`, several since `V3.11d`)

*Status:* Active (`3.0.0-beta.3`, `Dec 5, 2026`)
*Modules:* [`home_photo_store.dart`](../lib/v3/home/home_photo_store.dart), [`home_photo_image.dart`](../lib/v3/home/home_photo_image.dart), [`v3_home_photo_controller.dart`](../lib/v3/home/v3_home_photo_controller.dart), [`photo_widget.dart`](../lib/v3/home/widgets/photo_widget.dart)

## Decisions
- **Saba, finding 8 (5 Dec 2026):** the Home photo belongs to the home. Whoever sets, changes or removes it, the other phone shows the same. A change never notifies. Until the other phone has the whole photo, it shows what it showed before, never a broken image.
- **Saba, finding 21 (5 Dec 2026):** the home has several photos, a carousel on Home and a page to manage them (`V3.11e` draws them). The last change wins per photo and for the order. A removed photo stays removed. Two photos added at once on both phones both show, by updatedAt; a later reorder wins.
- **Limit: 12 photos (PROPOSED).** At about 110 KB sealed each, 12 is about 1.3 MB on each phone and about 24 relay events (2 parts each, about 107 KB per event, about 2.6 MB on the wire). A pick that would pass 12 adds nothing and says "Home holds up to 12 photos. Remove one to add another." (PROPOSED wording). Photos received from the other phone are never refused, so two phones adding at once at 11 can end at 13.

## How it works

1. **Shrink and strip.** A picked picture is turned upright, shrunk to 1,000 px on its longest side, and every metadata block is dropped (EXIF with location, camera and time, ICC, comments). It is then re-encoded as JPEG at quality 72. Measured sizes: 60 KB (500 × 667), 113 KB (6000 × 4000 → 1000 × 667) and 156 KB (983 × 609).
2. **Sealed at rest, state in file names.** In `<documents>/cove_private/home/<home>/`, every file is sealed with the home file key (`PaperCrypto`, `CVF1`), like paper files and Mood attachments:
   - `photo_<updatedAtMs>_<photoId>.o<order>.cvf` is one photo.
   - `removed_<updatedAtMs>_<photoId>` (empty) remembers a removal.
   - `order_<updatedAtMs>_<rid>.cvf` is the order list (a JSON list of photo ids).
   - Per photo id the later updatedAt wins, and a removal wins a tie. For the order list the later (updatedAt, rid) wins. Older files are deleted.
3. **Shown order.** A photo's place in the order list, or its own `order` when the list does not name it (a photo added after the last reorder). Ties go by updatedAt, then id. A new photo takes the place after every photo shown now. Undo puts a removed photo back with the same id and place.
4. **On the wire.**
   - `home_photo_set`: the sealed bytes in numbered parts of 60,000 bytes. Each part carries `photo_id`, `order`, `updated_at`, `part`, `parts` and `data`.
   - `home_photo_removed`: `photo_id` and `updated_at` only.
   - `home_photo_order`: `order_id`, `photo_ids` (the whole list) and `updated_at`.
   - The outbox encrypts each event again, so the relay sees no picture and no photo id. Each part is about 107 KB on the wire, well under Supabase Realtime's 256 KB broadcast limit (free plan). The `home_events.encrypted_payload` column is TEXT with no size check. No new server piece.
5. **Receiving.** Parts wait, still sealed, in `incoming/<updatedAtMs>_<photoId>/`. A photo is installed only when every part is there and the seal opens. A stale set, removal or order is ignored. A damaged part never shows.
6. **Upgrade from beta 2.** A V3.10d file (`photo_<ms>_<id>.cvf`, no order) reads as order 0, so the photo held today is the first. Nothing is renamed, sent or fetched again.
7. **Older phones.**
   - **beta 2** keeps one photo: whichever photo was set or removed last. A removal of any photo empties its tile until the next set. It drops `home_photo_order`, and writes an activity row for it that v3 never shows. It does not crash.
   - **v21** has no case for any of the three kinds. It records the event id and moves on.
   - The client's `unconditionallySilentEventTypes` and the relay's `SILENT_SYNC_EVENTS` list all three. `home_photo_order` in the relay list needs a `notify-partner` redeploy.
   - Events a beta-2 phone took in are recorded as applied. After it upgrades it holds only that one photo until the photos change again, so install beta 3 on both phones before adding a second photo.
8. **Photos from before V3.10d.** A plain photo under `v3_home_photos/` is sealed in place with stamp 0 and order 0, then the plain file and its preference are deleted. It is not sent; shared photos are added after it.
9. **Backup.** Every sealed photo and the order list are in the backup's file list (raw form). A restore puts them back in order. Removal marks and incoming parts are not backed up.
10. **Delete everything** empties `cove_private/` on this phone. It sends nothing, so the other phone keeps its photos; the sheet says so.
11. **Logs.** The photo code makes no log call. No picture, path or file name reaches a log (`test/v3/v3_home_photo_share_test.dart`).

## Controller API (`V3HomePhotoNotifier`, for `V3.11e`)
- `photos` (ordered) and `v3HomePhotosProvider`, which the carousel and gallery watch.
- `addPhotos(List<XFile>)` / `addPhotoBytes(List<Uint8List>)` → `V3HomePhotoAddResult` (`added`, `overLimit`, `message`).
- `remove(id)` → `RemovedV3HomePhoto`, and `restore(removed)` for Undo.
- `reorder(ids)`.
- The single-photo widget's calls (`pickAndSavePhoto`, `replacePhoto`, `savePhotoBytes`, `removePhoto`, `restoreRemovedPhoto`) act on the first photo until `V3.11e` replaces them.
