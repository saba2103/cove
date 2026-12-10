-- ==============================================================================
-- Policy checks for `20261210000000_v3_file_sync.sql` (bucket `cove-files`).
--
-- For a SCRATCH Supabase project only, never the live one. Run the migration
-- there first, then paste this whole file into the SQL editor and run it.
-- Every check raises 'FAIL [n]' on a wrong result; a clean run ends with the
-- notice 'cove-files policies: all checks passed'. Everything is rolled back:
-- the test users, homes and objects are gone afterwards.
--
-- It writes rows into storage.objects directly (no bytes), which exercises
-- the same RLS rules the Storage API applies. Newer projects block a direct
-- DELETE on storage tables unless `storage.allow_delete_query` is set; the
-- script sets it for this transaction only.
-- ==============================================================================

BEGIN;

SELECT set_config('storage.allow_delete_query', 'true', true);

-- Seed (as the SQL editor's owner role, before switching roles):
-- A and B share home 1; C is alone in home 2.
INSERT INTO auth.users (id, aud, role, email)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'cove-test-a@example.invalid'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'cove-test-b@example.invalid'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'cove-test-c@example.invalid');

INSERT INTO public.homes (id, name, created_by)
VALUES
  ('aaaaaaaa-0000-4000-8000-000000000001', 'test home 1', '11111111-1111-4111-8111-111111111111'),
  ('aaaaaaaa-0000-4000-8000-000000000002', 'test home 2', '33333333-3333-4333-8333-333333333333');

INSERT INTO public.home_members (home_id, user_id)
VALUES
  ('aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111'),
  ('aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222'),
  ('aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333');

-- Check 0: the bucket is there and private.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE id = 'cove-files' AND public = false
      AND file_size_limit = 11534336
      AND allowed_mime_types = ARRAY['application/octet-stream']
  ) THEN
    RAISE EXCEPTION 'FAIL [0]: bucket cove-files missing or not as written';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- As member A of home 1.
-- ------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}', true);

-- Check 1: a member can insert in their home.
INSERT INTO storage.objects (bucket_id, name)
VALUES ('cove-files', 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e');

-- Check 2: a member can read it.
DO $$
BEGIN
  IF (SELECT count(*) FROM storage.objects
      WHERE bucket_id = 'cove-files'
        AND name = 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e') <> 1 THEN
    RAISE EXCEPTION 'FAIL [2]: member A cannot read a file in home 1';
  END IF;
END
$$;

-- Check 3: a member cannot write into another home.
DO $$
BEGIN
  BEGIN
    INSERT INTO storage.objects (bucket_id, name)
    VALUES ('cove-files', 'aaaaaaaa-0000-4000-8000-000000000002/1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e5f');
    RAISE EXCEPTION 'FAIL [3]: member A wrote into home 2';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- Check 4: a bad name is refused (upper case id, no home, extra segment, not a uuid).
DO $$
DECLARE
  bad TEXT;
BEGIN
  FOREACH bad IN ARRAY ARRAY[
    'aaaaaaaa-0000-4000-8000-000000000001/0B9F1C2E-4D5A-4B6C-8D7E-9F0A1B2C3D4E',
    '0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
    'aaaaaaaa-0000-4000-8000-000000000001/x/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
    'aaaaaaaa-0000-4000-8000-000000000001/passport.pdf'
  ] LOOP
    BEGIN
      INSERT INTO storage.objects (bucket_id, name) VALUES ('cove-files', bad);
      RAISE EXCEPTION 'FAIL [4]: bad name accepted: %', bad;
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
END
$$;

-- Check 5: no update (a file is written once).
DO $$
DECLARE
  n INT;
BEGIN
  UPDATE storage.objects SET metadata = '{"x":1}'::jsonb
  WHERE bucket_id = 'cove-files'
    AND name = 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN
    RAISE EXCEPTION 'FAIL [5]: member A updated a stored file';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- As C, a member of home 2 only.
-- ------------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}', true);

-- Check 6: another home's member cannot read or delete it.
DO $$
DECLARE
  n INT;
BEGIN
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'cove-files'
      AND name LIKE 'aaaaaaaa-0000-4000-8000-000000000001/%') <> 0 THEN
    RAISE EXCEPTION 'FAIL [6]: member C can read home 1 files';
  END IF;
  DELETE FROM storage.objects WHERE bucket_id = 'cove-files'
    AND name = 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN
    RAISE EXCEPTION 'FAIL [6]: member C deleted a home 1 file';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- As anon (not signed in).
-- ------------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

-- Check 7: anon cannot read, write or delete.
DO $$
DECLARE
  n INT;
BEGIN
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'cove-files') <> 0 THEN
    RAISE EXCEPTION 'FAIL [7]: anon can read cove-files';
  END IF;
  BEGIN
    INSERT INTO storage.objects (bucket_id, name)
    VALUES ('cove-files', 'aaaaaaaa-0000-4000-8000-000000000001/2d3e4f5a-6b7c-4d8e-9f0a-1b2c3d4e5f6a');
    RAISE EXCEPTION 'FAIL [7]: anon wrote to cove-files';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  DELETE FROM storage.objects WHERE bucket_id = 'cove-files';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN
    RAISE EXCEPTION 'FAIL [7]: anon deleted from cove-files';
  END IF;
END
$$;

-- ------------------------------------------------------------------------------
-- As B, the partner in home 1.
-- ------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', true);
SELECT set_config('request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}', true);

-- Check 8: the partner can read, then delete, the stored copy.
DO $$
DECLARE
  n INT;
BEGIN
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'cove-files'
      AND name = 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e') <> 1 THEN
    RAISE EXCEPTION 'FAIL [8]: member B cannot read a home 1 file';
  END IF;
  DELETE FROM storage.objects WHERE bucket_id = 'cove-files'
    AND name = 'aaaaaaaa-0000-4000-8000-000000000001/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN
    RAISE EXCEPTION 'FAIL [8]: member B could not delete a home 1 file';
  END IF;
  RAISE NOTICE 'cove-files policies: all checks passed';
END
$$;

ROLLBACK;
