-- ==============================================================================
-- Cove v3 Time Relay Migration (V3.7a, Drift schema v20)
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to review and apply when ready.
--
-- Time data travels through the existing zero-knowledge `public.home_events`
-- blind relay (`encrypted_payload` is client-side ciphertext; `event_type` is
-- unconstrained TEXT, so mixed v19/v20 phones never fail on insert or select).
--
-- New event kinds:
--   - `time_ask_created`, `time_ask_answered`, `time_ask_closed`,
--     `time_ask_deleted` -> `local_time_asks` (plan asks and routine handovers).
--   - `routine_tick_set`, `routine_tick_cleared` -> `local_routine_ticks`.
--   - `routine_skip_set`, `routine_skip_cleared` -> `local_routine_skips`.
--   - `routine_owner_override_set`, `routine_owner_override_cleared`
--     -> `local_routine_owner_overrides` ("Just tonight").
--   - `habit_rest_day_used`, `habit_rest_day_cleared` -> `local_habit_rest_days`.
--
-- Existing kinds that now carry v20 fields (a v19 phone drops the new keys and
-- keeps the rest; `reconcileUnprojectedV20TimeEvents` re-reads them once after
-- the upgrade):
--   - `calendar_event_added` / `_updated`: is_big_day, reminder_minutes, days_json
--   - `routine_event_created` / `_updated`: frequency, day_of_month,
--     reminder_minutes, reminder_both, show_on_calendar, is_active
--   - `habit_created` / `_updated`: when_kind, when_minutes, reminder_minutes,
--     with_both, custom_days_json, started_on, paused_until, stopped_at
--   - `subscription_added` / `_updated`: time_bought_minutes_per_month
--
-- All new kinds are silent for server push in `notify-partner/index.ts` until
-- the ask notifications are built (that change needs a redeploy; not deployed).
-- Device-local view state (who is shown, which chip is on, the earlier-today
-- block) never enters `public.home_events`.
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, subscription_added, subscription_updated, commitment_payment_updated, account_added, statement_checked, saving_goal_added, saving_entry_upserted, budget_month_updated, income_created, pay_allocation_created, calendar_event_added, routine_event_created, habit_created, time_ask_created, time_ask_answered, time_ask_closed, routine_tick_set, routine_skip_set, routine_owner_override_set, habit_rest_day_used). Unknown types are ignored by older clients.';
