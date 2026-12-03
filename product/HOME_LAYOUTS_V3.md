# Cove v3 Home Layouts (`LocalHomeLayouts`, Schema v13)

*Status:* Shipped in `3.0.0-alpha.1` (`V3.1e`)  
*Design references:* Figma `486:11595` (`Cove · Home · Edit`) & `486:11634` (`Cove · Home · Add a widget`)

---

## 1. Product Decision: Each Person Has Their Own Home

In a two-person household, both partners share money, plans, tasks, and commitments, yet how each person arranges their **Home** screen is personal (`"Tap one to add it. <Name>’s Home stays as it is."`).

Accordingly, Home widget order, removed widgets, and per-widget display choices (such as which habit's streak is pinned on the `Habit` widget) are stored **per person per home** in Drift table `LocalHomeLayouts` (`schemaVersion = 13` in [`lib/sync/db/app_database.dart`](../lib/sync/db/app_database.dart)):

| Column | Type | Notes |
|---|---|---|
| `id` | `TEXT PRIMARY KEY` | Deterministic `home_layout_<homeId>_<memberId>` |
| `home_id` | `TEXT NOT NULL` | Scoped to `LocalHomes.id` |
| `member_id` | `TEXT NOT NULL` | Active viewer's user ID (`local_member` before sign-in); `UNIQUE (home_id, member_id)` |
| `layout_json` | `TEXT NOT NULL` | Ordered JSON array of `{ "kind": "<HomeWidgetKind>", "size": "half" \| "wide", "options": { ... } }` |
| `updated_at` | `INTEGER NOT NULL` | UTC timestamp of latest edit |

---

## 2. Sync vs. Backup Rules

1. **Strictly Local-Only (Never Synced)**:
   - `LocalHomeLayouts` mutations go through `AppDatabase.upsertHomeLayout` / [`V3HomeLayoutNotifier`](../lib/v3/home/v3_home_layout_controller.dart) only.
   - Layout edits **never** write to `LocalOutboxEvents`, never call `coveEmitActionProvider`, and never cross the Supabase relay to the partner's phone.
2. **Included in Encrypted Backups & Restores**:
   - Because `LocalHomeLayouts` is registered in `@DriftDatabase(tables: [...])`, [`BackupSnapshotService.export()`](../lib/features/backup/backup_snapshot_service.dart) and `.restore()` serialise and restore `local_home_layouts` atomically alongside all other SQLite tables inside the Argon2id + AES-GCM `.covebackup` envelope, waking `watchHomeLayout` streams via `markTablesUpdated`.

---

## 3. Default Layout & Availability Rules

1. **Default Order (No Persisted Row)**:
   - `Spent`, `Bills`, `Next plan`, `Habit`, `To-do`, `Loan-free`, followed by `Photo` and future-phase kinds (`Big days`, `Goal`, `Savings`, `Money left`).
2. **Data Availability**:
   - Kinds whose data does not exist yet (`isAvailable(data) == false`, such as `Loan-free` when the home has zero active EMIs, or future-phase `Big days`, `Goal`, `Savings`, `Money left`) remain in the unremoved layout list, are skipped at render time, and **appear automatically** once their data exists—unless the person has explicitly removed them in Edit Home.
   - `Big days` (`V3.7m`) is available while a big day is ahead (within a year) and hidden otherwise; `Money left` is still unbuilt.
   - Explicitly removed widgets are omitted from `items` (while preserving their per-widget `options` in memory for `Undo` / re-add) and appear as live previews in `Add a widget` whenever `isAvailable(data) == true`.

---

## 4. Accessibility (`WCAG 2.5.7` Dragging Movements)

Edit Home supports long-press drag-to-reorder with a `1.5dp` dashed `V3Colors.burnt` squircle drop indicator **and** two single-pointer / assistive-technology alternatives:
1. Tapping any widget body in Edit mode opens [`V3EditWidgetActionsSheet`](../lib/v3/home/v3_home_edit_sheets.dart) (`Move earlier`, `Move later`, `Remove`).
2. Every widget slot in Edit mode exposes `Move earlier`, `Move later`, and `Remove` as `CustomSemanticsAction`s.
3. Haptics across Edit Home use `HapticFeedback.selectionClick()` exclusively.
