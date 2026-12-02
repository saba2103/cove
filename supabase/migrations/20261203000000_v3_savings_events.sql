-- ==============================================================================
-- Cove v3 Savings Relay Migration (V3.6a, Drift schema v19)
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to review and apply when ready.
--
-- Shared savings kinds, goals, SIP plans, saving entries, and typed-worth
-- snapshots travel through the existing zero-knowledge `public.home_events`
-- blind relay (`encrypted_payload` is client-side libsodium SecretBox
-- ciphertext; `event_type` is unconstrained TEXT, so mixed v18/v19 clients
-- never fail on insert or select):
--   - `saving_kind_upserted`, `saving_kind_archived`, `saving_goal_added`,
--     `saving_goal_updated`, `saving_goal_closed`, `saving_goal_deleted`,
--     `saving_plan_upserted`, `saving_plan_deleted`, `saving_entry_upserted`,
--     `saving_entry_deleted`, `saving_values_updated`, `saving_value_deleted`,
--     and `saving_bring_in_recorded` sync rows across `local_saving_kinds`,
--     `local_saving_goals`, `local_saving_plans`, `local_saving_entries`, and
--     `local_saving_values` (silent for server push in `notify-partner/index.ts`;
--     ignored safely via `default: break;` on v18 clients, and replayed once
--     upon upgrading to v19 via `reconcileUnprojectedV19SavingsEvents`).
--   - `saving_goal_reached` notifies the partner when a shared savings goal is
--     reached (`notify-partner/index.ts` requires redeploy; do not deploy
--     automatically).
--   - Shared SIP commitments continue writing `subscription_added`,
--     `subscription_updated`, `subscription_deleted`, and
--     `commitment_payment_updated` / `commitment_payment_deleted` with
--     `kind: null` and `category: 'SIP'` so v18 builds keep their known SIPs,
--     bills, loans, and spends working without crashing.
--   - Full folio and account numbers are NEVER accepted, stored, or synced:
--     `folio` is strictly validated as four ASCII digits (`0-9`) or `NULL` at
--     repository, sync projection, and SQLite `CHECK` layers. Goal photos stay
--     strictly device-local and never enter `public.home_events`.
--   - Private SIP commitments (`isPrivate == true`) keep their `LocalSavingPlans`
--     and SIP `LocalSavingEntries` strictly local and NEVER enter
--     `local_outbox_events` or `public.home_events`.
-- ==============================================================================

CREATE INDEX IF NOT EXISTS idx_home_events_home_type_created
  ON public.home_events(home_id, event_type, created_at ASC);

COMMENT ON COLUMN public.home_events.event_type IS
  'Unencrypted event type tag (e.g. expense_logged, subscription_added, subscription_updated, commitment_payment_updated, commitment_payment_deleted, account_added, account_updated, account_stopped, account_deleted, statement_checked, statement_check_deleted, saving_kind_upserted, saving_goal_added, saving_goal_updated, saving_goal_closed, saving_goal_deleted, saving_goal_reached, saving_plan_upserted, saving_entry_upserted, saving_values_updated, saving_bring_in_recorded, budget_month_updated, income_created, money_date_mark_updated, pay_allocation_created). Unknown types are ignored by older clients.';
