-- ==============================================================================
-- Cove v3 Monthly Reports ("Money date") & Payday Allocations Relay Migration
-- (V3.3f, Drift schema v16)
--
-- Per-person report seen marks (`LocalMoneyDateMarks`) and monthly payday
-- allocations (`LocalPayAllocations`) travel through the existing zero-knowledge
-- `public.home_events` blind relay (`encrypted_payload` is client-side libsodium
-- SecretBox ciphertext; `event_type` is unconstrained TEXT, so mixed v15/v16
-- clients never fail on insert or select, and older clients ignore unknown event
-- types via `default: break;`).
--
-- Event types introduced in V3.3f (all silent for push notifications in
-- `notify-partner/index.ts` and `composeNotification`; 1st-of-month report and
-- payday reminders are scheduled locally in V3.3h):
--   - `money_date_mark_updated`
--   - `money_date_mark_deleted`
--   - `pay_allocation_created`
--   - `pay_allocation_updated`
--   - `pay_allocation_deleted`
--
-- Ensures the covering composite index on `(home_id, event_type, created_at ASC)`
-- exists for first-launch v16 upgrade catch-up queries
-- (`reconcileUnprojectedV16ReportEvents`).
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, list_item_added, budget_month_updated, income_created, money_date_mark_updated, pay_allocation_created). Unknown types are ignored by older clients.';
