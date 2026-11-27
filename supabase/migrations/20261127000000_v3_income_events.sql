-- ==============================================================================
-- Cove v3 Income Relay Migration (V3.3a, Drift schema v15)
--
-- Household monthly salaries, one-time incomes, dated effective amounts, and
-- monthly receipt marks travel through the existing zero-knowledge
-- `public.home_events` blind relay (`encrypted_payload` is client-side
-- libsodium SecretBox ciphertext; `event_type` is unconstrained TEXT, so mixed
-- v14/v15 clients never fail on insert or select, and older clients ignore
-- unknown event types via `default: break;`).
--
-- Event types introduced in V3.3a (all silent for push notifications in
-- `notify-partner/index.ts` and `composeNotification`; payday and 1st-of-month
-- report nudges are scheduled locally in V3.3h):
--   - `income_created`
--   - `income_updated`
--   - `income_deleted`
--   - `income_amount_deleted`
--   - `income_receipt_updated`
--   - `income_receipt_deleted`
--
-- Ensures the covering composite index on `(home_id, event_type, created_at ASC)`
-- exists for first-launch v15 upgrade catch-up queries
-- (`reconcileUnprojectedIncomeEvents`).
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, list_item_added, budget_month_updated, income_created, income_updated, income_deleted, income_receipt_updated). Unknown types are ignored by older clients.';
