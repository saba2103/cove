-- ==============================================================================
-- Cove V3.18: file sync. NOT APPLIED.
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to read and run by hand in
-- the SQL editor (see product/FILE_SYNC.md). Until it is run, uploads fail and
-- each phone keeps its files ("Couldn't send", Try again).
--
-- One private Storage bucket, `cove-files`, holds a paper's file or a Mood
-- photo or voice note while it travels to the partner's phone. The bytes are
-- sealed on the phone before upload (`CVF1` + nonce + AES-256-GCM, key from
-- the home key) and stay sealed on the other phone. The stored copy is removed
-- once the partner's phone says it has the file (`file_received`).
--
-- What the relay can see: the size, the time, the home id, a random file id,
-- and who uploaded it (Storage's owner column).
-- What it never sees: the content, the file name, the kind (paper, photo or
-- voice), the paper or mood entry it belongs to, or the date it is about.
--
-- Object names are `<home_id>/<file_id>`; the file id is a lowercase UUID.
-- Only a signed-in member of that home may read, write or delete. There is no
-- update rule: a file is written once, and a replaced file gets a new id.
-- Nothing for anon. Idempotent; no row of any table is changed.
-- ==============================================================================

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'cove-files',
  'cove-files',
  false,
  11534336, -- 11 MB: the 10 MB file cap plus the seal
  ARRAY['application/octet-stream']
)
ON CONFLICT (id) DO NOTHING;

-- Every rule repeats the same three tests: this bucket, the name shape
-- `<home_id>/<lowercase uuid>`, and membership of the home in the first
-- segment (the same `public.is_home_member` the relay tables use).

DROP POLICY IF EXISTS "Cove members can read cove-files in their home" ON storage.objects;
CREATE POLICY "Cove members can read cove-files in their home"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'cove-files'
    AND name ~ '^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.is_home_member(split_part(name, '/', 1))
  );

DROP POLICY IF EXISTS "Cove members can add cove-files in their home" ON storage.objects;
CREATE POLICY "Cove members can add cove-files in their home"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'cove-files'
    AND name ~ '^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.is_home_member(split_part(name, '/', 1))
  );

DROP POLICY IF EXISTS "Cove members can remove cove-files in their home" ON storage.objects;
CREATE POLICY "Cove members can remove cove-files in their home"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'cove-files'
    AND name ~ '^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.is_home_member(split_part(name, '/', 1))
  );

-- ==============================================================================
-- Rollback (run by hand only; removes the rules, then the bucket once empty):
--
-- DROP POLICY IF EXISTS "Cove members can read cove-files in their home" ON storage.objects;
-- DROP POLICY IF EXISTS "Cove members can add cove-files in their home" ON storage.objects;
-- DROP POLICY IF EXISTS "Cove members can remove cove-files in their home" ON storage.objects;
-- Then empty and delete the bucket in the dashboard (Storage > cove-files >
-- Empty bucket, then Delete bucket), so Storage removes the stored bytes too.
-- ==============================================================================
