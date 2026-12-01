-- ==============================================================================
-- Cove v3 Accounts & Cards Relay Migration (V3.5a, Drift schema v18)
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to review and apply when ready.
--
-- Shared accounts, cards, statement reconciliation checks, and `account_ref`
-- links on expenses, commitments, and incomes travel through the existing
-- zero-knowledge `public.home_events` blind relay (`encrypted_payload` is
-- client-side libsodium SecretBox ciphertext; `event_type` is unconstrained
-- TEXT, so mixed v17/v18 clients never fail on insert or select):
--   - `account_added`, `account_updated`, `account_stopped`, `account_deleted`,
--     `statement_checked`, and `statement_check_deleted` sync rows in
--     `local_accounts` and `local_statement_checks` (silent for server push in
--     `notify-partner/index.ts`; ignored safely via `default: break;` on v17
--     clients, and replayed once upon upgrading to v18 via
--     `reconcileUnprojectedV18AccountEvents`).
--   - `expense_logged` / `expense_updated`, `subscription_added` /
--     `subscription_updated`, and `income_created` / `income_updated` carry
--     nullable `account_ref` (and `account_ref_cleared: true` on explicit
--     unlink). A v17 client ignores unknown JSON keys and continues showing and
--     marking its bills, loans, and spends without crashing; a v18 client
--     preserves existing `account_ref` when receiving a v17 update that omits
--     `account_ref_cleared`.
--   - Full card and bank account numbers are NEVER accepted, stored, or synced:
--     `last4` is strictly validated as four ASCII digits (`0-9`) at controller,
--     sync projection, and SQLite `CHECK` layers.
--   - Private spends (`privateToMe`) and private commitments (`isPrivate`) keep
--     their `account_ref` strictly local and NEVER enter `local_outbox_events`
--     or `public.home_events`.
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, subscription_added, subscription_updated, commitment_payment_updated, commitment_payment_deleted, account_added, account_updated, account_stopped, account_deleted, statement_checked, statement_check_deleted, budget_month_updated, income_created, money_date_mark_updated, pay_allocation_created). Unknown types are ignored by older clients.';
