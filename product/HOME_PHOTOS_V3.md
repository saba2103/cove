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
- `V3.11e` adds `pickAndAddPhotos()` (the system multi-picker, capped at the room left), and on the state `arriving` (photos part-received from the other phone), `damagedIds` (held but will not open), `heldCount` and `imageFor(i)`. Edit Home's Replace and Remove still act on the first photo.

## Carousel and gallery (`V3.11e`)
1. **Carousel on Home.** It uses the photo tile's box (same size, r14, B&W). With one photo nothing changes: no movement. With two or more it moves to the next photo every 5 s with a 400 ms ease (PROPOSED), loops from the last to the first, and can be swiped by hand. There are no page dots (Saba, 6 Dec 2026, `V3.12b`), as in the frame (`692:12683`). The position is only spoken: a screen reader hears "Photo 2 of 5" and moves with the adjust and scroll actions. With Reduce Motion on (or a screen reader) it is swipe only and nothing on screen says there are more photos, even at 12; this is accepted, no replacement cue.
2. **When it stops.** It pauses while a finger is on it and for 8 s after a swipe. It stops while Home is not the route on top (a page or sheet over it), while tickers are off, while the app is not resumed, with Reduce Motion on, and while a screen reader runs (`accessibleNavigation`). With the last two it is swipe only, so a screen reader never loses its place.
3. **Screen reader.** The tile reads "Photo 2 of 5", a button. Adjust (increase/decrease) and scroll left/right move one photo.
4. **Never half.** Photos reach the widget only once fully received and opened. Until a picture has decoded, the tile shows a still picture mark on mist. `V3.11f` replaces it with the loader.
5. **Tap.** On a photo, a tap opens the gallery. On the empty card, a tap opens the picker, as before.
6. **Gallery** (`V3HomePhotosPage`, NO-FRAME). Bills' header (Back top left, round + top right), "Photos of the two of you", "n of 12 photos", and a 3-column grid. Its bar is Home's with Home selected. It is in the one-bar guard's `kBarPages`.
   - **Add:** + opens the system picker for up to the room left. A batch that would pass 12 adds nothing and shows the limit message.
   - **Remove:** the × on a tile removes it at once, with a toast and Undo (no confirm).
   - **Reorder:** long-press and drag onto another tile. Screen readers get Move earlier and Move later; keyboards get Alt + arrows (and Delete to remove). Each move shows "Photo moved".
   - **View:** a tap opens `V3PhotoViewerPage` (the Mood and paper viewer), swiping between photos, with the counter "Photo 2 of 5".
   - **States:** a photo still arriving is a mist tile, "On its way". A photo that will not open is a mist tile, "Can't open this file", and can still be removed. At 12 the + turns ghost and the limit line shows under the count. The empty gallery shows Home's empty photo card.
   - **Live:** the page watches `v3HomePhotoProvider`, which reloads on every store change. The store now also signals on the first part of a photo, so "On its way" shows as soon as it starts.
7. **Store fix.** Before this, finishing one incoming photo deleted every other photo's part-received folder, because a folder's uri ends in a slash and its name read as empty. Two photos arriving at once could then lose one until it was sent again. Fixed in `HomePhotoStore._lastSegment`, with a test.

## Move a photo inside its crop (`V3.11i`, Saba's finding 23)
1. **Focus point.** Each photo may have a focus point `HomePhotoFocus(x, y)`, each 0 to 1; 0.5, 0.5 is the centre and is how every photo looked before. Non-destructive: the sealed picture never changes.
2. **One rule for every crop.** `homePhotoCropRect(image, box, focus)` scales the photo to cover the box and centres the cut on the focus as far as the photo allows (never past an edge). `homePhotoAlignment` turns it into the `Alignment` for `BoxFit.cover`. `V3HomePhotoImage(focus:)` is the only widget that crops a Home photo (single tile, carousel, gallery thumbnails, the adjust screen), so they cannot disagree. No focus, or the centre, builds exactly the tree it built before (the goldens are unchanged).
3. **Same point, any box.** The stored value is a point on the photo, not a fraction of the spare room, so the square gallery thumbnail and the Home tile both show the same subject. The adjust screen keeps the point inside what the Home tile can show.
4. **Adjust screen** (`V3HomePhotoAdjustPage`, NO-FRAME). It opens from "Adjust" in the full-screen viewer (the viewer closes, so Save comes back to the gallery) and from "Adjust position" on each gallery tile (a screen reader action next to Move earlier and Move later). The photo sits under a frame with the Home tile's shape: Home records the size it last drew the tile at (`V3PhotoWidget.lastTileSize`, so a taller neighbour that stretches the tile is respected); before Home has drawn it, `V3PhotoWidget.tileSizeFor(width)` gives 170.5 × 163 at 393 and 134 × 163 at 320 (the whole content width when Home stacks its cards). Drag moves the photo along the side with spare room only. Move left, up, down and right nudge by 5 percent and announce "Position: 55 percent across, 50 percent down". Reset goes back to the centre; Cancel keeps nothing; Save keeps it and the gallery shows "Photo position saved" with Undo. A photo that fits exactly says "This photo fits the frame exactly, so it cannot move." Its bar is Home's, as on the gallery (in `kBarPages`).
5. **Storage.** `focus_<ms>_<id>.cvf`, a sealed `{x, y}` next to the photo. Per photo the later updatedAt wins, then the larger value, so both phones agree. A removal keeps the file, so Undo (the same id set again) brings the focus back; a photo set again (Replace keeps the id) keeps it. Backup carries the sealed file; Delete everything wipes it with the folder.
6. **Wire, no redeploy.** A focus change is a `home_photo_order` event `{photo_id, focus: {x, y}, updated_at}` with no `order_id` and no `photo_ids`. This phone reads it as a focus; a beta-3 phone drops it (its order applier needs `order_id`) and keeps the centre. `home_photo_order` is already silent in `notify-partner`. A focus for a removed photo is ignored; one that arrives before its photo is kept for when the photo shows.
7. **Zoom later.** A zoom would add a scale next to x and y (`{x, y, scale}`); x and y keep their meaning, so a stored focus would still read the same. A phone that does not know `scale` would show the point at the old zoom.
