-- ==============================================================================
-- Checks for `20261228000000_v3_delete_home_data.sql` (V3.21aa; checks 10 to
-- 16 for the alone function, V3.21ae).
--
-- For a SCRATCH Supabase project only, never the live one. Run schema.sql,
-- the migrations up to and including 20261228000000_v3_delete_home_data.sql
-- there first, then paste this whole file into the SQL editor and run it.
-- Every check raises 'FAIL [n]' on a wrong result; a clean run ends with the
-- notice 'delete home data: all checks passed'. Everything is rolled back:
-- the test users, homes, rows and objects are gone afterwards.
--
-- Storage rows are written directly (no bytes) only to prove the functions
-- leave them alone.
-- ==============================================================================

BEGIN;

-- Seed (as the SQL editor's owner role, before switching roles):
-- A and B share home 1; C and D share home 2.
INSERT INTO auth.users (id, aud, role, email)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'cove-test-a@example.invalid'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'cove-test-b@example.invalid'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'cove-test-c@example.invalid'),
  ('44444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated', 'cove-test-d@example.invalid');

INSERT INTO public.homes (id, name, created_by)
VALUES
  ('aaaaaaaa-0000-4000-8000-000000000001', 'test home 1', '11111111-1111-4111-8111-111111111111'),
  ('aaaaaaaa-0000-4000-8000-000000000002', 'test home 2', '33333333-3333-4333-8333-333333333333');

INSERT INTO public.home_members (home_id, user_id)
VALUES
  ('aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111'),
  ('aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222'),
  ('aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333'),
  ('aaaaaaaa-0000-4000-8000-000000000002', '44444444-4444-4444-8444-444444444444');

INSERT INTO public.home_events (id, home_id, actor_id, event_type, encrypted_payload)
VALUES
  ('ev-1a', 'aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'expense_logged', 'c2VhbGVk'),
  ('ev-1b', 'aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'expense_logged', 'c2VhbGVk'),
  ('ev-1c', 'aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'home_delete_asked', 'c2VhbGVk'),
  ('ev-2a', 'aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', 'expense_logged', 'c2VhbGVk'),
  ('ev-2b', 'aaaaaaaa-0000-4000-8000-000000000002', '44444444-4444-4444-8444-444444444444', 'expense_logged', 'c2VhbGVk');

INSERT INTO public.event_deliveries (event_id, member_id)
VALUES
  ('ev-1a', '22222222-2222-4222-8222-222222222222'),
  ('ev-1b', '11111111-1111-4111-8111-111111111111'),
  ('ev-2a', '44444444-4444-4444-8444-444444444444');

INSERT INTO public.pairing_codes (code, home_id, inviter_id, expires_at)
VALUES
  ('111111', 'aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', now() + interval '10 minutes'),
  ('222222', 'aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', now() + interval '10 minutes');

INSERT INTO public.pairing_requests (id, code, joiner_id, joiner_name, joiner_public_key)
VALUES
  ('req-1', '111111', '22222222-2222-4222-8222-222222222222', 'B', 'pk-b'),
  ('req-2', '222222', '44444444-4444-4444-8444-444444444444', 'D', 'pk-d');

INSERT INTO public.invite_links (token_hash, home_id, inviter_id, expires_at)
VALUES
  (repeat('1', 64), 'aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', now() + interval '1 day'),
  (repeat('2', 64), 'aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', now() + interval '1 day');

INSERT INTO storage.buckets (id, name, public)
VALUES ('cove-files', 'cove-files', false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO storage.objects (bucket_id, name)
VALUES
  ('cove-files', 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e'),
  ('cove-files', 'aaaaaaaa-0000-4000-8000-000000000002/1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e5f');

INSERT INTO public.user_devices (user_id, fcm_token, platform)
VALUES ('11111111-1111-4111-8111-111111111111', 'cove-test-token-a', 'android');

-- Every row a home owns, across every table that references `public.homes`
-- (deliveries and requests by their seeded ids, since their parents go too).
CREATE OR REPLACE FUNCTION pg_temp.rows_of(p TEXT, ev TEXT, req TEXT) RETURNS INT
LANGUAGE sql AS $$
  SELECT (
      (SELECT count(*) FROM public.homes WHERE id = p)
    + (SELECT count(*) FROM public.home_members WHERE home_id = p)
    + (SELECT count(*) FROM public.home_events WHERE home_id = p)
    + (SELECT count(*) FROM public.event_deliveries WHERE event_id LIKE ev)
    + (SELECT count(*) FROM public.pairing_codes WHERE home_id = p)
    + (SELECT count(*) FROM public.pairing_requests WHERE id = req)
    + (SELECT count(*) FROM public.invite_links WHERE home_id = p)
  )::INT;
$$;

-- Before: home 1 has 1 + 2 + 3 + 2 + 1 + 1 + 1 = 11 rows, home 2 has 1 + 2 + 2 + 1 + 1 + 1 + 1 = 9.
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000001', 'ev-1%', 'req-1') <> 11
     OR pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000002', 'ev-2%', 'req-2') <> 9 THEN
    RAISE EXCEPTION 'FAIL [0]: seed rows not as written';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- As C, a member of home 2 only.
-- ------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}', true);

-- Check 1: a non-member gets the zero result, no error.
DO $$
BEGIN
  IF public.delete_home_server_data('aaaaaaaa-0000-4000-8000-000000000001')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [1]: a non-member did not get the zero result';
  END IF;
  -- A home that does not exist answers the same.
  IF public.delete_home_server_data('no-such-home')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [1]: a missing home did not get the zero result';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- Signed out: authenticated role with no user id, then the anon role.
-- ------------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);

-- Check 2: no user id gets the zero result.
DO $$
BEGIN
  IF public.delete_home_server_data('aaaaaaaa-0000-4000-8000-000000000001')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [2]: a signed-out caller did not get the zero result';
  END IF;
END
$$;

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

-- Check 3: anon cannot call either function.
DO $$
BEGIN
  BEGIN
    PERFORM public.delete_home_server_data('aaaaaaaa-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'FAIL [3]: anon called delete_home_server_data';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public._delete_home_rows('aaaaaaaa-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'FAIL [3]: anon called _delete_home_rows';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- ------------------------------------------------------------------------------
-- As A, a member of home 1.
-- ------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}', true);

-- Check 4: _delete_home_rows is refused for authenticated.
DO $$
BEGIN
  BEGIN
    PERFORM public._delete_home_rows('aaaaaaaa-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'FAIL [4]: authenticated called _delete_home_rows';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- Nothing has changed so far (checked as the owner role, past RLS).
RESET ROLE;
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000001', 'ev-1%', 'req-1') <> 11
     OR pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000002', 'ev-2%', 'req-2') <> 9 THEN
    RAISE EXCEPTION 'FAIL [5]: a refused or zero call changed rows';
  END IF;
END
$$;

SET LOCAL ROLE authenticated;

-- Check 6: a member removes their own home's rows and gets the counts.
DO $$
DECLARE
  r jsonb;
BEGIN
  r := public.delete_home_server_data('aaaaaaaa-0000-4000-8000-000000000001');
  IF r <> '{"home": true, "members": 2, "events": 3, "deliveries": 2}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [6]: unexpected result %', r;
  END IF;
END
$$;

-- Check 7: calling it twice is safe (A is no longer a member: zero result).
DO $$
BEGIN
  IF public.delete_home_server_data('aaaaaaaa-0000-4000-8000-000000000001')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [7]: a second call did not get the zero result';
  END IF;
END
$$;

RESET ROLE;

-- Check 8: no row for home 1 is left in any table; home 2 is untouched;
-- the owner's second call is also safe.
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000001', 'ev-1%', 'req-1') <> 0 THEN
    RAISE EXCEPTION 'FAIL [8]: rows of home 1 remain';
  END IF;
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000002', 'ev-2%', 'req-2') <> 9 THEN
    RAISE EXCEPTION 'FAIL [8]: home 2 changed';
  END IF;
  IF public._delete_home_rows('aaaaaaaa-0000-4000-8000-000000000001')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [8]: the owner''s second call did not get the zero result';
  END IF;
END
$$;

-- Check 9: storage.objects, auth.users and user_devices are untouched.
DO $$
BEGIN
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'cove-files'
      AND name IN (
        'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
        'aaaaaaaa-0000-4000-8000-000000000002/1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e5f')) <> 2 THEN
    RAISE EXCEPTION 'FAIL [9]: a stored file row was removed';
  END IF;
  IF (SELECT count(*) FROM auth.users WHERE email LIKE 'cove-test-_@example.invalid') <> 4 THEN
    RAISE EXCEPTION 'FAIL [9]: a sign-in user was removed';
  END IF;
  IF (SELECT count(*) FROM public.user_devices WHERE fcm_token = 'cove-test-token-a') <> 1 THEN
    RAISE EXCEPTION 'FAIL [9]: a push token was removed';
  END IF;
  RAISE NOTICE 'delete home data: checks 1 to 9 passed';
END
$$;

-- ------------------------------------------------------------------------------
-- V3.21ae: delete_home_server_data_alone. Home 3 has one member, E.
-- Home 2 still has C and D (two members).
-- ------------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email)
VALUES ('55555555-5555-4555-8555-555555555555', 'authenticated', 'authenticated', 'cove-test-e@example.invalid');

INSERT INTO public.homes (id, name, created_by)
VALUES ('aaaaaaaa-0000-4000-8000-000000000003', 'test home 3', '55555555-5555-4555-8555-555555555555');

INSERT INTO public.home_members (home_id, user_id)
VALUES ('aaaaaaaa-0000-4000-8000-000000000003', '55555555-5555-4555-8555-555555555555');

INSERT INTO public.home_events (id, home_id, actor_id, event_type, encrypted_payload)
VALUES
  ('ev-3a', 'aaaaaaaa-0000-4000-8000-000000000003', '55555555-5555-4555-8555-555555555555', 'expense_logged', 'c2VhbGVk'),
  ('ev-3b', 'aaaaaaaa-0000-4000-8000-000000000003', '55555555-5555-4555-8555-555555555555', 'expense_logged', 'c2VhbGVk');

INSERT INTO public.pairing_codes (code, home_id, inviter_id, expires_at)
VALUES ('333333', 'aaaaaaaa-0000-4000-8000-000000000003', '55555555-5555-4555-8555-555555555555', now() + interval '10 minutes');

INSERT INTO public.pairing_requests (id, code, joiner_id, joiner_name, joiner_public_key)
VALUES ('req-3', '333333', '22222222-2222-4222-8222-222222222222', 'B', 'pk-b');

INSERT INTO public.invite_links (token_hash, home_id, inviter_id, expires_at)
VALUES (repeat('3', 64), 'aaaaaaaa-0000-4000-8000-000000000003', '55555555-5555-4555-8555-555555555555', now() + interval '1 day');

-- Home 3: 1 + 1 + 2 + 0 + 1 + 1 + 1 = 7 rows.
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000003', 'ev-3%', 'req-3') <> 7 THEN
    RAISE EXCEPTION 'FAIL [10]: home 3 seed rows not as written';
  END IF;
END
$$;

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

-- Check 10: anon cannot call the alone function.
DO $$
BEGIN
  BEGIN
    PERFORM public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000003');
    RAISE EXCEPTION 'FAIL [10]: anon called delete_home_server_data_alone';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);

-- Check 11: signed out (no user id): the zero result, "alone": false.
DO $$
BEGIN
  IF public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000003')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0, "alone": false}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [11]: a signed-out caller did not get the zero result';
  END IF;
END
$$;

-- As C, a member of home 2 (two members), not of home 3.
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}', true);

-- Check 12: a non-member gets the zero result; a home with two members is
-- untouched and answers "alone": false.
DO $$
BEGIN
  IF public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000003')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0, "alone": false}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [12]: a non-member did not get the zero result';
  END IF;
  IF public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000002')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0, "alone": false}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [12]: a home with two members did not answer alone false';
  END IF;
END
$$;

RESET ROLE;
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000002', 'ev-2%', 'req-2') <> 9
     OR pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000003', 'ev-3%', 'req-3') <> 7 THEN
    RAISE EXCEPTION 'FAIL [13]: a refused alone call changed rows';
  END IF;
END
$$;

-- As E, the only member of home 3.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '55555555-5555-4555-8555-555555555555', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"55555555-5555-4555-8555-555555555555","role":"authenticated"}', true);

-- Check 14: the alone member removes the home and gets the counts.
DO $$
DECLARE
  r jsonb;
BEGIN
  r := public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000003');
  IF r <> '{"home": true, "members": 1, "events": 2, "deliveries": 0, "alone": true}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [14]: unexpected result %', r;
  END IF;
END
$$;

-- Check 15: a second call is safe (E is no longer a member: zero result).
DO $$
BEGIN
  IF public.delete_home_server_data_alone('aaaaaaaa-0000-4000-8000-000000000003')
     <> '{"home": false, "members": 0, "events": 0, "deliveries": 0, "alone": false}'::jsonb THEN
    RAISE EXCEPTION 'FAIL [15]: a second call did not get the zero result';
  END IF;
END
$$;

RESET ROLE;

-- Check 16: the cascades leave no row of home 3; home 2 is untouched;
-- Storage, sign-in users and push tokens are untouched.
DO $$
BEGIN
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000003', 'ev-3%', 'req-3') <> 0 THEN
    RAISE EXCEPTION 'FAIL [16]: rows of home 3 remain';
  END IF;
  IF pg_temp.rows_of('aaaaaaaa-0000-4000-8000-000000000002', 'ev-2%', 'req-2') <> 9 THEN
    RAISE EXCEPTION 'FAIL [16]: home 2 changed';
  END IF;
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'cove-files') < 2 THEN
    RAISE EXCEPTION 'FAIL [16]: a stored file row was removed';
  END IF;
  IF (SELECT count(*) FROM auth.users WHERE email LIKE 'cove-test-_@example.invalid') <> 5 THEN
    RAISE EXCEPTION 'FAIL [16]: a sign-in user was removed';
  END IF;
  IF (SELECT count(*) FROM public.user_devices WHERE fcm_token = 'cove-test-token-a') <> 1 THEN
    RAISE EXCEPTION 'FAIL [16]: a push token was removed';
  END IF;
  RAISE NOTICE 'delete home data: all checks passed';
END
$$;

ROLLBACK;
