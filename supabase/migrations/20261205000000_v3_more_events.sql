-- ==============================================================================
-- Cove v3 More Relay Migration (V3.8a, Drift schema v21)
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to review and apply when ready.
--
-- More data travels through the existing zero-knowledge `public.home_events`
-- blind relay (`encrypted_payload` is client-side ciphertext; `event_type` is
-- unconstrained TEXT, so mixed v20/v21 phones never fail on insert or select).
--
-- New event kinds:
--   - `mood_entry_saved` -> `local_mood_entries` + `local_good_things`. Sent only
--     for an entry its person shared: level, slider, feelings, line and the
--     three good things. A private entry never produces an event. Photos and
--     voice notes never travel.
--   - `mood_entry_withdrawn` -> carries the id only; the other phone drops its
--     copy (sent when a shared entry is made private or deleted).
--   - `paper_saved` -> `local_papers`. Sent only for a paper shared with both:
--     name, folder, owner, dates, kind, reminder days and details. Files,
--     versions and file paths never travel. A "just you" paper never syncs.
--   - `paper_withdrawn` -> carries the id only; the other phone drops its copy
--     (sent when a shared paper is made private or deleted).
--
-- Existing kinds that now carry v21 fields (a v20 phone drops the new keys and
-- keeps the rest; `reconcileUnprojectedV21MoreEvents` re-reads them once after
-- the upgrade):
--   - `list_created`: sort_order
--   - `lists_reordered`: the existing `order` list now also sets sort_order
--   - `list_item_added` / `_updated`: estimate_minutes, sort_order
--
-- All new kinds are silent for server push in `notify-partner/index.ts` (that
-- change needs a redeploy; not deployed). Default Documents folders have fixed
-- ids per home and are made on each phone, so they never enter the relay.
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, subscription_added, subscription_updated, commitment_payment_updated, account_added, statement_checked, saving_goal_added, saving_entry_upserted, budget_month_updated, income_created, pay_allocation_created, calendar_event_added, routine_event_created, habit_created, time_ask_created, time_ask_answered, time_ask_closed, routine_tick_set, routine_skip_set, routine_owner_override_set, habit_rest_day_used, list_item_added, mood_entry_saved, mood_entry_withdrawn, paper_saved, paper_withdrawn). Unknown types are ignored by older clients.';
