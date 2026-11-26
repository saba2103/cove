-- ==============================================================================
-- Cove v3 Budgets Relay Migration (V3.2a, Drift schema v14)
--
-- Per-month and per-category household budgets travel through the existing
-- zero-knowledge `public.home_events` blind relay (`encrypted_payload` is
-- client-side libsodium SecretBox ciphertext; `event_type` is unconstrained
-- TEXT, so mixed v13/v14 clients never fail on insert or select).
--
-- Event types introduced in V3.2a (both silent for push notifications per
-- `design/specs/15-notifications.md` §3, matching `notify-partner/index.ts`):
--   - `budget_month_updated`
--   - `budget_month_deleted`
--
-- Adds a covering composite index on `(home_id, event_type, created_at ASC)`
-- for first-launch upgrade catch-up queries (`inFilter('event_type', ...)`).
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, list_item_added, budget_month_updated, budget_month_deleted). Unknown types are ignored by older clients.';
