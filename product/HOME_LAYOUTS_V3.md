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

---

## 5. More widgets and unknown kinds (`V3.12i`, 6 Dec 2026)

1. **Added only from Add a widget.** `mood`, `documents`, `routines` and `freeTogether` are not in `HomeWidgetRegistry.defaultOrder`, so they are never on a fresh Home. `HomeWidgetRegistry.addAWidgetOrder` sets the order of the Add a widget sheet: the default kinds, then Mood, Documents, Routines and Free together, with Money left last (692:12858). Routines and Free together became available in `V3.12j`.
2. **Add a widget column gap.** In the sheet, half widgets are 11 apart (171 + 11 + 171 = 353), set through `V3HomeGrid.columnGap`. On Home the gap stays 12.
3. **Unknown kinds.** Layouts never sync, so an unknown kind can reach a phone only when an older build restores a newer build's backup. `HomeLayoutState.fromLayoutJson` skips an entry whose kind it does not know (and any malformed entry) and keeps every other widget in order. Nothing crashes. The unknown entry is dropped from the row the next time that build saves the layout. Tested in `test/v3/v3_home_mood_documents_widgets_test.dart`.
4. **What reaches Home.** Mood shows the level word and face for you and, when it is shared for today, your partner. Documents shows only a paper's name and its date, never anything from inside it. Neither widget logs or sends anything.
5. **Routines and Free together (`V3.12j`).** Routines reads the Time page's "Routines today" (`computeTimePage().routinesLeft`); Free together reads `free_together.dart` (`freeDaysBetween`), the one rule behind the Home headline, the Time page and the calendar, and the calendar's Monday-to-Sunday week (`freeWeekFigure`). Neither widget has a free-time rule of its own. PROPOSED, for Ancy: the line counts the windows left today, the big thing is the next window, the label is the free-together time left this week; "short" only when every window left today is under 2 hours. Only a routine's name, time and owner reach Home.
