# Home Photo Widget Storage (`V3.1d`)

*Status:* Active (`3.0.0-alpha.1`, `Nov 25, 2026`)
*Modules:* [`lib/v3/home/v3_home_photo_controller.dart`](../lib/v3/home/v3_home_photo_controller.dart), [`lib/v3/home/widgets/photo_widget.dart`](../lib/v3/home/widgets/photo_widget.dart)

## Decision

Photos selected for the v3 Home `Photo` widget (`HomeWidgetKind.photo`, Figma `486:11273` / `486:11484`) are **device-local for now**:

1. **Local Documents Storage Only**: When a user picks or replaces a photo via `image_picker`, `V3HomePhotoNotifier` writes the image bytes into `<ApplicationDocumentsDirectory>/v3_home_photos/home_photo_<homeId>_<revision>.<ext>` and stores the active file path in `SharedPreferences` (`v3_home_photo_path_<homeId>`).
2. **Not Synced to Relay**: Home photos do **not** emit `LocalEvents` or traverse the Supabase relay outbox. Each partner manages the photo shown on their own device independently.
3. **Not Included in Backups Yet**: Encrypted Cove backups serialize Drift tables and household keys only; `v3_home_photos/` files are not bundled into backup archives yet. Reinstalling the app or switching phones shows the `486:11275` empty `paper` card (`"Add a photo of you two"` / `"Pin a favourite to Home."`) until a photo is picked on that device.
4. **Edit-Mode Lifecycle & Undo**: Replacing a photo writes a new revisioned file, evicts any cached `FileImage`, and deletes the previous file. Removing a photo from Edit Home deletes the file on disk while keeping a short-lived byte snapshot in memory so tapping `Undo` on the `3.2s` `V3Toast` restores the image cleanly.
