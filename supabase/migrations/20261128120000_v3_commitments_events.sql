-- ==============================================================================
-- Cove v3 Commitments Relay Migration (V3.4a, Drift schema v17)
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to review and apply when ready.
--
-- Shared bills, subscriptions, loans, and per-month payment records travel
-- through the existing zero-knowledge `public.home_events` blind relay
-- (`encrypted_payload` is client-side libsodium SecretBox ciphertext;
-- `event_type` is unconstrained TEXT, so mixed v16/v17 clients never fail on
-- insert or select):
--   - `subscription_added` / `subscription_updated` carry all legacy v2 fields
--     plus the 20 nullable v17 commitment columns (and optional
--     `upserted_payments` on loan creation or delete-undo restore). A v16
--     client ignores unknown JSON keys and continues showing and marking its
--     bills and EMIs without crashing.
--   - `commitment_payment_updated` / `commitment_payment_deleted` sync rows in
--     `local_commitment_payments` (silent for push notifications in
--     `notify-partner/index.ts` and `composeNotification`; ignored safely via
--     `default: break;` on v16 clients, and replayed once upon upgrading to v17
--     via `reconcileUnprojectedV17CommitmentEvents`).
--   - Private commitments (`isPrivate == true`) and their payment rows NEVER
--     enter `local_outbox_events` or `public.home_events`.
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, subscription_added, subscription_updated, commitment_payment_updated, commitment_payment_deleted, budget_month_updated, income_created, money_date_mark_updated, pay_allocation_created). Unknown types are ignored by older clients.';
